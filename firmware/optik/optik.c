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
		v106_unlock();
		optik_compose(snap);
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
