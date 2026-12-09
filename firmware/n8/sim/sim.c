// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Simulator für die Oberfläche: spielt Tastendrücke durch und schreibt jeden Bildschirm als PPM-Bild (4-fach
// vergrößert, Farben wie ein graues LCD). Aufruf über "make sim"; die PNGs für die Doku entstehen mit ImageMagick.
#include <stdio.h>
#include <string.h>
#include "../contacts.h"
#include "../dmr.h"
#include "../dmr_hw.h"
#include "../gfx.h"
#include "../keys.h"
#include "../ui.h"

uint32_t keys_hw_scan(void) { return 0; }
void keys_hw_init(void) {}

static uint32_t now;
static uint32_t held;
static const struct ui_status st = {0x100, 2, 1, 0, 1, 0x1846, 18, 0x120C, 23, 0x07AA, 1};

static void shot(const char *name);
static void tap(enum key k);
// Im Menü bis zum Punkt mit diesem Namen weiterschalten
static void menu_to(const char *name) {
	for (int i = 0; i < 20 && strcmp(ui_menu_item(), name); i++) tap(K_DOWN);
}
static void run(uint32_t ms) {
	for (uint32_t i = 0; i < ms; i += 5) {
		now += 5;
		keys_feed(held, now);
		enum key k;
		enum key_event e;
		while (keys_next(&k, &e)) ui_event(k, e, now);
		ui_tick(now);
		ui_take_request();
	}
}

static void press(enum key k) { held |= 1u << k, run(60); }
static void release(enum key k) { held &= ~(1u << k), run(60); }
static void tap(enum key k) { press(k), release(k); }

static void shot(const char *name) {
	ui_draw(&st, now);
	char fn[64];
	snprintf(fn, sizeof fn, "%s.ppm", name);
	FILE *f = fopen(fn, "wb");
	const int S = 4, B = 8;
	int w = GFX_W * S + 2 * B, h = GFX_H * S + 2 * B;
	fprintf(f, "P6\n%d %d\n255\n", w, h);
	for (int y = 0; y < h; y++)
		for (int x = 0; x < w; x++) {
			int px = (x - B) / S, py = (y - B) / S, on = 0;
			if (x >= B && y >= B && px < GFX_W && py < GFX_H) on = gfx_fb[py >> 3][px] >> (py & 7) & 1;
			unsigned char c[3] = {0xB8, 0xC4, 0xB0};
			if (on) c[0] = 0x1E, c[1] = 0x26, c[2] = 0x22;
			fwrite(c, 1, 3, f);
		}
	fclose(f);
	printf("%s\n", fn);
}

int main(void) {
	ui_init(now);
	ui_cal(1, 812); // Beispielwert für die Info-Seite
	ui_battery(430, 0); // Akku: zwei Balken (Messwert 430 = etwa 3,75 V)
	run(100);
	shot("01-start");
	run(1600);
	ui_rssi(-128); // nur Rauschen
	run(3000);
	ui_rssi(-119); // schwaches Signal unter der Squelch-Schwelle: Rauschabstand zeigt es in Ruhe
	run(600);
	shot("02-afu");
	// Film: ein Signal kommt, schwankt und geht wieder (40 Bilder je Sekunde, jedes 2. als Bild)
	static const int sig[] = {-128, -128, -84, -84, -86, -90, -88, -95, -101, -99, -104, -128, -128, -128};
	int frame = 0;
	for (unsigned i = 0; i < sizeof sig / sizeof sig[0]; i++) {
		ui_rssi(sig[i]);
		ui_squelch_open(sig[i] > -120);
		for (int j = 0; j < 8; j++) {
			char fn[32];
			run(50);
			snprintf(fn, sizeof fn, "anim/%03d", frame++);
			if (i == 4 && j == 7) shot("02b-empfang");
			shot(fn);
		}
	}
	ui_rssi(-999);
	ui_squelch_open(0);
	press(K_PTT);
	ui_tx(UI_TX_OFF_MENU, 0); // so meldet main.c PTT bei Menü SENDEN = AUS
	shot("03-ptt-gesperrt");
	release(K_PTT);
	ui_tx(UI_TX_IDLE, 0);
	tap(K_ESC); // Hinweis bestätigen
	tap(K_P1);
	tap(K_UP);
	tap(K_UP);
	shot("04-freifunk-pmr3");
	tap(K_VOLUP);
	shot("05-lautstaerke");
	run(1600);
	tap(K_MENU);
	menu_to("SENDEN");
	tap(K_MENU); // SENDEN: AN
	shot("06-menue");
	tap(K_ESC);
	press(K_PTT);
	ui_tx(UI_TX_ON, 173);
	ui_mic_level(58); // Sprechen: Mikrofonpegel statt S-Meter
	run(400);
	shot("07-senden");
	release(K_PTT);
	ui_tx(UI_TX_IDLE, 0);
	tap(K_MENU);
	menu_to("TASTENTEST");
	tap(K_MENU);
	press(K_MENU);
	shot("08-tastentest");
	release(K_MENU);
	press(K_ESC);
	run(1000);
	release(K_ESC);
	menu_to("DISPLAY");
	tap(K_MENU);
	shot("09-display");
	tap(K_MENU);
	shot("09b-display-licht");
	tap(K_ESC);
	menu_to("INFO");
	tap(K_MENU);
	run(61000);
	shot("10-info");
	tap(K_ESC);

	// Kontakte und Sprechgruppen (Beispieldaten, wie sie später das CPS schreibt)
	static const struct contact cs[] = {
		{2620001, "DN9AAA", "Anna"},	{2620002, "DN9BBB", "Bernd"},  {2620003, "DN9CCC", "Clara"},
		{2620004, "DN9DDD", "Dieter"},	{2620005, "DN9EEE", "Emma"},   {2620006, "DN9FFF", "Frank"},
		{2620007, "DN9GGG", "Greta"},	{2621001, "DN9N8", "N8schicht"},
	};
	static const struct talkgroup tgs[] = {
		{9, "Lokal"}, {91, "Weltweit"}, {92, "Europa"}, {262, "Deutschland"}, {2622, "Niedersachsen"},
		{9990, "Echo"}, {26200, "N8schicht"},
	};
	static uint8_t blk[512];
	if (!contacts_load(blk, contacts_build(blk, sizeof blk, cs, 8, tgs, 7))) printf("Kontaktblock ungültig\n");
	menu_to("KONTAKTE"); // steht noch im Menü (nach INFO)
	tap(K_MENU);
	shot("12-kontakte");
	tap(K_ESC);
	menu_to("SPRECHGRUPPEN");
	tap(K_MENU);
	shot("13-sprechgruppen");
	tap(K_ESC);
	tap(K_ESC);

	// DMR: Relaiskanal (AFU, letzter Kanal), Ruhe, dann Rufe. P1 zweimal: Frei FM -> Frei DMR -> AFU
	tap(K_P1);
	tap(K_P1);
	tap(K_DOWN);
	ui_rssi(-127);
	run(3000);
	shot("14-dmr-ruhe");
	static struct dmr_call call;
	uint8_t lc[9], ta[4][9];
	ui_dmr(&call);
	dmr_lc_voice(lc, 1, 262, 2621001); // bekannter Kontakt
	dmr_lc(&call, lc, now);
	ui_rssi(-89);
	ui_squelch_open(1);
	run(900);
	dmr_lc(&call, lc, now);
	shot("15-dmr-ruf");
	dmr_call_end(&call, now);
	ui_squelch_open(0);
	ui_rssi(-127);
	run(800);
	dmr_lc_voice(lc, 1, 2622, 2629876); // unbekannte ID mit Talker Alias
	dmr_lc(&call, lc, now);
	int n = dmr_lc_ta(ta, "DO9XYZ Peter Hoexter");
	for (int i = 0; i < n; i++) dmr_lc(&call, ta[i], now);
	ui_rssi(-101);
	ui_squelch_open(1);
	run(1200);
	shot("16-dmr-alias");
	dmr_lc_gps(lc, 51729000, 9208000, 1); // Position, 10 s später 140 m weiter westlich
	dmr_lc(&call, lc, now);
	run(10000);
	dmr_lc_gps(lc, 51729000, 9205990, 1);
	dmr_lc(&call, lc, now);
	run(200);
	shot("17-dmr-position");
	dmr_call_end(&call, now);
	ui_squelch_open(0);
	ui_rssi(-127);
	run(25000);
	shot("18-dmr-zuletzt");
	ui_dmr(0);

	// Menü › DMR-Test mit Beispielwerten (am Gerät kommen sie aus dem Basisband)
	static struct dmr_hw_raw raw = {.st390 = 0x00000014, .r41c = 0x00000203, .r404 = 0x0011, .r408 = 0x0040,
					.n_irq = {0, 412, 377, 0}, .n_restart = 5, .n_lc = 12, .n_err = 1, .cc = 1,
					.lc = {0x00, 0x00, 0x00, 0x00, 0x01, 0x06, 0x28, 0x02, 0x9A, 0x4F, 0x21, 0x07}};
	ui_dmr_raw(&raw);
	ui_show(SCR_DMRTEST);
	run(100);
	shot("19-dmr-test");
	{ // Beispielwerte, nur für das Bild: Codec-Slot fehlt bzw. geladen
		struct ui_codec c = {0, 0, {0, 0, 0}, 0, 0, 0, 0, 0x3022000u, 0xFFFFFFFFu, -1, 0, 0, 0, 0, 0, 0, 0};
		ui_codec_result(&c);
		ui_show(SCR_CODECTEST);
		run(100);
		shot("20b-codec-fehlt");
		c = (struct ui_codec){3, 3, {1, 1, 1}, 412, 1, 1, 0x00000000u, 0x3022000u, 0x4F43384Eu, 0, 38, 412, 0, 0, 0, 0, 0};
		ui_codec_result(&c);
		run(100);
		shot("20-codec-test");
	}
	ui_show(SCR_MAIN);

	// Freifunk DMR auf PMR446 Kanal 1 (P1: AFU -> Frei FM -> Frei DMR), Ruhe und ein Ruf
	tap(K_P1);
	tap(K_P1);
	ui_rssi(-127);
	run(3000);
	shot("21-frei-dmr-pmr1");
	ui_dmr(&call);
	dmr_lc_voice(lc, 1, 99, 2621001);
	dmr_lc(&call, lc, now);
	ui_rssi(-79);
	run(900);
	dmr_lc(&call, lc, now);
	shot("22-frei-dmr-ruf");
	dmr_call_end(&call, now);
	ui_rssi(-127);
	run(800);
	tap(K_MENU);
	menu_to("BETRIEB");
	shot("23-menue-betrieb");
	menu_to("LED-TEST");
	tap(K_MENU);
	tap(K_UP);
	tap(K_UP);
	shot("24-led-test");
	tap(K_ESC);
	tap(K_ESC);
	// Hinweis bleibt nach dem Loslassen der PTT stehen, bis eine Taste ihn bestätigt (LED blitzt gelb)
	press(K_PTT);
	ui_tx(UI_TX_BAND, 0);
	release(K_PTT);
	ui_tx(UI_TX_IDLE, 0);
	run(300);
	shot("25-hinweis");
	tap(K_ESC);

	// AFU DMR-Direktkanal: beide Zeitschlitze (TS1/2)
	tap(K_P1);
	tap(K_UP);
	tap(K_UP);
	tap(K_UP);
	ui_dmr(0);
	run(500);
	shot("26-dmr-direkt");

	// Mikrofonverstärkung im Menü, Akku beim Laden und fast leer
	tap(K_MENU);
	menu_to("MIKROFON");
	tap(K_MENU);
	shot("27-menue-mikrofon");
	menu_to("DMR-SENDEN");
	shot("31-menue-dmr-senden");
	menu_to("LEISTUNG");
	tap(K_MENU);
	tap(K_MENU);
	tap(K_MENU);
	shot("27b-menue-leistung");
	tap(K_MENU);
	tap(K_MENU); // zurück auf 0,5 W
	menu_to("AUDIO-TEST");
	tap(K_MENU);
	tap(K_DOWN);
	tap(K_DOWN);
	tap(K_DOWN);
	tap(K_DOWN);
	tap(K_MENU);
	shot("30-audio-test");
	tap(K_ESC);
	tap(K_ESC);
	ui_battery(440, 1);
	run(700);
	shot("28-akku-laedt");
	ui_battery(350, 0);
	run(1100);
	shot("29-akku-leer");
	ui_battery(430, 0);

	press(K_POWER);
	run(3100);
	shot("11-aus");
	return 0;
}
