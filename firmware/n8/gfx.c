// SPDX-License-Identifier: GPL-3.0-or-later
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

static int glyph_px(const uint8_t *g, int cx, int cy) {
	return cx >= 0 && cx < 5 && cy >= 0 && cy < 7 && (g[cx] >> cy & 1);
}

// Doppelte Größe weich (Daniel, 08.12.): Kantenglättung nach EPX/Scale2x. Jeder Punkt wird zu 2 x 2; an
// Treppenstufen übernimmt ein Viertel die Farbe der beiden Nachbarn, so werden Schrägen und Rundungen glatter.
static void glyph_smooth2(int x, int y, const uint8_t *g) {
	for (int cx = 0; cx < 5; cx++)
		for (int cy = 0; cy < 7; cy++) {
			int p = glyph_px(g, cx, cy), a = glyph_px(g, cx, cy - 1), b = glyph_px(g, cx + 1, cy);
			int c = glyph_px(g, cx - 1, cy), d = glyph_px(g, cx, cy + 1);
			int e0 = p, e1 = p, e2 = p, e3 = p;
			if (c == a && c != d && a != b) e0 = a;
			if (a == b && a != c && b != d) e1 = b;
			if (d == c && d != b && c != a) e2 = c;
			if (b == d && b != a && d != c) e3 = d;
			int px = x + 2 * cx, py = y + 2 * cy;
			if (e0) gfx_pixel(px, py, 1);
			if (e1) gfx_pixel(px + 1, py, 1);
			if (e2) gfx_pixel(px, py + 1, 1);
			if (e3) gfx_pixel(px + 1, py + 1, 1);
		}
}

// Vierfache Größe weich: zweimal EPX hintereinander (Scale4x), für das Startlogo
static void glyph_smooth4(int x, int y, const uint8_t *g) {
	uint8_t m[14][10]; // erst doppelt (EPX) in ein Zwischenbild ...
	for (int cy = 0; cy < 7; cy++)
		for (int cx = 0; cx < 5; cx++) {
			int p = glyph_px(g, cx, cy), a = glyph_px(g, cx, cy - 1), b = glyph_px(g, cx + 1, cy);
			int c = glyph_px(g, cx - 1, cy), d = glyph_px(g, cx, cy + 1);
			m[2 * cy][2 * cx] = (uint8_t)(c == a && c != d && a != b ? a : p);
			m[2 * cy][2 * cx + 1] = (uint8_t)(a == b && a != c && b != d ? b : p);
			m[2 * cy + 1][2 * cx] = (uint8_t)(d == c && d != b && c != a ? c : p);
			m[2 * cy + 1][2 * cx + 1] = (uint8_t)(b == d && b != a && d != c ? d : p);
		}
	for (int cy = 0; cy < 14; cy++) // ... dann noch einmal doppelt auf den Schirm
		for (int cx = 0; cx < 10; cx++) {
			int p = m[cy][cx], a = cy ? m[cy - 1][cx] : 0, b = cx < 9 ? m[cy][cx + 1] : 0;
			int c = cx ? m[cy][cx - 1] : 0, d = cy < 13 ? m[cy + 1][cx] : 0;
			int px = x + 2 * cx, py = y + 2 * cy;
			if (c == a && c != d && a != b ? a : p) gfx_pixel(px, py, 1);
			if (a == b && a != c && b != d ? b : p) gfx_pixel(px + 1, py, 1);
			if (d == c && d != b && c != a ? c : p) gfx_pixel(px, py + 1, 1);
			if (b == d && b != a && d != c ? d : p) gfx_pixel(px + 1, py + 1, 1);
		}
}

int gfx_text(int x, int y, const char *s, int scale) {
	for (; *s; s++) {
		const uint8_t *g = font5x7[(uint8_t)*s & 0x7F];
		if (scale == 2) {
			glyph_smooth2(x, y, g);
			x += 12;
			continue;
		}
		if (scale == 4) {
			glyph_smooth4(x, y, g);
			x += 24;
			continue;
		}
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

// Kleine Ziffern 3 x 5 für Skalen (eigene Zeichnung): 0-9, '+', '-'. Je Zeichen 3 Spalten, Bit 0 oben.
static const uint8_t tiny[12][3] = {
	{0x1F, 0x11, 0x1F}, {0x12, 0x1F, 0x10}, {0x1D, 0x15, 0x17}, {0x15, 0x15, 0x1F}, {0x07, 0x04, 0x1F},
	{0x17, 0x15, 0x1D}, {0x1F, 0x15, 0x1D}, {0x01, 0x01, 0x1F}, {0x1F, 0x15, 0x1F}, {0x17, 0x15, 0x1F},
	{0x04, 0x0E, 0x04}, {0x04, 0x04, 0x04},
};

int gfx_tiny(int x, int y, const char *s) {
	for (; *s; s++) {
		int i = *s == '+' ? 10 : *s == '-' ? 11 : (*s >= '0' && *s <= '9') ? *s - '0' : -1;
		if (i >= 0)
			for (int cx = 0; cx < 3; cx++)
				for (int cy = 0; cy < 5; cy++)
					if (tiny[i][cx] & (1u << cy)) gfx_pixel(x + cx, y + cy, 1);
		x += 4;
	}
	return x;
}

// Kleine Großbuchstaben 3 x 5 (M, N, W breiter) für Kopfzeile und Rahmen (eigene Zeichnung). Bit 0 oben.
static const struct {
	char c;
	uint8_t w, col[5];
} small[] = {
	{'J', 3, {0x08, 0x10, 0x0F, 0x00, 0x00}},
	{'Q', 3, {0x0E, 0x19, 0x16, 0x00, 0x00}},
	{'X', 3, {0x1B, 0x04, 0x1B, 0x00, 0x00}},
	{'\x01', 3, {0x1D, 0x0A, 0x1D, 0x00, 0x00}},
	{'\x02', 3, {0x0D, 0x12, 0x0D, 0x00, 0x00}},
	{'\x03', 3, {0x1D, 0x10, 0x1D, 0x00, 0x00}},
	{'\x13', 4, {0x04, 0x04, 0x15, 0x0E, 0x00}},
	{':', 1, {0x0A, 0x00, 0x00, 0x00, 0x00}},
	{'+', 3, {0x04, 0x0E, 0x04, 0x00, 0x00}},
	{'%', 3, {0x19, 0x04, 0x13, 0x00, 0x00}},
	{'(', 2, {0x0E, 0x11, 0x00, 0x00, 0x00}},
	{')', 2, {0x11, 0x0E, 0x00, 0x00, 0x00}},
	{'-', 3, {0x04, 0x04, 0x04, 0x00, 0x00}},
	{'.', 1, {0x10, 0x00, 0x00, 0x00, 0x00}},
	{'/', 3, {0x18, 0x04, 0x03, 0x00, 0x00}},
	{'0', 3, {0x1F, 0x11, 0x1F, 0x00, 0x00}},
	{'1', 3, {0x12, 0x1F, 0x10, 0x00, 0x00}},
	{'2', 3, {0x19, 0x15, 0x12, 0x00, 0x00}},
	{'3', 3, {0x11, 0x15, 0x0A, 0x00, 0x00}},
	{'4', 3, {0x07, 0x04, 0x1F, 0x00, 0x00}},
	{'5', 3, {0x17, 0x15, 0x09, 0x00, 0x00}},
	{'6', 3, {0x1E, 0x15, 0x1D, 0x00, 0x00}},
	{'7', 3, {0x01, 0x1D, 0x03, 0x00, 0x00}},
	{'8', 3, {0x1F, 0x15, 0x1F, 0x00, 0x00}},
	{'9', 3, {0x17, 0x15, 0x0F, 0x00, 0x00}},
	{'A', 3, {0x1E, 0x05, 0x1E, 0x00, 0x00}},
	{'B', 3, {0x1F, 0x15, 0x0A, 0x00, 0x00}},
	{'C', 3, {0x0E, 0x11, 0x11, 0x00, 0x00}},
	{'D', 3, {0x1F, 0x11, 0x0E, 0x00, 0x00}},
	{'E', 3, {0x1F, 0x15, 0x11, 0x00, 0x00}},
	{'F', 3, {0x1F, 0x05, 0x01, 0x00, 0x00}},
	{'G', 3, {0x0E, 0x11, 0x1D, 0x00, 0x00}},
	{'H', 3, {0x1F, 0x04, 0x1F, 0x00, 0x00}},
	{'I', 3, {0x11, 0x1F, 0x11, 0x00, 0x00}},
	{'K', 3, {0x1F, 0x04, 0x1B, 0x00, 0x00}},
	{'L', 3, {0x1F, 0x10, 0x10, 0x00, 0x00}},
	{'M', 5, {0x1F, 0x02, 0x04, 0x02, 0x1F}},
	{'N', 4, {0x1F, 0x02, 0x04, 0x1F, 0x00}},
	{'O', 3, {0x0E, 0x11, 0x0E, 0x00, 0x00}},
	{'P', 3, {0x1F, 0x05, 0x02, 0x00, 0x00}},
	{'R', 3, {0x1F, 0x05, 0x1A, 0x00, 0x00}},
	{'S', 3, {0x12, 0x15, 0x09, 0x00, 0x00}},
	{'T', 3, {0x01, 0x1F, 0x01, 0x00, 0x00}},
	{'U', 3, {0x1F, 0x10, 0x1F, 0x00, 0x00}},
	{'V', 3, {0x0F, 0x10, 0x0F, 0x00, 0x00}},
	{'W', 5, {0x1F, 0x08, 0x04, 0x08, 0x1F}},
	{'Y', 3, {0x03, 0x1C, 0x03, 0x00, 0x00}},
	{'Z', 3, {0x19, 0x15, 0x13, 0x00, 0x00}},
};

static int small_glyph(char c) {
	if (c >= 'a' && c <= 'z') c = (char)(c - 32); // nur Großbuchstaben: klein wird groß
	if (c >= '\x10' && c <= '\x12') c = (char)(c - 0x0F); // ä ö ü -> Ä Ö Ü
	for (int i = 0; i < (int)(sizeof small / sizeof small[0]); i++)
		if (small[i].c == c) return i;
	return -1;
}

int gfx_small(int x, int y, const char *s) {
	for (; *s; s++) {
		int i = small_glyph(*s);
		if (i < 0) { // Leerzeichen und Unbekanntes
			x += 2;
			continue;
		}
		for (int cx = 0; cx < small[i].w; cx++)
			for (int cy = 0; cy < 5; cy++)
				if (small[i].col[cx] & (1u << cy)) gfx_pixel(x + cx, y + cy, 1);
		x += small[i].w + 1;
	}
	return x;
}

int gfx_small_width(const char *s) { return gfx_small(-1000, -1000, s) + 1000 - 1; }
