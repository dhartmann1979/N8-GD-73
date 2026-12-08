// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
#include "gfx.h"
#include "font.h"

uint8_t gfx_fb[GFX_H / 8][GFX_W];

void gfx_clear(void) {
	for (int p = 0; p < GFX_H / 8; p++)
		for (int x = 0; x < GFX_W; x++) gfx_fb[p][x] = 0;
}

void gfx_pixel(int x, int y, int on) {
	if (x < 0 || y < 0 || x >= GFX_W || y >= GFX_H) return;
	uint8_t m = (uint8_t)(1u << (y & 7));
	if (on)
		gfx_fb[y >> 3][x] |= m;
	else
		gfx_fb[y >> 3][x] &= (uint8_t)~m;
}

void gfx_fill(int x, int y, int w, int h, int on) {
	for (int j = y; j < y + h; j++)
		for (int i = x; i < x + w; i++) gfx_pixel(i, j, on);
}

void gfx_hline(int x, int y, int w) { gfx_fill(x, y, w, 1, 1); }

void gfx_rect(int x, int y, int w, int h) {
	gfx_fill(x, y, w, 1, 1);
	gfx_fill(x, y + h - 1, w, 1, 1);
	gfx_fill(x, y, 1, h, 1);
	gfx_fill(x + w - 1, y, 1, h, 1);
}

void gfx_invert(int x, int y, int w, int h) {
	for (int j = y; j < y + h; j++)
		for (int i = x; i < x + w; i++) {
			if (i < 0 || j < 0 || i >= GFX_W || j >= GFX_H) continue;
			gfx_fb[j >> 3][i] ^= (uint8_t)(1u << (j & 7));
		}
}

int gfx_text(int x, int y, const char *s, int scale) {
	for (; *s; s++) {
		const uint8_t *g = font5x7[(uint8_t)*s & 0x7F];
		for (int cx = 0; cx < 5; cx++)
			for (int cy = 0; cy < 7; cy++)
				if (g[cx] & (1u << cy)) gfx_fill(x + cx * scale, y + cy * scale, scale, scale, 1);
		x += 6 * scale;
	}
	return x;
}

int gfx_text_width(const char *s, int scale) {
	int n = 0;
	while (s[n]) n++;
	return n ? n * 6 * scale - scale : 0;
}

void gfx_text_center(int y, const char *s, int scale) { gfx_text((GFX_W - gfx_text_width(s, scale)) / 2, y, s, scale); }

void gfx_fmt_uint(char *buf, uint32_t v) {
	char t[11];
	int n = 0;
	do t[n++] = (char)('0' + v % 10), v /= 10;
	while (v);
	while (n) *buf++ = t[--n];
	*buf = 0;
}

void gfx_fmt_fixed(char *buf, uint32_t v, int decimals) {
	char t[12];
	int n = 0;
	do t[n++] = (char)('0' + v % 10), v /= 10;
	while (v || n <= decimals);
	while (n) {
		*buf++ = t[--n];
		if (n == decimals && decimals) *buf++ = '.';
	}
	*buf = 0;
}

void gfx_fmt_hex(char *buf, uint32_t v, int digits) {
	for (int i = digits - 1; i >= 0; i--) *buf++ = "0123456789ABCDEF"[(v >> (4 * i)) & 0xF];
	*buf = 0;
}
