// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Bildspeicher 128 x 64 (1 Bit je Punkt, 8 Seiten zu 128 Byte wie im Display) und Zeichnen. Ohne Hardware, läuft
// auch im Simulator auf dem PC (sim/).
#pragma once
#include <stdint.h>

#define GFX_W 128
#define GFX_H 64

extern uint8_t gfx_fb[GFX_H / 8][GFX_W];

void gfx_clear(void);
void gfx_pixel(int x, int y, int on);
void gfx_fill(int x, int y, int w, int h, int on);
void gfx_rect(int x, int y, int w, int h);
void gfx_hline(int x, int y, int w);
void gfx_invert(int x, int y, int w, int h);
// Text 5x7 (Raster 6 x 8), scale 1-4. Liefert das x hinter dem Text.
int gfx_text(int x, int y, const char *s, int scale);
int gfx_text_width(const char *s, int scale);
void gfx_text_center(int y, const char *s, int scale);
// Zahl dezimal mit festen Nachkommastellen (z. B. 433500, 3 -> "433.500")
void gfx_fmt_fixed(char *buf, uint32_t v, int decimals);
void gfx_fmt_hex(char *buf, uint32_t v, int digits);
void gfx_fmt_uint(char *buf, uint32_t v);
// Kleine Ziffern 3 x 5 (Raster 4), nur 0-9, + und -. Liefert das x dahinter.
int gfx_tiny(int x, int y, const char *s);
int gfx_small(int x, int y, const char *s); // kleine Großbuchstaben 3 x 5, gibt das Ende zurück
int gfx_small_width(const char *s);
