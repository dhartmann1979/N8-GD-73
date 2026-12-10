// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// N8-Optik für die Originalfirmware GD-73 v1.06: Display-Schicht (docs/optik.md).
//
// Die Originalfirmware zeichnet ohne Bildspeicher direkt aufs Display. Jedes Byte läuft durch zwei kleine
// Routinen (Befehl, Daten). Der Patch ersetzt beide durch n8_lcd_cmd / n8_lcd_data: Seiten- und Spaltenbefehle
// stellen nur noch den Schreibzeiger in einem eigenen Schattenspeicher, Datenbytes landen dort. Alle übrigen
// Befehle (Einschalten, Kontrast, Anzeige aus) gehen in eine kleine Warteschlange.
//
// Ein eigener Task (n8_task) holt sich alle 20 ms die Zeichensperre der Originalfirmware, kopiert den
// Schattenspeicher, gibt die Sperre frei, setzt daraus das N8-Bild zusammen (compose.c) und schickt nur die
// geänderten Seiten ans Display. Weil der Task erst schickt, wenn 20 ms lang nichts mehr gezeichnet wurde, sieht man
// nie halbfertige Bilder (kein Flackern beim Neuzeichnen der Originalfirmware).
#include "optik.h"
#include "stock.h"
#include "../n8/gfx.h"

#define SH_W 132 // Spalten des Display-Controllers (ST7565: 132, sichtbar 0-127)

static uint8_t shadow[8][SH_W];	   // was die Originalfirmware gezeichnet hätte
static uint8_t snap[8][SH_W];	   // Kopie für das Zusammensetzen
static uint8_t sent[8][GFX_W];	   // was das Display gerade zeigt
static struct optik_scene scene, scene_snap; // Menüteile (Stufe 2) und ihre Kopie fürs Zusammensetzen
static uint8_t page, col, want_contrast;
static volatile uint32_t draw_seq; // zählt Datenbytes: ändert er sich, zeichnet die Originalfirmware noch
static volatile uint8_t task_up, full_redraw;
static volatile uint32_t logo_seq;

// Warteschlange für Befehle, die nicht nur den Schreibzeiger stellen
#define QN 32
static uint8_t q[QN];
static volatile uint8_t q_in, q_out;

struct optik_state optik;

static inline uint32_t irq_off(void) {
	uint32_t psr;
	__asm__ volatile("mfcr %0, psr\n\tpsrclr ie" : "=r"(psr)::"memory");
	return psr;
}
static inline void irq_restore(uint32_t psr) { __asm__ volatile("mtcr %0, psr" ::"r"(psr) : "memory"); }

static void lcd_cmd_now(uint8_t c) {
	v106_gpio(LCD_PIN_A0, 0);
	v106_spi(&c, 1);
}

// Ersetzt die Befehlsroutine der Originalfirmware.
void n8_lcd_cmd(uint8_t c) {
	if (c >= 0xB0 && c <= 0xB8) { // Seite
		page = c & 0x0F;
		return;
	}
	if (want_contrast) { // zweites Byte des Kontrastbefehls 0x81
		want_contrast = 0;
		optik.contrast = c;
	} else if ((c & 0xF0) == 0x10) { // Spalte, obere 4 Bit
		col = (uint8_t)((col & 0x0F) | ((c & 0x0F) << 4));
		return;
	} else if (c <= 0x0F) { // Spalte, untere 4 Bit
		col = (uint8_t)((col & 0xF0) | c);
		return;
	} else if (c == 0x81) {
		want_contrast = 1;
	} else if (c == 0xE2 || c == 0xE3) { // Reset/NOP am Anfang der Einschaltfolge: Display ist danach leer
		full_redraw = 1;
	} else if (c == 0xAE) {
		optik.display_off = 1;
	} else if (c == 0xAF) {
		optik.display_off = 0;
	}
	if (!task_up) { // vor dem Start des Tasks (Einschaltfolge): sofort
		lcd_cmd_now(c);
		return;
	}
	uint32_t s = irq_off();
	uint8_t n = (uint8_t)((q_in + 1) % QN);
	if (n != q_out) q[q_in] = c, q_in = n;
	irq_restore(s);
}

// Ersetzt die Datenroutine der Originalfirmware.
void n8_lcd_data(uint8_t d) {
	if (page < 8 && col < SH_W) shadow[page][col] = d;
	col++;
	draw_seq++;
}

// ── Task ──

static uint32_t tcb_mem[64];  // OS_TCB der Originalfirmware braucht 208 Byte
static uint32_t stack[320];   // 1280 Byte
static uint16_t task_err[2];

static void send_page(int p, const uint8_t *row) {
	uint8_t c[3] = {(uint8_t)(0xB0 | p), 0x10, 0x00};
	v106_gpio(LCD_PIN_A0, 0);
	v106_spi(c, 3);
	v106_gpio(LCD_PIN_A0, 1);
	v106_spi(row, GFX_W);
}

static void flush_queue(void) {
	while (q_out != q_in) {
		lcd_cmd_now(q[q_out]);
		q_out = (uint8_t)((q_out + 1) % QN);
	}
}

static void n8_task(void *arg) {
	(void)arg;
	uint32_t seen = draw_seq, idle = 0, ms = 0;
	int dirty = 0;
	for (;;) {
		v106_delay(OPTIK_TICK_MS);
		ms += OPTIK_TICK_MS;
		optik.now_ms = ms;
		flush_queue();
		uint32_t s = draw_seq;
		// erst schicken, wenn ein Takt lang nichts mehr gezeichnet wurde (spätestens nach 100 ms trotzdem),
		// oder wenn das Bild sich von selbst bewegt (Animationen in compose.c)
		if (s != seen) {
			dirty = 1;
			seen = s;
			if (idle < 5) {
				idle++;
				continue;
			}
		}
		idle = 0;
		if (optik.logo && s != logo_seq) optik.logo = 0;
		if (!dirty && !optik_animating() && !full_redraw && !optik.logo) continue;
		dirty = 0;
		v106_lock();
		for (int p = 0; p < 8; p++)
			for (int x = 0; x < SH_W; x++) snap[p][x] = shadow[p][x];
		uint32_t ps = irq_off();
		scene_snap = scene;
		uint32_t snap_seq = draw_seq;
		irq_restore(ps);
		v106_unlock();
		optik_compose(snap, &scene_snap, snap_seq);
		int all = full_redraw;
		full_redraw = 0;
		for (int p = 0; p < 8; p++) {
			int diff = all;
			for (int x = 0; x < GFX_W && !diff; x++) diff = sent[p][x] != gfx_fb[p][x];
			if (!diff) continue;
			for (int x = 0; x < GFX_W; x++) sent[p][x] = gfx_fb[p][x];
			send_page(p, sent[p]);
		}
	}
}

// Ersetzt im Einschaltablauf den Aufruf der Display-Einschaltfolge: erst die Folge der Originalfirmware (läuft
// über n8_lcd_cmd direkt ans Display), dann beim ersten Mal den N8-Task starten.
void n8_lcd_power_on(void) {
	((void (*)(void))V106_LCD_INIT)();
	full_redraw = 1;
	if (task_up) return;
	optik_init();
	task_up = 1;
	((v106_task_new_t)V106_TASK_NEW)(tcb_mem, "n8optik", n8_task, 0, OPTIK_PRIO, stack, 32,
					 sizeof stack / sizeof stack[0], 0, 0, 0, 3, task_err);
}

// Ersetzt das Startbild aus dem Datenflash: Bild leeren und das N8-Startlogo anfordern.
// Gezeichnet wird es im N8-Task (compose.c), solange die Originalfirmware danach nichts Neues zeichnet.
void n8_boot_logo(void) {
	v106_lock();
	for (int p = 0; p < 8; p++)
		for (int x = 0; x < SH_W; x++) shadow[p][x] = 0;
	optik.logo = 1;
	logo_seq = draw_seq;
	v106_unlock();
}

// ── Menüs (Stufe 2) ──
// Die Originalfirmware baut jedes Menübild gleich auf: Bild löschen, Rahmen, Titel, je sichtbarer Zeile Menüzeile,
// zuletzt Bildlaufleiste. Der Patch merkt sich unterwegs Titel, Zeilen und Position (scene); compose.c zeichnet daraus
// das Menü im N8-Stil. Gezeichnet wird trotzdem alles wie bisher in den Schattenspeicher, damit das Originalbild
// bereitsteht, wenn compose.c etwas nicht kennt.

static void copy_text(char *d, const char *s) {
	int i = 0;
	for (; s[i] && i < SCENE_TEXT - 1; i++) {
		d[i] = s[i];
		if ((uint8_t)s[i] >= 0x80) scene.foreign = 1;
	}
	d[i] = 0;
}

// Nach jedem Menüteil: Zähler weiterdrehen und merken, damit compose.c erkennt, ob danach noch etwas gezeichnet wurde
static void scene_done(void) {
	uint32_t ps = irq_off();
	scene.seq_end = ++draw_seq;
	irq_restore(ps);
}

// Ersetzt das Löschen des ganzen Bildes.
void n8_clear(void) {
	v106_lock();
	for (int p = 0; p < 8; p++)
		for (int x = 0; x < SH_W; x++) shadow[p][x] = 0;
	uint32_t ps = irq_off();
	scene = (struct optik_scene){0};
	draw_seq++;
	irq_restore(ps);
	v106_unlock();
}

typedef void (*v106_text_t)(uint32_t page, uint32_t x, const char *s, uint32_t inv);

// Ersetzt die Titelzeile: merken, dann wie die Originalfirmware mittig zeichnen (16 Zellen zu 8 Punkten).
void n8_title(uint32_t page, const char *s, uint32_t inv) {
	uint32_t ps = irq_off();
	copy_text(scene.title, s);
	scene.title_seen = 1;
	irq_restore(ps);
	int cells = ((int (*)(const char *))V106_TEXT_CELLS)(s);
	int x = cells < 16 ? (16 - cells) * 4 : 0;
	((v106_text_t)V106_TEXT)(page & 0xFF, (uint32_t)x, s, inv & 0xFF);
	scene_done();
}

// Ersetzt die Menüzeile: merken (Seite 0xB3 = obere, 0xB6 = untere Zeile), dann zeichnen wie bisher.
void n8_item(uint32_t page, uint32_t x, const char *s, uint32_t inv) {
	page &= 0xFF, inv &= 0xFF;
	uint32_t ps = irq_off();
	int i = 0;
	while (i < scene.n_items && scene.item[i].page != page) i++;
	if (i < SCENE_ITEMS) {
		if (i == scene.n_items) scene.n_items++;
		scene.item[i].page = (uint8_t)page;
		scene.item[i].inv = inv != 0;
		copy_text(scene.item[i].s, s);
	}
	irq_restore(ps);
	((v106_text_t)V106_TEXT)(page, x & 0xFFFF, s, inv);
	scene_done();
}

// An den Aufrufstellen der Bildlaufleiste: Anzahl und Position merken, dann zeichnen wie bisher.
void n8_scroll(uint32_t total, uint32_t pos, uint32_t a2, uint32_t a3) {
	uint32_t ps = irq_off();
	scene.total = (uint16_t)total;
	scene.pos = (uint16_t)pos;
	scene.scroll_seen = 1;
	irq_restore(ps);
	((void (*)(uint32_t, uint32_t, uint32_t, uint32_t))V106_SCROLL)(total, pos, a2, a3);
	scene_done();
}

// ── Hauptanzeige (Stufe 3) ──
// Kanalname (Text als UTF-16) und Zahlen wie die Frequenz (über eine printf-artige Routine) landen je in einer
// 16 Punkte hohen Zeile. Der Patch merkt sich Text und Prüfsumme der Zeile; compose.c zeichnet die Zeile nur neu,
// solange die Originalfirmware dort nichts anderes gezeichnet hat.

// Die Zeichenroutine der Originalfirmware setzt ihre Zeichen nicht genau auf die Seitengrenze (Ziffern auf Seite 6
// liegen in den Zeilen 46-57), deshalb zählt die Seite davor mit. Es zählen nur die Spalten 20-118: Links setzt die
// Originalfirmware in Listen nach dem Text noch das Symbol, rechts die Bildlaufleiste.
uint32_t optik_line_sum(const uint8_t sh[8][SH_W], int page) {
	uint32_t h = 2166136261u;
	for (int p = page > 0 ? page - 1 : 0; p < page + 2 && p < 8; p++)
		for (int x = 20; x < 119; x++) h = (h ^ sh[p][x]) * 16777619u;
	return h;
}

static void line_done(uint32_t page) {
	int p = (int)(page & 7);
	uint32_t ps = irq_off();
	scene.line[p].sum = optik_line_sum((const uint8_t(*)[SH_W])shadow, p);
	scene.line[p].valid = 1;
	draw_seq++;
	irq_restore(ps);
}

// An den Aufrufstellen der Namensroutine (seite, x, mittig, text UTF-16, invers)
void n8_label(uint32_t page, uint32_t x, uint32_t center, const uint16_t *s, uint32_t inv) {
	int p = (int)(page & 7), i = 0;
	uint32_t ps = irq_off();
	scene.line[p].valid = 0;
	scene.line[p].foreign = 0;
	for (; s[i] && i < SCENE_TEXT - 1; i++) {
		if (s[i] >= 0x80) scene.line[p].foreign = 1;
		scene.line[p].s[i] = (char)s[i];
	}
	scene.line[p].s[i] = 0;
	scene.line[p].inv = (inv & 0xFF) != 0;
	irq_restore(ps);
	((void (*)(uint32_t, uint32_t, uint32_t, const uint16_t *, uint32_t))V106_LABEL)(page, x, center, s, inv);
	line_done(page);
}

// In den printf-artigen Textroutinen an der Stelle, wo der fertige Text gezeichnet wird (seite, x, text, invers)
void n8_ptext(uint32_t page, uint32_t x, const char *s, uint32_t inv) {
	int p = (int)(page & 7), i = 0;
	uint32_t ps = irq_off();
	scene.line[p].valid = 0;
	scene.line[p].foreign = 0;
	for (; s[i] && i < SCENE_TEXT - 1; i++) {
		if ((uint8_t)s[i] >= 0x80) scene.line[p].foreign = 1;
		scene.line[p].s[i] = s[i];
	}
	scene.line[p].s[i] = 0;
	scene.line[p].inv = (inv & 0xFF) != 0;
	irq_restore(ps);
	((v106_text_t)V106_TEXT)(page, x, s, inv);
	line_done(page);
}
