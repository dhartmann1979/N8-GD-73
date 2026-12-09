// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Oberfläche der N8-GD-73-Firmware. Aufbau wie beim N8-GD-88: Statuszeile oben (invertiert), darunter Kanal und
// Frequenz groß, S-Meter, unten Betriebsart oder Sendezustand. MENU öffnet das Menü, ESC geht zurück.
// Lautstärke mit den Seitentasten + und -. Senden ist nach jedem Einschalten AUS (Menü SENDEN).
#include "ui.h"
#include "contacts.h"
#include "dmr.h"
#include "dmr_hw.h"
#include "bat.h"
#include "rf.h"
#include "gfx.h"
#include "version.h"

static enum ui_screen screen = SCR_BOOT;
static uint32_t boot_at, off_at;
static int menu_pos, afu = 1, channel;
static int pmr_dmr; // Freifunk: PMR446-Kanäle in DMR statt FM (Daniel testet DMR auf PMR446 Kanal 1)
static int sq_thr_now, at_mode;
void ui_audio_mode(int m) { at_mode = m; }
static int volume = 8, squelch = 4, tx_enabled, dmr_tx_enabled, mic = 3, fm_analog, power;
static int bat_raw = -1, bat_lvl = 3, bat_chg; // Akku: Messwert, Stufe (bat.h), Ladegerät steckt
static uint32_t vol_shown_at;
static int vol_shown;
static enum ui_tx tx_state = UI_TX_IDLE;
static uint32_t tx_secs;
static int sq_open, cal_ok_, pa_dac;
#define PMR_N 16 // PMR446: 446,00625 MHz + n * 12,5 kHz
static uint8_t contrast = 26; // am GD-73 ausprobiert (Daniel, 08.12.2026); Originalfirmware: 28 (0x1C)
static int light = 1, inverted;
// Hintergrundlicht: Abschaltzeit wählbar (Menü DISPLAY), Index in light_secs; 0 = immer aus, letzter = immer an
static const uint8_t light_secs[] = {0, 5, 10, 15, 20, 30, 60, 120, 0};
#define LIGHT_N ((int)(sizeof light_secs / sizeof light_secs[0]))
static int light_to = 2; // 10 s
static int disp_sel;     // Menü DISPLAY: 0 = Kontrast, 1 = Licht
static uint32_t light_act_at;
static enum ui_request request;
static enum key last_key = K_COUNT;
static enum key_event last_ev;

// AFU-Kanalliste: ab 1.7.0 aus dem Codeplug des CPS (cp.c), sonst die eingebauten Kanäle unten. tx = 0: nur hören
// (Relais oder Frequenz außerhalb 430-440 MHz). ts: 1 oder 2, 0 = beide Zeitschlitze (Direktbetrieb).
#define chan ui_chan
static const struct chan afu_default[] = {
	{433500000u, "ANRUF 70CM", 1, 0, 0, 0, 0, 0, 0}, {433400000u, "SIMPLEX", 1, 0, 0, 0, 0, 0, 0},
	{433600000u, "SIMPLEX", 1, 0, 0, 0, 0, 0, 0},	   {433450000u, "DMR DIREKT", 1, 1, 0, 1, 9, 0, 0},
	{438400000u, "RELAIS", 0, 0, 0, 0, 0, 0, 0},	   {439100000u, "RELAIS DMR", 0, 1, 1, 1, 262, 0, 0},
};
static struct chan afu_list[UI_CH_MAX];
static int afu_n;
#define AFU_N afu_n
void ui_set_channels(const struct ui_chan *c, int n) {
	if (n <= 0 || !c) c = afu_default, n = (int)(sizeof afu_default / sizeof afu_default[0]);
	if (n > UI_CH_MAX) n = UI_CH_MAX;
	for (int i = 0; i < n; i++) afu_list[i] = c[i];
	afu_n = n;
	if (channel >= n) channel = 0;
}
int ui_channel_count(void) { return afu_n; }
const struct ui_chan *ui_channel_at(int i) { return i >= 0 && i < afu_n ? &afu_list[i] : 0; }
static char start1[17], start2[17], callsign[9];
static uint32_t dmr_id;

static const uint16_t power_mw[UI_POWER_N] = {500, 800, 1000, 1500, 2000};
static void copy_str(char *d, const char *s, int n) {
	int i = 0;
	for (; i < n && s[i]; i++) d[i] = s[i];
	d[i] = 0;
}
void ui_get_settings(struct ui_settings *o) {
	o->freifunk = !afu;
	o->squelch = squelch;
	o->light_s = light_to == LIGHT_N - 1 ? 0 : light_secs[light_to];
	o->power_mw = power_mw[power];
	o->dmr_id = dmr_id;
	copy_str(o->callsign, callsign, 8);
	copy_str(o->line1, start1, 16);
	copy_str(o->line2, start2, 16);
	o->has_state = 1;
	o->volume = volume, o->mic = mic, o->fm_analog = fm_analog, o->contrast = contrast;
	o->channel = channel, o->pmr_dmr = pmr_dmr;
}
void ui_apply_settings(const struct ui_settings *i) {
	afu = !i->freifunk, pmr_dmr = 0, channel = 0;
	squelch = i->squelch < 0 ? 0 : i->squelch > 9 ? 9 : i->squelch;
	if (i->light_s <= 0) light_to = LIGHT_N - 1; // immer an
	else {
		int best = 1;
		for (int k = 1; k < LIGHT_N - 1; k++)
			if (light_secs[k] <= i->light_s) best = k;
		light_to = best;
	}
	power = 0;
	for (int k = 0; k < UI_POWER_N; k++)
		if (power_mw[k] <= i->power_mw) power = k;
	dmr_id = i->dmr_id;
	copy_str(callsign, i->callsign, 8);
	copy_str(start1, i->line1, 16);
	copy_str(start2, i->line2, 16);
	if (i->has_state) {
		volume = i->volume < 0 ? 0 : i->volume > UI_VOL_MAX ? UI_VOL_MAX : i->volume;
		mic = i->mic < 1 ? 1 : i->mic > UI_MIC_MAX ? UI_MIC_MAX : i->mic;
		fm_analog = !!i->fm_analog;
		if (i->contrast >= 10 && i->contrast <= 50) contrast = (uint8_t)i->contrast; // unlesbar ausgeschlossen
		pmr_dmr = afu ? 0 : !!i->pmr_dmr;
		int n = afu ? afu_n : PMR_N;
		channel = i->channel >= 0 && i->channel < n ? i->channel : 0;
	}
}
static const struct dmr_call *dmr_now; // laufender/letzter DMR-Ruf (vom DMR-Teil bzw. Simulator)
static int list_pos;		       // Kontakte/Sprechgruppen: erster sichtbarer Eintrag

static const char *const menu_items[] = {"BETRIEB", "KONTAKTE",   "SPRECHGRUPPEN", "SQUELCH",	"MIKROFON", "FM-TON", "LEISTUNG", "SENDEN", "DMR-SENDEN", "DISPLAY",
					 "TASTENTEST", "DMR-TEST",	"CODEC-TEST", "AUDIO-TEST", "LED-TEST", "INFO",	  "AUSSCHALTEN"};
enum { M_MODE, M_CONTACTS, M_TGS, M_SQUELCH, M_MIC, M_FMAUDIO, M_POWER, M_TX, M_DMRTX, M_DISPLAY, M_KEYS, M_DMRTEST, M_CODECTEST, M_AUDIOTEST, M_LEDTEST, M_INFO, M_OFF };
static int codec_state; // 0 = noch nicht geprüft, 1 = läuft, 2 = Ergebnis da
static struct ui_codec codec_res;
static const struct dmr_hw_raw *dmr_raw; // Rohwerte des DMR-Basisbands (nur am Gerät)
#define MENU_ROWS 6
#define MENU_N (int)(sizeof menu_items / sizeof menu_items[0])

void ui_show(enum ui_screen s) { screen = s; }
enum ui_request ui_take_request(void) {
	enum ui_request r = request;
	request = UI_REQ_NONE;
	return r;
}
uint8_t ui_contrast(void) { return contrast; }
int ui_light(void) { return light; }
int ui_inverted(void) { return inverted; }
int ui_volume(void) { return volume; }
int ui_squelch(void) { return squelch; }
int ui_mic(void) { return mic; }
int ui_fm_analog(void) { return fm_analog; }
// Sendeleistung: Stufen zwischen den beiden Abgleich-Tabellen des Geräts (0,5 W und 2 W); Freifunk immer Stufe 0
static const char *const power_names[UI_POWER_N] = {"0.5W", "0.8W", "1W", "1.5W", "2W"};
int ui_power(void) {
	if (!afu) return 0;
	int p = power, lim = afu_list[channel].power_mw;
	if (lim)
		while (p > 0 && power_mw[p] > lim) p--;
	return p;
}
int ui_channel_ctcss(void) { return afu && !afu_list[channel].dmr ? afu_list[channel].ctcss : 0; }
static const char *power_text(void) { return power_names[ui_power()]; }
int ui_battery_percent(void) { return bat_percent(bat_raw); }
int ui_charging(void) { return bat_chg; }
void ui_battery(int raw, int charging) {
	bat_raw = raw, bat_chg = charging;
	if (raw >= 0) bat_lvl = bat_level(raw, bat_lvl);
}
int ui_tx_enabled(void) { return tx_enabled; }
int ui_dmr_tx_enabled(void) { return dmr_tx_enabled; }
uint32_t ui_dmr_id(void) { return dmr_id; }
uint32_t ui_channel_tg(void) { return afu ? afu_list[channel].tg : 0; }
int ui_ptt(void) { return screen == SCR_MAIN && (keys_state() & (1u << K_PTT)); }
// Hinweis (Sendesperre, Zeit um): bleibt stehen und lässt die LED gelb blitzen, bis eine Taste ihn bestätigt
static enum ui_tx hint;
static int led_test; // Menü › LED-Test: 0 aus, 1 nur B0, 2 nur B1, 3 beide, 4 wechselnd
void ui_tx(enum ui_tx s, uint32_t secs) {
	tx_state = s, tx_secs = secs;
	if (s > UI_TX_ON) hint = s;
}
const char *ui_menu_item(void) { return menu_items[menu_pos]; }
int ui_hint(void) { return hint != UI_TX_IDLE; }
int ui_led_test(void) { return screen == SCR_LEDTEST ? led_test : -1; }
static int at_bits = 0x4F, at_sel; // Audio-Test: Vorgabe wie "Lautsprecher an" plus Codec-Bit
int ui_audio_test(void) { return screen == SCR_AUDIOTEST ? at_bits : -1; }
void ui_squelch_open(int open) { sq_open = open; }
void ui_cal(int ok, int dac) { cal_ok_ = ok, pa_dac = dac; }

// Senden nur auf erlaubten Frequenzen: Freifunk = PMR446 (446,0-446,2 MHz), AFU = Simplex-Kanäle im 70-cm-Band
int ui_tx_channel_ok(void) {
	uint32_t hz = ui_freq_hz();
	if (!afu) return !pmr_dmr && hz > 446000000u && hz < 446200000u; // DMR-Senden folgt
	return afu_list[channel].tx && hz >= 430000000u && hz <= 440000000u; // DMR: zusätzlich Menü DMR-SENDEN (main.c)
}

void ui_init(uint32_t now) {
	boot_at = now;
	if (!talkgroups_count()) contacts_defaults(); // bis das CPS eine Liste schreibt
	if (!afu_n) ui_set_channels(0, 0);
	screen = SCR_BOOT;
}

static void power_off(uint32_t now) {
	screen = SCR_OFF;
	off_at = now;
	request = UI_REQ_POWER_OFF;
}

// Ein/Aus erst zum Ausschalten nutzen, wenn sie nach dem Einschalten einmal losgelassen wurde (sonst schaltet
// langes Halten beim Einschalten gleich wieder aus).
static int power_released;

// Betriebsart weiterschalten: AFU -> Frei FM -> Frei DMR -> AFU. Zwischen FM und DMR bleibt der PMR-Kanal.
static void next_mode(void) {
	if (afu) afu = 0, pmr_dmr = 0, channel = 0;
	else if (!pmr_dmr) pmr_dmr = 1;
	else afu = 1, channel = 0;
}

static void anim(uint32_t now);
static void append(char *d, const char *s);
int ui_light_timeout(void) { return light_to == LIGHT_N - 1 ? -1 : light_secs[light_to]; }

static void light_name(char *t) {
	int s = ui_light_timeout();
	if (s < 0) { append(t, "IMMER AN"); return; }
	if (!s) { append(t, "AUS"); return; }
	char n[6];
	gfx_fmt_uint(n, (uint32_t)(s >= 60 ? s / 60 : s));
	append(t, n);
	append(t, s >= 60 ? " MIN" : " S");
}

// Licht an, solange Tasten, Empfang oder Senden aktiv sind, dann bis zur Abschaltzeit
static void light_tick(uint32_t now) {
	if (sq_open || tx_state == UI_TX_ON || hint || screen == SCR_BOOT) light_act_at = now;
	int s = ui_light_timeout();
	int want = s < 0 ? 1 : s == 0 ? 0 : (now - light_act_at) < (uint32_t)s * 1000u;
	if (want != light && request == UI_REQ_NONE) light = want, request = UI_REQ_LIGHT;
}

void ui_tick(uint32_t now) {
	anim(now);
	light_tick(now);
	if (screen == SCR_BOOT && now - boot_at > 1500) screen = SCR_MAIN;
	if (!(keys_state() & (1u << K_POWER))) power_released = 1;
	if (power_released && screen != SCR_OFF && keys_held_ms(K_POWER, now) >= KEY_POWER_OFF_MS) power_off(now);
}

void ui_event(enum key k, enum key_event e, uint32_t now) {
	last_key = k, last_ev = e;
	light_act_at = now; // jede Taste weckt das Licht
	if (screen == SCR_BOOT && e == KE_PRESS) screen = SCR_MAIN;
	if ((k == K_VOLUP || k == K_VOLDN) && screen != SCR_KEYTEST && (e == KE_PRESS || e == KE_REPEAT)) {
		if (k == K_VOLUP && volume < UI_VOL_MAX) volume++;
		if (k == K_VOLDN && volume > 0) volume--;
		request = UI_REQ_VOLUME;
		vol_shown = 1, vol_shown_at = now;
		return;
	}
	if (tx_state == UI_TX_ON && k != K_PTT) return; // beim Senden keine Kanalwechsel
	if (hint && tx_state <= UI_TX_ON && k != K_PTT && e == KE_PRESS) { // erster Tastendruck bestätigt den Hinweis
		hint = UI_TX_IDLE;
		return;
	}
	if (screen == SCR_KEYTEST && k == K_ESC && e == KE_LONG) { // ESC lang: zurück (kurz bleibt testbar)
		screen = SCR_MENU;
		return;
	}
	if (e != KE_PRESS && e != KE_REPEAT) return;
	switch (screen) {
	case SCR_MAIN: {
		int n = afu ? AFU_N : PMR_N;
		if (k == K_UP) channel = (channel + 1) % n;
		if (k == K_DOWN) channel = (channel + n - 1) % n;
		if (k == K_P1 && e == KE_PRESS) next_mode();
		if (k == K_MENU && e == KE_PRESS) screen = SCR_MENU;
		break;
	}
	case SCR_MENU:
		if (k == K_UP) menu_pos = (menu_pos + MENU_N - 1) % MENU_N;
		if (k == K_DOWN) menu_pos = (menu_pos + 1) % MENU_N;
		if (k == K_ESC) screen = SCR_MAIN;
		if (k == K_MENU && e == KE_PRESS) {
			if (menu_pos == M_CONTACTS) screen = SCR_CONTACTS, list_pos = 0;
			if (menu_pos == M_TGS) screen = SCR_TGS, list_pos = 0;
			if (menu_pos == M_KEYS) screen = SCR_KEYTEST;
			if (menu_pos == M_DISPLAY) screen = SCR_DISPLAY;
			if (menu_pos == M_SQUELCH) squelch = (squelch + 1) % 10;
			if (menu_pos == M_MIC) mic = mic % UI_MIC_MAX + 1;
			if (menu_pos == M_FMAUDIO) fm_analog = !fm_analog, request = UI_REQ_FMAUDIO;
			if (menu_pos == M_POWER && afu) power = (power + 1) % UI_POWER_N; // Freifunk: fest 0,5 W
			if (menu_pos == M_TX) tx_enabled = !tx_enabled;
			if (menu_pos == M_DMRTX) dmr_tx_enabled = !dmr_tx_enabled;
			if (menu_pos == M_MODE) next_mode();
			if (menu_pos == M_INFO) screen = SCR_INFO;
			if (menu_pos == M_DMRTEST) screen = SCR_DMRTEST;
			if (menu_pos == M_LEDTEST) screen = SCR_LEDTEST, led_test = 1;
			if (menu_pos == M_AUDIOTEST) screen = SCR_AUDIOTEST, at_sel = 0;
			if (menu_pos == M_CODECTEST) screen = SCR_CODECTEST, codec_state = 1, request = UI_REQ_CODECTEST;
			if (menu_pos == M_OFF) power_off(now);
		}
		break;
	case SCR_KEYTEST: // ESC lang drücken beendet, damit ESC selbst testbar bleibt
		break;
	case SCR_DISPLAY:
		if (k == K_MENU && e == KE_PRESS) disp_sel = !disp_sel; // Zeile wählen
		if (!disp_sel) {
			if (k == K_UP && contrast < 63) contrast++, request = UI_REQ_CONTRAST;
			if (k == K_DOWN && contrast > 0) contrast--, request = UI_REQ_CONTRAST;
		} else {
			if (k == K_UP && light_to < LIGHT_N - 1) light_to++;
			if (k == K_DOWN && light_to > 0) light_to--;
		}
		if (k == K_ESC) screen = SCR_MENU;
		break;
	case SCR_AUDIOTEST:
		if (k == K_UP) at_sel = (at_sel + 7 - 1) % 7;
		if (k == K_DOWN) at_sel = (at_sel + 1) % 7;
		if (k == K_MENU && e == KE_PRESS) at_bits ^= 1 << at_sel;
		if (k == K_P1 && e == KE_PRESS) at_bits = at_bits == 0x7F ? 0 : 0x7F;
		if (k == K_ESC) screen = SCR_MENU;
		break;
	case SCR_LEDTEST:
		if (k == K_UP) led_test = (led_test + 1) % 5;
		if (k == K_DOWN) led_test = (led_test + 4) % 5;
		if (k == K_ESC || k == K_MENU) screen = SCR_MENU;
		break;
	case SCR_INFO:
	case SCR_DMRTEST:
	case SCR_CODECTEST:
		if (k == K_ESC || k == K_MENU) screen = SCR_MENU;
		break;
	case SCR_CONTACTS:
	case SCR_TGS: {
		int n = screen == SCR_CONTACTS ? contacts_count() : talkgroups_count();
		if (k == K_DOWN && list_pos + 5 < n) list_pos++;
		if (k == K_UP && list_pos > 0) list_pos--;
		if (k == K_ESC || k == K_MENU) screen = SCR_MENU;
		break;
	}
	default:
		break;
	}
}

// ───────────── Zeichnen ─────────────

// Akku-Symbol 9 x 7 rechts in der Kopfleiste (vor dem Invertieren zeichnen): Rahmen, Kontaktnase, bis zu drei
// Balken. Laden: Balken laufen durch, beim Laden voll: drei Balken. Leer: Rahmen blinkt.
static uint32_t now_draw;
static void battery_icon(int x) {
	int lvl = bat_lvl;
	if (bat_chg) lvl = bat_raw >= BAT_FULL_RAW ? 3 : (int)(now_draw / 500 % 4);
	if (lvl == BAT_EMPTY && now_draw / 500 % 2) return;
	gfx_rect(x, 1, 8, 7);
	gfx_fill(x + 8, 3, 1, 3, 1);
	for (int i = 0; i < lvl && i < 3; i++) gfx_fill(x + 2 + i * 2, 3, 1, 3, 1);
}

// Statuszeile: schwarzer Balken, Texte hell (invertiert)
static void bar(const char *left, const char *mid) {
	gfx_text(2, 1, left, 1);
	gfx_text((128 - gfx_text_width(mid, 1)) / 2, 1, mid, 1);
	battery_icon(128 - 1 - 9);
	gfx_invert(0, 0, 128, 9);
}

// Startlogo im N8-Stil: Mond mit Sternen links, groß und geglättet „N8“, darunter GD-73 und die Version
static void boot_star(int x, int y, int big) {
	gfx_pixel(x, y, 1), gfx_pixel(x - 1, y, 1), gfx_pixel(x + 1, y, 1), gfx_pixel(x, y - 1, 1), gfx_pixel(x, y + 1, 1);
	if (big) gfx_pixel(x - 2, y, 1), gfx_pixel(x + 2, y, 1), gfx_pixel(x, y - 2, 1), gfx_pixel(x, y + 2, 1);
}
static void draw_boot(void) {
	gfx_rect(0, 0, 128, 64);
	gfx_pixel(0, 0, 0), gfx_pixel(127, 0, 0), gfx_pixel(0, 63, 0), gfx_pixel(127, 63, 0);
	const int cx = 25, cy = 27, r = 15, ox = cx + 7, oy = cy - 5, r2 = 13; // Sichel: Kreis minus versetzter Kreis
	for (int y = cy - r; y <= cy + r; y++)
		for (int x = cx - r; x <= cx + r; x++) {
			int dx = x - cx, dy = y - cy, ex = x - ox, ey = y - oy;
			if (dx * dx + dy * dy <= r * r && ex * ex + ey * ey > r2 * r2) gfx_pixel(x, y, 1);
		}
	boot_star(42, 10, 1);
	boot_star(37, 28, 0);
	boot_star(47, 22, 0);
	gfx_text(59, 7, "N8", 4); // zweimal versetzt = fett wie im N8-Logo
	gfx_text(61, 7, "N8", 4);
	gfx_text(60, 7, "N8", 4);
	const char *l1 = start1[0] ? start1 : "GD-73";
	int w1 = gfx_text_width(l1, 1);
	gfx_text(w1 > 90 ? (128 - w1) / 2 : 82 - w1 / 2, 40, l1, 1);
	if (start2[0]) gfx_small((128 - gfx_small_width(start2)) / 2, 48, start2);
	const char *v = "FIRMWARE " FW_VERSION;
	gfx_small((128 - gfx_small_width(v)) / 2, 54, v);
}

// ───────────── Hauptanzeige im Aufbau des N8-GD-88 (schwarzweiß, 128 × 64) ─────────────
//
//  0- 8  Statuszeile invertiert: Zustand (RUHE/EMPFANG/SENDEN, hell abgesetzt), Betriebsart, Band, Lautstärke, Akku
// 10-16  Zone links, Kanal x/n rechts
// 18-31  Kanalnummer klein, Kanalname groß
// 33-41  Ziel (Pfeil + Frequenz), rechts Chips: Raster, Leistung mit Balken
// 43     Trennlinie
// 44-53  S-Meter: Feld „S“, Skala 1 3 5 7 9 +40, 13 Kästchen (9 S-Stufen + 4 × 10 dB), Wert rechts
// 55-56  Rauschabstand als schmaler Balken unter dem S-Meter, nur in Ruhe
// 57-63  Fußzeile mit Tastenhinweisen (nach + / − kurz die Lautstärke)
//
// Animation: Pegel und Rauschabstand laufen weich nach (schnell hoch, langsam runter, Zehntel-Kästchen genau),
// die Spitzenwert-Marke hält 1,5 s und sinkt dann; alles zeitbasiert, also gleich schnell bei jeder Bildrate.

static int rssi_now = -999;			// letzter Messwert in dBm (unter -200: keiner)
static int lvl_t, lvl_v, peak_v;		// Pegel in 1/100 Kästchen: Ziel, angezeigt, Spitze
static int snr_v, snr_t, floor_c = -12000;	// Rauschabstand in 1/100 dB; Grundrauschen in 1/100 dBm
static uint32_t peak_at, anim_at;
static int mic_raw = -1;			// Mikrofonpegel beim Senden (AT1846S 0x1A Bits 15:8, roh)
#define MIC_PER_BOX 8			// Annahme bis zur Messung am Gerät: 13 Kästchen = Rohwert 104

#define BOXES 13
// dBm -> Kästchen (×100): S1 = -141 dBm ... S9 = -93 dBm (6 dB je Stufe), darüber 10 dB je Kästchen
static int dbm_to_lvl(int dbm) {
	if (dbm <= -200) return 0;
	int v = dbm <= -93 ? (dbm + 147) * 100 / 6 : 900 + (dbm + 93) * 10;
	return v < 0 ? 0 : v > BOXES * 100 ? BOXES * 100 : v;
}

static void anim(uint32_t now) {
	uint32_t dt = now - anim_at;
	if (dt > 200) dt = 200;
	anim_at = now;
	if (!dt) return;
	// Grundrauschen: folgt Tiefen sofort, steigt nur langsam (0,5 dB/s) -> Rauschabstand = Pegel darüber
	if (rssi_now > -200) {
		int r = rssi_now * 100;
		if (r < floor_c) floor_c = r;
		else floor_c += (int)dt / 2;
		snr_t = r - floor_c;
	} else {
		snr_t = 0;
	}
	// weich nachführen: hoch schnell (Zeitkonstante ~40 ms), runter ruhig (~250 ms)
	int d = lvl_t - lvl_v, k = d > 0 ? 40 : 250, step = d * (int)dt / (k + (int)dt);
	if (!step && d) step = d > 0 ? 1 : -1;
	lvl_v += step;
	int e = snr_t - snr_v;
	snr_v += e * (int)dt / ((e > 0 ? 60 : 300) + (int)dt);
	// Spitzenwert: hält 1,5 s, sinkt dann mit 6 Kästchen/s
	if (lvl_v >= peak_v) peak_v = lvl_v, peak_at = now;
	else if (now - peak_at > 1500) {
		peak_v -= (int)dt * 6 / 10;
		if (peak_v < lvl_v) peak_v = lvl_v;
	}
}

// Chip (Badge): schlank, 7 hoch, kleine Schrift hell auf dunkel, runde Ecken. Rechtsbündig an xr, gibt links zurück.
static int chip(int xr, int y, const char *t) {
	int w = gfx_small_width(t) + 6, x = xr - w;
	gfx_fill(x, y, w, 7, 1);
	gfx_pixel(x, y, 0), gfx_pixel(x + w - 1, y, 0), gfx_pixel(x, y + 6, 0), gfx_pixel(x + w - 1, y + 6, 0);
	gfx_invert(x, y, w, 7); // Schrift hell: erst Fläche umkehren ...
	gfx_small(x + 3, y + 1, t);
	gfx_invert(x, y, w, 7); // ... Schrift dunkel einzeichnen, alles zurück
	return x;
}

static void s_meter(int y, uint32_t now) {
	const int x0 = 12, bw = 7; // Kästchen 6 breit + 1 Lücke; nach S9 2 Punkte Abstand
	(void)now;
	// Feld links: „S“ beim Empfang, „M“ (Mikrofon) beim Senden
	gfx_text(2, y + 2, tx_state == UI_TX_ON ? "M" : "S", 1);
	gfx_invert(0, y + 1, 10, 9);
	// Skala: beim Empfang S-Stufen, beim Senden Mikrofonpegel (Daniel, 08.12.) mit Rohwert rechts
	if (tx_state == UI_TX_ON) {
		gfx_small(x0 + 1, y, "MIKROFON");
		if (mic_raw >= 0) {
			char m[6];
			gfx_fmt_uint(m, (uint32_t)mic_raw);
			gfx_tiny(x0 + BOXES * bw + 2 - 1 - 4 * (int)(m[1] ? m[2] ? 3 : 2 : 1), y, m);
		}
	} else {
		static const char *const lab[] = {"1", "3", "5", "7", "9"};
		for (int i = 0; i < 5; i++) gfx_tiny(x0 + (2 * i) * bw + 1, y, lab[i]);
		gfx_tiny(x0 + 9 * bw + 2 + 2 * bw + 2, y, "+40");
	}
	int lv = lvl_v, pk = peak_v;
	for (int i = 0; i < BOXES; i++) {
		int x = x0 + i * bw + (i >= 9 ? 2 : 0), by = y + 6;
		int fill = lv - i * 100; // 0..100: Anteil dieses Kästchens
		gfx_rect(x, by, bw - 1, 5);
		if (fill >= 100)
			gfx_fill(x, by, bw - 1, 5, 1);
		else if (fill > 0)
			gfx_fill(x, by, 1 + (bw - 2) * fill / 100, 5, 1);
	}
	if (pk > lv + 20 && pk > 0) { // Spitzenwert-Marke: senkrechter Strich
		int i = (pk - 1) / 100, f = (pk - 1) % 100;
		int x = x0 + i * bw + (i >= 9 ? 2 : 0) + (bw - 2) * f / 100;
		gfx_fill(x, y + 5, 1, 7, 1);
	}
	// Wert rechts
	char t[8];
	if (tx_state == UI_TX_ON) {
		gfx_fmt_uint(t, tx_secs);
		int n = 0;
		while (t[n]) n++;
		t[n] = 's', t[n + 1] = 0;
	} else if (rssi_now <= -200 || lvl_t < 50) {
		t[0] = '-', t[1] = '-', t[2] = 0;
	} else if (rssi_now < -83) {
		int su = (rssi_now + 147) / 6;
		t[0] = 'S', t[1] = (char)('0' + (su < 1 ? 1 : su > 9 ? 9 : su)), t[2] = 0;
	} else {
		t[0] = '+';
		gfx_fmt_uint(t + 1, (uint32_t)((rssi_now + 93) / 10 * 10));
	}
	gfx_text(128 - gfx_text_width(t, 1), y + 3, t, 1);
	// Rauschabstand: schmaler Balken unter den Kästchen, 0..40 dB über die ganze Breite
	int w = x0 + BOXES * bw + 2 - 1 - x0;
	// Nur in Ruhe (Squelch zu, kein Senden) live: zeigt schwache Signale unter der Squelch-Schwelle (Daniel, 08.12.)
	// Gepunktete Spur, beim Empfang und Senden bleibt sie stehen, nur leer (Daniel, 08.12.)
	int ty = y + 12;
	for (int x = x0; x < x0 + w; x += 2) gfx_pixel(x, ty + 1, 1);
	if (tx_state == UI_TX_ON) { // Senden: Spur zeigt die Restzeit bis zur Zeitgrenze
		gfx_fill(x0, ty, (int)(tx_secs * (uint32_t)w / UI_TX_LIMIT_S), 2, 1);
		return;
	}
	if (sq_open || (ui_channel_dmr() && dmr_now && dmr_now->active)) return; // Empfang: leer
	// Ruhe: Rauschpegel live (Daniel, 08.12. abends), volle Breite = Squelch-Schwelle (Rohwert aus main.c)
	(void)snr_v;
	int thr = sq_thr_now > 0 ? sq_thr_now : 20, raw = rssi_now <= -200 ? 0 : rssi_now + RF_RSSI_OFFSET;
	int sw = raw <= 0 ? 0 : raw >= thr ? w : w * raw / thr;
	gfx_fill(x0, ty, sw, 2, 1);
}

void ui_dmr(const struct dmr_call *c) { dmr_now = c; }
void ui_dmr_raw(const struct dmr_hw_raw *r) { dmr_raw = r; }
void ui_codec_result(const struct ui_codec *r) { codec_res = *r, codec_state = 2; }
// Zeitschlitz-Badge: TS1, TS2 oder TS1/2 (Direktbetrieb, beide Schlitze; Freifunk-DMR auf PMR446 immer beide)
static const char *ts_text(void) {
	if (!afu || !afu_list[channel].ts) return "TS1/2";
	return afu_list[channel].ts == 2 ? "TS2" : "TS1";
}
int ui_channel_cc(void) { return afu ? (afu_list[channel].dmr ? afu_list[channel].cc : 0) : (pmr_dmr ? 1 : 0); }
int ui_channel_dmr(void) { return afu ? afu_list[channel].dmr : pmr_dmr; }

static void append(char *d, const char *s) {
	while (*d) d++;
	while ((*d++ = *s++)) {
	}
}

// Ziel eines Rufs bzw. Kanals als Text: "TG 262 Deutschland" oder "Privat 2621234"
static void target_text(char *out, int group, uint32_t id) {
	char n[12];
	out[0] = 0;
	gfx_fmt_uint(n, id);
	append(out, group ? "TG " : "Privat ");
	append(out, n);
	const struct talkgroup *t = group ? talkgroup_find(id) : 0;
	if (t) append(out, " "), append(out, t->name);
}

// Rufzeichen und Name des Rufers: Kontaktliste zuerst, sonst Talker Alias (erstes Wort = Rufzeichen), sonst ID
static void caller(const struct dmr_call *c, char call[12], char name[24]) {
	const struct contact *k = contact_find(c->src);
	call[0] = name[0] = 0;
	if (k) {
		append(call, k->call), append(name, k->name);
	} else if (c->alias[0]) {
		int i = 0, j = 0;
		while (c->alias[i] && c->alias[i] != ' ' && i < 10) call[i] = c->alias[i], i++;
		call[i] = 0;
		while (c->alias[i] == ' ') i++;
		while (c->alias[i] && j < 21) name[j++] = c->alias[i++];
		name[j] = 0;
	} else {
		gfx_fmt_uint(call, c->src);
	}
	if (k && c->alias[0] && !name[0]) append(name, c->alias);
}

// Fußzeile (Belegungsleiste) schlank wie die Zonenzeile: Taste als dunkles Badge mit runden Ecken, daneben die
// Aufgabe in kleiner Schrift (Daniel, 08.12.). FOOT_Y = Oberkante der Rahmen, Schrift eine Zeile tiefer.
#define FOOT_Y 57
static int foot_key(int x, const char *key, const char *what) {
	int w = gfx_small_width(key) + 6;
	chip(x + w, FOOT_Y, key); // dunkel wie die Badges, Schrift hell
	return gfx_small(x + w + 3, FOOT_Y + 1, what);
}
static int foot_key_width(const char *key, const char *what) { return gfx_small_width(key) + 6 + 3 + gfx_small_width(what); }
static void foot_right(const char *t) { gfx_small(128 - gfx_small_width(t), FOOT_Y + 1, t); }

static void footer_hints(void) {
	foot_key(0, "MENU", "MEN\x12");
	if (!tx_enabled) foot_key(128 - foot_key_width("P1", "BETRIEB"), "P1", "BETRIEB");
	else if (ui_tx_channel_ok()) foot_key(128 - foot_key_width("PTT", "SENDEN"), "PTT", "SENDEN");
	else foot_right("NUR EMPFANG");
}

static void draw_main(uint32_t now) {
	char f[24], t[32];
	anim(now);
	int is_dmr = ui_channel_dmr();
	const struct dmr_call *call = is_dmr && dmr_now && dmr_now->active ? dmr_now : 0;
	// Statuszeile
	const char *state = tx_state == UI_TX_ON ? "SENDEN" : (call || (!is_dmr && sq_open)) ? "EMPFANG" : "RUHE";
	// Kopfleiste durchgehend dunkel; der Zustand steht klein in einem hellen Rahmen mit runden Ecken (Daniel, 08.12.)
	int bw = gfx_small_width(state) + 6; // helles Feld mit runden Ecken, rundum vom dunklen Rand umschlossen
	int x = gfx_small(bw + 7, 2, is_dmr ? "DMR" : "FM");
	gfx_small(x + 4, 2, afu ? "AFU" : "FREI");
	{
		char v[4];
		gfx_fmt_uint(v, (uint32_t)volume);
		// rechts: Akku-Symbol, davor Ladestand in Prozent, davor Lautsprecher mit Stufe (alles klein)
		int bx = 128 - 1 - 9;
		battery_icon(bx);
		int pc = bat_percent(bat_raw);
		if (pc >= 0) {
			char pt[6];
			gfx_fmt_uint(pt, (uint32_t)pc);
			append(pt, "%");
			bx -= gfx_small_width(pt) + 2;
			gfx_small(bx, 2, pt);
		}
		bx -= 3; // Abstand Lautstärke | Prozent
		int vw = gfx_small_width(v);
		gfx_small(bx - 2 - vw, 2, v);
		gfx_text(bx - 2 - vw - 2 - 5, 1, "\x14", 1);
	}
	gfx_invert(0, 0, 128, 9);
	gfx_invert(2, 1, bw, 7);
	gfx_pixel(2, 1, 1), gfx_pixel(bw + 1, 1, 1), gfx_pixel(2, 7, 1), gfx_pixel(bw + 1, 7, 1);
	gfx_small(5, 2, state);
	// Zone (beim Ruf: Ziel des Rufs) und Zähler
	int n = afu ? AFU_N : PMR_N;
	gfx_fmt_uint(f, (uint32_t)channel + 1);
	{
		int k = 0;
		while (f[k]) k++;
		f[k++] = '/';
		gfx_fmt_uint(f + k, (uint32_t)n);
	}
	int cw = gfx_small_width(f); // Zonenzeile schlank in kleiner Schrift (Daniel, 08.12.)
	if (call) {
		t[0] = '\x13', t[1] = 0;
		target_text(t + 1, call->group, call->dst);
		while (t[0] && gfx_small_width(t) > 128 - cw - 6) { // nicht in den Zähler schreiben
			int k = 0;
			while (t[k]) k++;
			t[k - 1] = 0;
		}
		gfx_small(0, 11, t);
	} else {
		gfx_small(0, 11, afu ? (is_dmr ? "DMR 70cm" : "Simplex 70cm") : (is_dmr ? "PMR446 DMR" : "PMR446"));
	}
	gfx_small(128 - cw, 11, f);
	// groß: beim Ruf das Rufzeichen, sonst Kanalnummer + Name
	char cs[12], nm[24];
	if (call) {
		caller(call, cs, nm);
		gfx_text(0, 17, cs, 2);
	} else {
		gfx_fmt_uint(t, (uint32_t)channel + 1);
		int nx = gfx_text(0, 24, t, 1) + 2;
		if (afu) {
			gfx_text(nx, 17, afu_list[channel].name, 2);
		} else {
			char pn[8] = "PMR ";
			gfx_fmt_uint(pn + 4, (uint32_t)channel + 1);
			gfx_text(nx, 17, pn, 2);
		}
	}
	// Zeile darunter: beim Ruf Name/Alias und Zeitschlitz, sonst Ziel (Frequenz bzw. TG) mit Chips
	if (call) {
		nm[14] = 0;
		gfx_text(0, 32, nm[0] ? nm : (call->group ? "Gruppenruf" : "Einzelruf"), 1);
		chip(128, 32, ts_text());
	} else if (is_dmr && afu) {
		const struct chan *c = &afu_list[channel];
		f[0] = '\x13', f[1] = 'T', f[2] = 'G', f[3] = ' ';
		gfx_fmt_uint(f + 4, c->tg);
		gfx_text(0, 32, f, 1);
		int cx = chip(128, 32, power_text());
		char ccs[5] = {'C', 'C', 0, 0, 0};
		gfx_fmt_uint(ccs + 2, c->cc);
		cx = chip(cx - 2, 32, ccs);
		chip(cx - 2, 32, ts_text());
	} else {
		if (afu) {
			gfx_fmt_fixed(f + 1, afu_list[channel].hz / 1000u, 3);
		} else {
			uint32_t hz10 = 44600625u + 1250u * (uint32_t)channel;
			gfx_fmt_fixed(f + 1, hz10 / 10, 4); // 446.0063 MHz (0,1 kHz genau)
		}
		f[0] = '\x13';
		gfx_text(0, 32, f, 1);
		int cx = chip(128, 32, power_text());
		cx = chip(cx - 2, 32, is_dmr ? "CC1" : "12.5K");
		if (is_dmr) chip(cx - 2, 32, ts_text());
	}
	gfx_hline(0, 40, 128); // Regel (Daniel): zwischen allen Bereichen mindestens 1 Pixel Luft
	s_meter(42, now);
	// Fußzeile: Sendesperre, Lautstärke, beim DMR-Ruf Position bzw. ID, sonst Hinweise / zuletzt gehört
	if (vol_shown && now - vol_shown_at > 1500) vol_shown = 0;
	if (tx_state > UI_TX_ON || hint) {
		static const char *const why[] = {"", "", "Senden aus: MENU", "Kein Sendekanal", "Abgleich fehlt",
						  "Zeit um: PTT los", "RF fehlt", "DMR-Senden aus: MENU", "DMR-ID fehlt (CPS)",
						  "Codec fehlt"};
		const char *w = why[tx_state > UI_TX_ON ? tx_state : hint];
		gfx_fill(0, FOOT_Y, 128, 7, 0); // nichts darüber mit invertieren
		gfx_small((128 - gfx_small_width(w)) / 2, FOOT_Y + 1, w);
		gfx_invert(0, FOOT_Y, 128, 7);
		gfx_pixel(0, FOOT_Y, 0), gfx_pixel(127, FOOT_Y, 0), gfx_pixel(0, FOOT_Y + 6, 0), gfx_pixel(127, FOOT_Y + 6, 0);
	} else if (vol_shown) {
		gfx_text(0, 57, "\x14", 1);
		for (int i = 0; i < UI_VOL_MAX; i++) {
			int bx = 10 + i * 6, h = 2 + i * 5 / (UI_VOL_MAX - 1);
			if (i < volume) gfx_fill(bx, 63 - h - 1, 5, h + 1, 1);
			else gfx_fill(bx, 63, 5, 1, 1);
		}
		gfx_fmt_uint(t, (uint32_t)volume);
		foot_right(t);
	} else if (call && call->has_pos) {
		char loc[7];
		dmr_locator(call->lat_e6, call->lon_e6, loc);
		t[0] = 0;
		append(t, loc);
		if (call->has_motion) {
			char v[8];
			gfx_fmt_uint(v, call->speed_kmh);
			append(t, " "), append(t, v), append(t, "km/h ");
			append(t, call->speed_kmh ? dmr_compass(call->course_deg) : "-");
		}
		gfx_small(0, FOOT_Y + 1, t);
	} else if (call) {
		t[0] = 0;
		append(t, "ID ");
		gfx_fmt_uint(t + 3, call->src);
		gfx_small(0, FOOT_Y + 1, t);
		uint32_t s = (now - call->start_ms) / 1000;
		gfx_fmt_uint(f, s);
		append(f, "s");
		foot_right(f);
	} else if (is_dmr && dmr_now && dmr_now->src) { // zuletzt gehört
		caller(dmr_now, cs, nm);
		t[0] = 0;
		append(t, "ZULETZT "), append(t, cs);
		uint32_t s = (now - dmr_now->last_ms) / 1000;
		gfx_fmt_uint(f, s < 60 ? s : s / 60);
		append(f, s < 60 ? "s" : "m");
		gfx_small(0, FOOT_Y + 1, t);
		foot_right(f);
	} else {
		footer_hints();
	}
}

static void draw_list(int contacts) {
	char t[12];
	int n = contacts ? contacts_count() : talkgroups_count();
	gfx_fmt_uint(t, (uint32_t)n);
	bar(contacts ? "KONTAKTE" : "SPRECHGRUPPEN", "");
	gfx_invert(0, 0, 128, 9);
	gfx_text(128 - 2 - 5 - 6 - gfx_text_width(t, 1), 1, t, 1); // Anzahl vor dem Akku
	gfx_invert(0, 0, 128, 9);
	if (!n) {
		gfx_text_center(22, contacts ? "Keine Kontakte" : "Keine Gruppen", 1);
		gfx_text_center(34, "Liste kommt per CPS", 1);
		return;
	}
	// 5 Zeilen à 10 Punkte: Schrift, 1 Punkt Luft, Trennlinie, 1 Punkt Luft (Regel: immer 1 Pixel Luft)
	for (int r = 0; r < 5 && list_pos + r < n; r++) {
		int y = 11 + r * 10;
		if (contacts) {
			const struct contact *c = contact_at(list_pos + r);
			gfx_text(0, y, c->call, 1);
			char nm[8];
			int i = 0;
			for (; i < 6 && c->name[i]; i++) nm[i] = c->name[i];
			nm[i] = 0;
			gfx_text(40, y, nm, 1);
			gfx_fmt_uint(t, c->id);
			gfx_text(125 - gfx_text_width(t, 1), y, t, 1); // Platz für die Bildlaufleiste
		} else {
			const struct talkgroup *g = talkgroup_at(list_pos + r);
			gfx_fmt_uint(t, g->id);
			gfx_text(30 - gfx_text_width(t, 1), y, t, 1);
			gfx_text(36, y, g->name, 1);
		}
		if (r < 4) for (int x = 0; x < 125; x += 2) gfx_pixel(x, y + 8, 1);
	}
	// Bildlaufleiste rechts außen
	if (n > 5) {
		int h = 54 * 5 / n, yy = 10 + (54 - h) * list_pos / (n - 5);
		gfx_fill(127, yy, 1, h, 1);
	}
}

void ui_rssi(int dbm) {
	rssi_now = dbm;
	lvl_t = dbm_to_lvl(dbm);
}

void ui_mic_level(int raw) {
	mic_raw = raw;
	int v = raw < 0 ? 0 : raw * 100 / MIC_PER_BOX;
	lvl_t = v > BOXES * 100 ? BOXES * 100 : v;
}

uint32_t ui_freq_hz(void) {
	return afu ? afu_list[channel].hz : 446006250u + 12500u * (uint32_t)channel;
}

static void draw_menu(void) {
	bar("MENU", "N8");
	int top = menu_pos < MENU_ROWS ? 0 : menu_pos - MENU_ROWS + 1; // Liste rollt mit
	for (int i = top; i < MENU_N && i < top + MENU_ROWS; i++) {
		int y = 10 + (i - top) * 9;
		char d[2] = {(char)('0' + squelch), 0}, m[4];
		gfx_fmt_uint(m, (uint32_t)mic);
		const char *v = i == M_SQUELCH ? (squelch ? d : "AUS") : i == M_MIC ? m : i == M_FMAUDIO ? (fm_analog ? "ANALOG" : "C7000") : i == M_POWER ? (afu ? power_text() : "0.5W FEST") : i == M_TX ? (tx_enabled ? "AN" : "AUS") : i == M_DMRTX ? (dmr_tx_enabled ? "AN" : "AUS")
				: i == M_MODE ? (afu ? "AFU" : pmr_dmr ? "FREI DMR" : "FREI FM") : 0;
		gfx_text(10, y + 1, menu_items[i], 1);
		if (v) gfx_text(128 - 3 - gfx_text_width(v, 1), y + 1, v, 1); // 1 Pixel Luft zur Bildlaufleiste
		if (i == menu_pos) {
			gfx_text(2, y + 1, "\x06", 1);
			gfx_invert(0, y, 126, 9);
		}
	}
	int h = 54 * MENU_ROWS / MENU_N; // Bildlaufleiste
	gfx_fill(127, 10 + (54 - h) * top / (MENU_N - MENU_ROWS), 1, h, 1);
}

static void draw_keytest(uint32_t now) {
	bar("TASTEN", "N8");
	static const struct { enum key k; int x, y, w; const char *t; } b[] = {
		{K_PTT, 0, 12, 22, "PTT"},	   {K_SIDE, 0, 24, 22, "S"},	   {K_VOLUP, 106, 12, 22, "+"},
		{K_VOLDN, 106, 24, 22, "-"},   {K_POWER, 106, 36, 22, "EIN"}, {K_MENU, 26, 28, 24, "MEN"},
		{K_UP, 52, 28, 24, "\x04"},    {K_ESC, 78, 28, 24, "ESC"},    {K_P1, 26, 40, 24, "P1"},
		{K_DOWN, 52, 40, 24, "\x05"},  {K_P2, 78, 40, 24, "P2"},
	};
	uint32_t s = keys_state();
	for (unsigned i = 0; i < sizeof b / sizeof b[0]; i++) {
		gfx_rect(b[i].x, b[i].y, b[i].w, 11);
		gfx_text(b[i].x + (b[i].w - gfx_text_width(b[i].t, 1)) / 2, b[i].y + 2, b[i].t, 1);
		if (s & (1u << b[i].k)) gfx_invert(b[i].x + 1, b[i].y + 1, b[i].w - 2, 9);
	}
	if (last_key < K_COUNT) {
		static const char *const ev[] = {"", "DRUCK", "LANG", "WIEDERH.", "LOS"};
		int x = gfx_text(26, 14, key_name(last_key), 1);
		gfx_text(x + 6, 14, ev[last_ev], 1);
	}
	(void)now;
	gfx_text(2, 56, "ESC LANG = ZUR\x03" "CK", 1);
}

static void draw_display(void) {
	char t[8];
	bar("DISPLAY", "N8");
	gfx_text(2, 13, "KONTRAST", 1);
	gfx_fmt_uint(t, contrast);
	gfx_text(128 - 2 - gfx_text_width(t, 1), 13, t, 1);
	gfx_rect(2, 23, 124, 8);
	gfx_fill(4, 25, contrast * 120 / 63, 4, 1);
	if (!disp_sel) gfx_invert(0, 11, 128, 22);
	char l[12] = "";
	light_name(l);
	gfx_text(2, 37, "LICHT AUS NACH", 1);
	gfx_text(128 - 2 - gfx_text_width(l, 1), 46, l, 1);
	if (disp_sel) gfx_invert(0, 35, 128, 20);
	gfx_text(2, 56, "MENU ZEILE  \x04\x05 WERT", 1);
}

static void line(int y, const char *k, const char *v) {
	gfx_text(2, y, k, 1);
	gfx_text(128 - 2 - gfx_text_width(v, 1), y, v, 1);
}

static void draw_info(const struct ui_status *st, uint32_t now) {
	char t[12];
	bar("INFO", st->usb ? "USB" : "N8");
	line(12, "FIRMWARE", FW_VERSION);
	{ // NF: Lautstärke-Register des AT1846S zurückgelesen und Tonquelle (B18), zur Fehlersuche Lautstärke
		char n[20] = "44=";
		if (st->rf44 >= 0) gfx_fmt_hex(n + 3, (uint32_t)st->rf44, 4);
		else append(n, "-");
		append(n, st->route ? " ANALOG" : " CPU");
		line(21, "NF", n);
	}
	(void)t;

	{ // Akku: geschätzte Spannung, Messwert, Laden
		char b[20] = "-";
		if (bat_raw >= 0) {
			uint32_t mv = bat_mv(bat_raw);
			gfx_fmt_fixed(b, (mv + 5) / 10, 2);
			append(b, "V ");
			char r[6];
			gfx_fmt_uint(r, (uint32_t)bat_percent(bat_raw));
			append(b, r), append(b, "%");
		}
		if (bat_chg) append(b, bat_raw >= BAT_FULL_RAW ? " VOLL" : " L\x01DT");
		line(30 + 9, "AKKU", b);
	}
	if (st->rf) {
		char r[24] = "AT";
		gfx_fmt_hex(r + 2, st->rf_id, 4);
		int n = 6;
		r[n++] = ' ', r[n++] = 'R';
		gfx_fmt_uint(r + n, st->rssi_raw < 0 ? 0 : (uint32_t)st->rssi_raw);
		while (r[n]) n++;
		r[n++] = '/';
		gfx_fmt_uint(r + n, st->rssi_reg < 0 ? 0 : (uint32_t)(st->rssi_reg & 0xFF));
		if (st->sq_thr) {
			while (r[n]) n++;
			r[n++] = ' ', r[n++] = 'Q';
			gfx_fmt_uint(r + n, (uint32_t)st->sq_thr);
		}
		line(48, "RF", r);
	} else {
		line(48, "RF", "KEINE ANTWORT");
	}
	{
		char c[16] = "OK DAC ";
		gfx_fmt_uint(c + 7, (uint32_t)pa_dac);
		line(30, "ABGLEICH", cal_ok_ ? c : "FEHLT");
	}
	char u[16] = "LAUF ", v[16] = "AUSN. ";
	gfx_fmt_uint(u + 5, now / 1000);
	gfx_fmt_uint(v + 6, st->faults);
	line(56, u, v);
}

// DMR-Test: Rohwerte des Basisbands, damit ein Foto vom Display zeigt, was der HR_C7000 empfängt
static void draw_dmrtest(void) {
	char t[24];
	bar("DMR-TEST", "ESC");
	if (!ui_channel_dmr()) {
		gfx_text_center(24, "ERST DMR-KANAL", 1);
		gfx_text_center(34, "W\x01HLEN", 1);
		return;
	}
	if (!dmr_raw) {
		gfx_text_center(28, "BASISBAND AUS", 1);
		return;
	}
	const struct dmr_hw_raw *r = dmr_raw;
	gfx_fmt_hex(t, r->st390, 8);
	line(10, "390", t);
	gfx_fmt_hex(t, r->r41c, 8);
	line(18, "41C", t);
	{ // Sprache: Bursts aus dem Sprachpuffer / dekodierte Rahmen / davon mit Fehlern
		char *q = t;
		gfx_fmt_uint(q, r->v_bursts % 1000u);
		while (*q) q++;
		*q++ = '/';
		gfx_fmt_uint(q, r->v_frames % 10000u);
		while (*q) q++;
		*q++ = '/';
		gfx_fmt_uint(q, r->v_err % 10000u);
		line(26, "SPRACHE", t);
	}
	// Unterbrechungen je Bit, gekürzt auf 3 Stellen
	char *p = t;
	const uint32_t cnt[4] = {r->n_irq[0], r->n_irq[1], r->n_irq[2], r->n_restart}; // TX-/RX-Schlitz, System, Neustarts
	for (int b = 0; b < 4; b++) {
		gfx_fmt_uint(p, cnt[b] % 1000u);
		while (*p) p++;
		*p++ = ' ';
	}
	p[-1] = 0;
	line(34, "IRQ", t);
	p = t;
	gfx_fmt_uint(p, r->n_lc % 10000u);
	while (*p) p++;
	*p++ = '/';
	gfx_fmt_uint(p, r->n_err % 10000u);
	while (*p) p++;
	*p++ = ' ', *p++ = 'C', *p++ = 'C';
	gfx_fmt_uint(p, r->cc);
	line(42, "LC/FEHL", t);
	for (int i = 0; i < 6; i++) gfx_fmt_hex(t + 2 * i, r->lc[i], 2);
	t[12] = ' ';
	for (int i = 0; i < 3; i++) gfx_fmt_hex(t + 13 + 2 * i, r->lc[6 + i], 2);
	gfx_text(2, 52, t, 1);
}

// Vocoder-Test: Rechenzeit je 20-ms-Rahmen und Prüfwert gegen den PC
// LED-Test: Pins B0/B1 einzeln schalten, damit am Gerät klar wird, welche Farbe wo hängt
static void draw_ledtest(void) {
	static const char *const st[] = {"AUS", "NUR B0", "NUR B1", "B0 + B1", "WECHSELND"};
	bar("LED-TEST", "ESC");
	gfx_text_center(14, "WELCHE FARBE?", 1);
	gfx_text_center(26, st[led_test], 2);
	gfx_text_center(46, "\x04\x05 WEITER", 1);
	char t[8] = "1 / 5";
	t[0] = (char)('1' + led_test);
	gfx_text_center(56, t, 1);
}

static void draw_codectest(void) {
	static const char *const slot[] = {"FEHLT", "FALSCH", "ANSCHLUSS?", "BEREIT"};
	const struct ui_codec *r = &codec_res;
	char t[24];
	bar("CODEC-TEST", "");
	if (codec_state != 2) {
		gfx_text_center(28, "PR\x03" "FT ...", 1);
		return;
	}
	line(12, "SLOT V1.06", slot[r->slot & 3]);
	if (r->slot != 3) {
		gfx_fmt_hex(t, r->addr, 7);
		char *q = t;
		while (*q) q++;
		*q++ = ' ';
		gfx_fmt_hex(q, r->word0, 8);
		line(21, "ADR", t);
		if (r->slot == 1) { // FALSCH: Grund, Prüfsumme, erster schlechter 1-KB-Block
			static const char *const why[4] = {"?", "KOPF", "CRC CODE", "CRC TABELLEN"};
			line(30, "GRUND", why[r->reason & 3]);
			gfx_fmt_hex(t, r->code_crc, 8);
			line(39, "CRC CODE", t);
			if (r->blocks) {
				char *q = t;
				gfx_fmt_uint(q, (uint32_t)r->first_bad);
				while (*q) q++;
				*q++ = '/';
				gfx_fmt_uint(q, (uint32_t)r->blocks);
				while (*q) q++;
				*q++ = ' ', *q++ = 'X';
				gfx_fmt_uint(q, (uint32_t)r->bad);
				line(48, "1.BLOCK", t);
			} else {
				line(48, "1.BLOCK", "APP 1.4.1+");
			}
			gfx_text_center(57, "BITTE FOTO SCHICKEN", 1);
			return;
		}
		gfx_text_center(33, "NICHTS MITGESCHRIEBEN", 1);
		gfx_text_center(43, "APP 1.3.1+: FLASHEN", 1);
		gfx_text_center(53, "HOLT V1.06 SELBST", 1);
		return;
	}
	line(21, "CHIP 0X7A", r->chip_ack ? "ANTWORTET" : "STUMM");
	char *p = t;
	*p++ = (char)('0' + r->runs), *p++ = 'X', *p++ = ' ';
	gfx_fmt_hex(p, r->runs ? r->ret[r->runs - 1] : 0, 8);
	line(30, "PR\x03" "FUNG", t);
	p = t;
	*p++ = (char)('0' + (r->flag & 7)), *p++ = ' ';
	gfx_fmt_hex(p, r->key, 8);
	line(39, "MERKER", t);
	gfx_fmt_uint(t, r->ms);
	for (p = t; *p; p++) {
	}
	*p++ = ' ', *p++ = 'M', *p++ = 'S', *p = 0;
	line(48, "ZEIT", t);
	if (r->dec_err < 0) {
		line(57, "DEKODER", "AUS");
	} else { // "12MS/10 E0 P345": Zeit für 10 Rahmen, Fehler, Spitzenwert
		gfx_fmt_uint(t, r->dec_ms10);
		for (p = t; *p; p++) {
		}
		*p++ = 'M', *p++ = 'S', *p++ = ' ', *p++ = 'E';
		gfx_fmt_uint(p, (uint32_t)r->dec_err);
		while (*p) p++;
		*p++ = ' ', *p++ = 'P';
		gfx_fmt_uint(p, (uint32_t)r->dec_peak);
		line(57, "DEKODER", t);
	}
}

static void draw_off(uint32_t now) {
	gfx_text_center(20, "AUS", 2);
	if (now - off_at > 1500) {
		gfx_text_center(42, "NOCH AN: USB AB-", 1);
		gfx_text_center(52, "ZIEHEN ODER AKKU", 1);
	}
}

// Audio-Test: sieben Schalter des NF-Wegs, ▲▼ wählen, MENU schalten, P1 alle an/aus. Lautstärke mit + / −.
static void draw_audiotest(void) {
	static const char *const n[7] = {"QUELLE B18 CPU", "SCHALTER B21", "STUMM AUS B22", "RF-NF 0x30",
					 "TON TAKT A0", "TON PUFFER A0", "CODEC DF.7"};
	char v[12] = "LAUT ";
	gfx_fmt_uint(v + 5, (uint32_t)volume);
	bar("AUDIO", v);
	for (int i = 0; i < 7; i++) {
		int y = 10 + i * 7;
		gfx_small(4, y + 1, n[i]);
		const char *v = (at_bits >> i) & 1 ? "AN" : "AUS";
		if (i == 4 && ((at_bits >> i) & 1)) v = at_mode == 2 ? "AN HW" : at_mode == 1 ? "AN UHR" : "AN ?";
		gfx_small(128 - 3 - gfx_small_width(v), y + 1, v);
		if (i == at_sel) gfx_invert(0, y, 128, 7);
	}
}

void ui_draw(const struct ui_status *st, uint32_t now) {
	sq_thr_now = st->sq_thr;
	now_draw = now;
	gfx_clear();
	switch (screen) {
	case SCR_BOOT: draw_boot(); break;
	case SCR_MAIN: draw_main(now); break;
	case SCR_MENU: draw_menu(); break;
	case SCR_KEYTEST: draw_keytest(now); break;
	case SCR_DISPLAY: draw_display(); break;
	case SCR_INFO: draw_info(st, now); break;
	case SCR_DMRTEST: draw_dmrtest(); break;
	case SCR_CODECTEST: draw_codectest(); break;
	case SCR_LEDTEST: draw_ledtest(); break;
	case SCR_AUDIOTEST: draw_audiotest(); break;
	case SCR_OFF: draw_off(now); break;
	case SCR_CONTACTS: draw_list(1); break;
	case SCR_TGS: draw_list(0); break;
	}
}
