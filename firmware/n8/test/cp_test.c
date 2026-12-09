// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Codeplug-Abbild (cp.c): bauen, prüfen, Fehler erkennen, übernehmen. Schreibt build/cp_default.bin für den
// Gegentest im CPS (packages/n8_gd73/test).
#include <stdio.h>
#include <string.h>
#include "../cp.h"
#include "../ui.h"
#include "../contacts.h"

static int fails;
#define CHECK(c)                                                                                                       \
	do {                                                                                                           \
		if (!(c)) printf("FEHLER %s:%d %s\n", __FILE__, __LINE__, #c), fails++;                                \
	} while (0)

static uint8_t img[CP_MAX];

int main(int argc, char **argv) {
	ui_init(0);
	uint32_t n = cp_build(img, sizeof img);
	CHECK(n > CP_HDR + CP_SET_LEN);
	CHECK(cp_check(img, n) == CP_OK);
	if (argc > 1) {
		FILE *f = fopen(argv[1], "wb");
		if (f) fwrite(img, 1, n, f), fclose(f);
	}
	img[CP_HDR + 40] ^= 1;
	CHECK(cp_check(img, n) == CP_E_CRC);
	img[CP_HDR + 40] ^= 1;
	CHECK(cp_check(img, n - 1) == CP_E_MAGIC);

	// Kanäle ändern, Abbild neu bauen, Standard setzen, Abbild übernehmen: Liste muss wieder da sein
	struct ui_chan ch[3] = {{433500000u, "TEST A", 1, 0, 0, 0, 0, 0, 0},
				{439000000u, "RELAIS DMR", 0, 1, 2, 7, 26232, 0, 0},
				{446006250u, "PMR 1", 1, 0, 0, 0, 0, 0, 0}};
	ui_set_channels(ch, 3);
	struct ui_settings s;
	ui_get_settings(&s);
	strcpy(s.callsign, "DL1ABC");
	strcpy(s.line1, "HALLO");
	s.squelch = 7, s.power_mw = 1000, s.light_s = 30, s.dmr_id = 2621234;
	ui_apply_settings(&s);
	n = cp_build(img, sizeof img);
	CHECK(cp_check(img, n) == CP_OK);
	ui_set_channels(0, 0);
	struct ui_settings d = {0};
	ui_apply_settings(&d);
	CHECK(ui_channel_count() == 6);
	CHECK(cp_apply(img, n) == CP_OK);
	CHECK(ui_channel_count() == 3);
	CHECK(strcmp(ui_channel_at(1)->name, "RELAIS DMR") == 0);
	CHECK(ui_channel_at(1)->tx == 0 && ui_channel_at(1)->cc == 7 && ui_channel_at(1)->ts == 2);
	CHECK(ui_channel_at(1)->tg == 26232);
	CHECK(ui_channel_at(2)->hz == 446006250u && ui_channel_at(2)->tx == 1);
	ui_get_settings(&d);
	CHECK(strcmp(d.callsign, "DL1ABC") == 0 && strcmp(d.line1, "HALLO") == 0);
	CHECK(d.squelch == 7 && d.power_mw == 1000 && d.light_s == 30 && d.dmr_id == 2621234);
	// Gerätezustand eintragen und wiederherstellen
	ui_get_settings(&d);
	d.volume = 13, d.mic = 2, d.contrast = 30;
	ui_apply_settings(&d);
	CHECK(cp_patch_settings(img, n) == 1);
	CHECK(cp_patch_settings(img, n) == 0);
	CHECK(cp_check(img, n) == CP_OK);
	d.volume = 1, d.mic = 9;
	ui_apply_settings(&d);
	CHECK(cp_apply(img, n) == CP_OK);
	CHECK(ui_volume() == 13 && ui_mic() == 2 && ui_contrast() == 30);
	printf("cp_test: %s\n", fails ? "FEHLER" : "alles gut");
	return fails != 0;
}
