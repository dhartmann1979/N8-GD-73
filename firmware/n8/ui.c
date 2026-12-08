// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Oberfläche der N8-GD-73-Firmware. Aufbau wie beim N8-GD-88: Statuszeile oben (invertiert), darunter Kanal und
// Frequenz groß, S-Meter, unten Betriebsart oder Sendezustand. MENU öffnet das Menü, ESC geht zurück.
// Lautstärke mit den Seitentasten + und -. Senden ist nach jedem Einschalten AUS (Menü SENDEN).
#include "ui.h"
#include "gfx.h"
#include "version.h"

static enum ui_screen screen = SCR_BOOT;
static uint32_t boot_at, off_at;
static int menu_pos, afu = 1, channel;
static int volume = 4, squelch = 4, tx_enabled;
static uint32_t vol_shown_at;
static int vol_shown;
static enum ui_tx tx_state = UI_TX_IDLE;
static uint32_t tx_secs;
static int sq_open, cal_ok_, pa_dac;
static uint8_t contrast = 26; // am GD-73 ausprobiert (Daniel, 08.12.2026); Originalfirmware: 28 (0x1C)
static int light = 1, inverted;
static enum ui_request request;
static enum key last_key = K_COUNT;
static enum key_event last_ev;

// Kanallisten nur zur Anzeige (kein Funk in 0.1). Frequenzen in kHz.
static const uint32_t afu_ch[] = {433500, 433400, 433600, 438400, 439100};
static const char *const afu_name[] = {"ANRUF 70CM", "SIMPLEX", "SIMPLEX", "RELAIS", "RELAIS DMR"};
static const uint8_t afu_tx[] = {1, 1, 1, 0, 0}; // Relaisausgaben: nur hören
#define AFU_N (int)(sizeof afu_ch / sizeof afu_ch[0])
#define PMR_N 16 // PMR446: 446,00625 MHz + n * 12,5 kHz

static const char *const menu_items[] = {"TASTENTEST", "DISPLAY", "SQUELCH", "SENDEN", "INFO", "AUSSCHALTEN"};
enum { M_KEYS, M_DISPLAY, M_SQUELCH, M_TX, M_INFO, M_OFF };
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
int ui_tx_enabled(void) { return tx_enabled; }
int ui_ptt(void) { return screen == SCR_MAIN && (keys_state() & (1u << K_PTT)); }
void ui_tx(enum ui_tx s, uint32_t secs) { tx_state = s, tx_secs = secs; }
void ui_squelch_open(int open) { sq_open = open; }
void ui_cal(int ok, int dac) { cal_ok_ = ok, pa_dac = dac; }

// Senden nur auf erlaubten Frequenzen: Freifunk = PMR446 (446,0-446,2 MHz), AFU = Simplex-Kanäle im 70-cm-Band
int ui_tx_channel_ok(void) {
	uint32_t hz = ui_freq_hz();
	if (!afu) return hz > 446000000u && hz < 446200000u;
	return afu_tx[channel] && hz >= 430000000u && hz <= 440000000u;
}

void ui_init(uint32_t now) {
	boot_at = now;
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

void ui_tick(uint32_t now) {
	if (screen == SCR_BOOT && now - boot_at > 1500) screen = SCR_MAIN;
	if (!(keys_state() & (1u << K_POWER))) power_released = 1;
	if (power_released && screen != SCR_OFF && keys_held_ms(K_POWER, now) >= KEY_POWER_OFF_MS) power_off(now);
}

void ui_event(enum key k, enum key_event e, uint32_t now) {
	last_key = k, last_ev = e;
	if (screen == SCR_BOOT && e == KE_PRESS) screen = SCR_MAIN;
	if ((k == K_VOLUP || k == K_VOLDN) && screen != SCR_KEYTEST && (e == KE_PRESS || e == KE_REPEAT)) {
		if (k == K_VOLUP && volume < UI_VOL_MAX) volume++;
		if (k == K_VOLDN && volume > 0) volume--;
		request = UI_REQ_VOLUME;
		vol_shown = 1, vol_shown_at = now;
		return;
	}
	if (tx_state == UI_TX_ON && k != K_PTT) return; // beim Senden keine Kanalwechsel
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
		if (k == K_P1 && e == KE_PRESS) afu = !afu, channel = 0;
		if (k == K_MENU && e == KE_PRESS) screen = SCR_MENU;
		break;
	}
	case SCR_MENU:
		if (k == K_UP) menu_pos = (menu_pos + MENU_N - 1) % MENU_N;
		if (k == K_DOWN) menu_pos = (menu_pos + 1) % MENU_N;
		if (k == K_ESC) screen = SCR_MAIN;
		if (k == K_MENU && e == KE_PRESS) {
			if (menu_pos == M_KEYS) screen = SCR_KEYTEST;
			if (menu_pos == M_DISPLAY) screen = SCR_DISPLAY;
			if (menu_pos == M_SQUELCH) squelch = (squelch + 1) % 10;
			if (menu_pos == M_TX) tx_enabled = !tx_enabled;
			if (menu_pos == M_INFO) screen = SCR_INFO;
			if (menu_pos == M_OFF) power_off(now);
		}
		break;
	case SCR_KEYTEST: // ESC lang drücken beendet, damit ESC selbst testbar bleibt
		break;
	case SCR_DISPLAY:
		if (k == K_UP && contrast < 63) contrast++, request = UI_REQ_CONTRAST;
		if (k == K_DOWN && contrast > 0) contrast--, request = UI_REQ_CONTRAST;
		if (k == K_MENU && e == KE_PRESS) light = !light, request = UI_REQ_LIGHT;
		if (k == K_ESC) screen = SCR_MENU;
		break;
	case SCR_INFO:
		if (k == K_ESC || k == K_MENU) screen = SCR_MENU;
		break;
	default:
		break;
	}
}

// ───────────── Zeichnen ─────────────

// Statuszeile: schwarzer Balken, Texte hell (invertiert)
static void bar(const char *left, const char *mid) {
	gfx_text(2, 1, left, 1);
	gfx_text((128 - gfx_text_width(mid, 1)) / 2, 1, mid, 1);
	gfx_text(128 - 2 - 5, 1, "\x07", 1); // Akku (Stand noch unbekannt)
	gfx_invert(0, 0, 128, 9);
}

static void draw_boot(void) {
	gfx_rect(0, 0, 128, 64);
	gfx_text_center(6, "N8", 4);
	gfx_text_center(40, "GD-73", 1);
	gfx_text_center(50, "FIRMWARE " FW_VERSION, 1);
}

// Große Frequenz: Ziffern 3-fach (18 Punkte Vorschub), der Punkt schmal (6 Punkte). Liefert das x dahinter.
static int big_freq(int x, int y, const char *f) {
	for (; *f; f++) {
		char c[2] = {*f, 0};
		if (*f == '.') {
			gfx_fill(x + 1, y + 18, 3, 3, 1);
			x += 6;
		} else {
			gfx_text(x, y, c, 3);
			x += 18;
		}
	}
	return x;
}

// S-Meter: S0 bis S9 (je 6 dB, S9 = -93 dBm) und bis +40 dB darüber, 23 Segmente, mit Spitzenwert-Marke.
static void s_meter(int y, int dbm, int peak_dbm) {
	const int x0 = 12, seg = 4, n = 23; // 0-17: S1..S9 in halben Stufen, 18-22: +10..+40 (je 2 Segmente/... grob)
	gfx_text(2, y, "S", 1);
	int lvl = -1, pk = -1;
	if (dbm > -200) {
		int sx2 = (dbm + 147) / 3; // halbe S-Stufen ab S0 (-147 dBm)
		lvl = sx2 <= 18 ? sx2 - 1 : 18 + (dbm + 93) / 10 + ((dbm + 93) % 10 ? 1 : 0) - 1;
		int px2 = (peak_dbm + 147) / 3;
		pk = px2 <= 18 ? px2 - 1 : 18 + (peak_dbm + 93) / 10;
	}
	for (int i = 0; i < n; i++) {
		int x = x0 + i * seg, h = i < 18 ? 3 + i / 6 : 6;
		if (i <= lvl)
			gfx_fill(x, y + 7 - h, seg - 1, h, 1);
		else
			gfx_fill(x, y + 6, seg - 1, 1, 1);
	}
	if (pk >= 0 && pk < n) gfx_fill(x0 + pk * seg, y, seg - 1, 7, 1);
	char t[8];
	if (dbm <= -200) {
		t[0] = '-', t[1] = 0;
	} else if (dbm <= -93) {
		int su = (dbm + 147) / 6;
		t[0] = 'S', t[1] = (char)('0' + (su < 0 ? 0 : su > 9 ? 9 : su)), t[2] = 0;
	} else {
		t[0] = '+';
		gfx_fmt_uint(t + 1, (uint32_t)((dbm + 93) / 10 * 10));
	}
	gfx_text(128 - 1 - gfx_text_width(t, 1), y, t, 1);
}

static int rssi_now = -999, rssi_peak = -999;
static uint32_t peak_at;

static void draw_main(uint32_t now) {
	char f[16], t[12];
	// Statuszeile: Betriebsart, Kanal, Akku
	int n = 0;
	const char *p = afu ? "KANAL " : "PMR ";
	while (*p) t[n++] = *p++;
	gfx_fmt_uint(t + n, (uint32_t)channel + 1);
	bar(afu ? "AFU" : "FREI", t);
	// Kanalname
	gfx_text_center(12, afu ? afu_name[channel] : "PMR446", 1);
	// Frequenz groß
	if (afu) {
		gfx_fmt_fixed(f, afu_ch[channel], 3); // kHz -> MHz
		big_freq((128 - (6 * 18 + 6)) / 2, 21, f);
	} else {
		uint32_t hz10 = 44600625u + 1250u * (uint32_t)channel; // 446,00625 MHz + n * 12,5 kHz, in 10 Hz
		gfx_fmt_fixed(f, hz10 / 100, 3);
		int x = big_freq(1, 21, f);
		gfx_fmt_uint(t, hz10 % 100);
		if (t[1] == 0) t[1] = t[0], t[0] = '0', t[2] = 0;
		gfx_text(x + 1, 21 + 14, t, 1);
	}
	// S-Meter, Spitzenwert hält 1,5 s
	if (rssi_now > rssi_peak || now - peak_at > 1500) rssi_peak = rssi_now, peak_at = now;
	s_meter(45, rssi_now, rssi_peak);
	// Fußzeile: Sendezustand, sonst Lautstärke (nach + / -) oder Betriebsart
	gfx_hline(0, 54, 128);
	if (vol_shown && now - vol_shown_at > 1500) vol_shown = 0;
	if (tx_state == UI_TX_ON) {
		char s[16] = "SENDEN ";
		gfx_fmt_uint(s + 7, tx_secs);
		int k = 0;
		while (s[k]) k++;
		s[k++] = 'S', s[k] = 0;
		gfx_text_center(56, s, 1);
		gfx_invert(0, 55, 128, 9);
		gfx_fill(0, 10, 128, 1, 1); // Rahmen oben: sendet
	} else if (tx_state > UI_TX_ON) {
		static const char *const why[] = {"", "", "SENDEN AUS: MENU", "KEIN SENDEKANAL", "ABGLEICH FEHLT",
						  "ZEIT UM: PTT LOS", "RF FEHLT"};
		gfx_text_center(56, why[tx_state], 1);
		gfx_invert(0, 55, 128, 9);
	} else if (vol_shown) {
		gfx_text(1, 56, "LAUT", 1);
		for (int i = 0; i < UI_VOL_MAX; i++) {
			int x = 30 + i * 10;
			if (i < volume)
				gfx_fill(x, 63 - (3 + i), 8, 3 + i, 1);
			else
				gfx_fill(x, 62, 8, 1, 1);
		}
	} else {
		gfx_text(1, 56, sq_open ? "FM RX" : "FM 12.5K", 1);
		gfx_text(56, 56, "0.5W", 1);
		const char *r = tx_enabled ? (ui_tx_channel_ok() ? "TX AN" : "NUR RX") : "SIMPLEX";
		gfx_text(128 - 1 - gfx_text_width(r, 1), 56, r, 1);
	}
}

void ui_rssi(int dbm) { rssi_now = dbm; }

uint32_t ui_freq_hz(void) {
	return afu ? afu_ch[channel] * 1000u : 446006250u + 12500u * (uint32_t)channel;
}

static void draw_menu(void) {
	bar("MENU", "N8");
	for (int i = 0; i < MENU_N; i++) {
		int y = 10 + i * 9;
		char d[2] = {(char)('0' + squelch), 0};
		const char *v = i == M_SQUELCH ? (squelch ? d : "AUS") : i == M_TX ? (tx_enabled ? "AN" : "AUS") : 0;
		gfx_text(10, y + 1, menu_items[i], 1);
		if (v) gfx_text(128 - 2 - gfx_text_width(v, 1), y + 1, v, 1);
		if (i == menu_pos) {
			gfx_text(2, y + 1, "\x06", 1);
			gfx_invert(0, y, 128, 9);
		}
	}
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
	gfx_text(2, 14, "KONTRAST", 1);
	gfx_fmt_uint(t, contrast);
	gfx_text(128 - 2 - gfx_text_width(t, 1), 14, t, 1);
	gfx_rect(2, 24, 124, 8);
	gfx_fill(4, 26, contrast * 120 / 63, 4, 1);
	gfx_text(2, 36, "LICHT (MENU)", 1);
	gfx_text(128 - 2 - gfx_text_width(light ? "AN" : "AUS", 1), 36, light ? "AN" : "AUS", 1);
	gfx_text(2, 56, "\x04\x05 KONTRAST ESC ZUR\x03CK", 1);
}

static void line(int y, const char *k, const char *v) {
	gfx_text(2, y, k, 1);
	gfx_text(128 - 2 - gfx_text_width(v, 1), y, v, 1);
}

static void draw_info(const struct ui_status *st, uint32_t now) {
	char t[12];
	bar("INFO", "N8");
	line(12, "FIRMWARE", FW_VERSION);
	gfx_fmt_hex(t, st->clock_action, 3);
	line(21, st->timer ? "TAKT" : "TAKT (GESCH.)",
	     (st->clock_action & 0xC0) ? "FEHLER" : (st->clock_action & 1) ? "GESTELLT" : "OK 168MHZ");

	line(30 + 9, "USB", st->usb ? "VERBUNDEN" : "-");
	if (st->rf) {
		char r[16] = "AT";
		gfx_fmt_hex(r + 2, st->rf_id, 4);
		int n = 6;
		r[n++] = ' ', r[n++] = 'R';
		gfx_fmt_uint(r + n, st->rssi_raw < 0 ? 0 : (uint32_t)st->rssi_raw);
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

static void draw_off(uint32_t now) {
	gfx_text_center(20, "AUS", 2);
	if (now - off_at > 1500) {
		gfx_text_center(42, "NOCH AN: USB AB-", 1);
		gfx_text_center(52, "ZIEHEN ODER AKKU", 1);
	}
}

void ui_draw(const struct ui_status *st, uint32_t now) {
	gfx_clear();
	switch (screen) {
	case SCR_BOOT: draw_boot(); break;
	case SCR_MAIN: draw_main(now); break;
	case SCR_MENU: draw_menu(); break;
	case SCR_KEYTEST: draw_keytest(now); break;
	case SCR_DISPLAY: draw_display(); break;
	case SCR_INFO: draw_info(st, now); break;
	case SCR_OFF: draw_off(now); break;
	}
}
