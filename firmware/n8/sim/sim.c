// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Simulator für die Oberfläche: spielt Tastendrücke durch und schreibt jeden Bildschirm als PPM-Bild (4-fach
// vergrößert, Farben wie ein graues LCD). Aufruf über "make sim"; die PNGs für die Doku entstehen mit ImageMagick.
#include <stdio.h>
#include "../gfx.h"
#include "../keys.h"
#include "../ui.h"

uint32_t keys_hw_scan(void) { return 0; }
void keys_hw_init(void) {}

static uint32_t now;
static uint32_t held;
static const struct ui_status st = {0x100, 1, 1, 0, 1, 0x1846, 52};

static void shot(const char *name);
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
	tap(K_P1);
	tap(K_UP);
	tap(K_UP);
	shot("04-freifunk-pmr3");
	tap(K_VOLUP);
	shot("05-lautstaerke");
	run(1600);
	tap(K_MENU);
	tap(K_DOWN);
	tap(K_DOWN);
	tap(K_DOWN);
	tap(K_MENU); // SENDEN: AN
	shot("06-menue");
	tap(K_ESC);
	press(K_PTT);
	ui_tx(UI_TX_ON, 173);
	ui_rssi(-999);
	shot("07-senden");
	release(K_PTT);
	ui_tx(UI_TX_IDLE, 0);
	tap(K_MENU);
	tap(K_UP);
	tap(K_UP);
	tap(K_UP);
	tap(K_MENU);
	press(K_MENU);
	shot("08-tastentest");
	release(K_MENU);
	press(K_ESC);
	run(1000);
	release(K_ESC);
	tap(K_DOWN);
	tap(K_MENU);
	shot("09-display");
	tap(K_ESC);
	tap(K_DOWN);
	tap(K_DOWN);
	tap(K_DOWN);
	tap(K_MENU);
	run(61000);
	shot("10-info");
	tap(K_ESC);
	tap(K_ESC);
	press(K_POWER);
	run(3100);
	shot("11-aus");
	return 0;
}
