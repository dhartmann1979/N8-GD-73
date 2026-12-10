// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Bildaufbau der N8-Optik (docs/optik.md). Bekommt das Bild, das die Originalfirmware gezeichnet hätte, und setzt
// daraus das N8-Bild in gfx_fb zusammen. Läuft im N8-Task auf dem Gerät und im Simulator (sim/).
#include "optik.h"
#include "../n8/gfx.h"

void optik_init(void) {}

int optik_animating(void) { return 0; }

// Startlogo wie in der N8-Firmware (firmware/n8/ui.c): Mond mit Sternen, großes geglättetes „N8“, darunter GD-73
static void star(int x, int y, int big) {
	gfx_pixel(x, y, 1), gfx_pixel(x - 1, y, 1), gfx_pixel(x + 1, y, 1), gfx_pixel(x, y - 1, 1), gfx_pixel(x, y + 1, 1);
	if (big) gfx_pixel(x - 2, y, 1), gfx_pixel(x + 2, y, 1), gfx_pixel(x, y - 2, 1), gfx_pixel(x, y + 2, 1);
}

static void boot_logo(void) {
	gfx_clear();
	gfx_rect(0, 0, 128, 64);
	gfx_pixel(0, 0, 0), gfx_pixel(127, 0, 0), gfx_pixel(0, 63, 0), gfx_pixel(127, 63, 0);
	const int cx = 25, cy = 27, r = 15, ox = cx + 7, oy = cy - 5, r2 = 13;
	for (int y = cy - r; y <= cy + r; y++)
		for (int x = cx - r; x <= cx + r; x++) {
			int dx = x - cx, dy = y - cy, ex = x - ox, ey = y - oy;
			if (dx * dx + dy * dy <= r * r && ex * ex + ey * ey > r2 * r2) gfx_pixel(x, y, 1);
		}
	star(42, 10, 1);
	star(37, 28, 0);
	star(47, 22, 0);
	gfx_text(59, 7, "N8", 4);
	gfx_text(61, 7, "N8", 4);
	gfx_text(60, 7, "N8", 4);
	gfx_text(82 - gfx_text_width("GD-73", 1) / 2, 40, "GD-73", 1);
	const char *a = "ORIGINAL V1.06";
	gfx_small((128 - gfx_small_width(a)) / 2, 48, a);
	const char *v = "N8-OPTIK " OPTIK_VERSION;
	gfx_small((128 - gfx_small_width(v)) / 2, 54, v);
}

void optik_compose(const uint8_t stock[8][132]) {
	if (optik.logo) {
		boot_logo();
		return;
	}
	for (int p = 0; p < 8; p++)
		for (int x = 0; x < GFX_W; x++) gfx_fb[p][x] = stock[p][x];
}
