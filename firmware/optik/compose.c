// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Bildaufbau der N8-Optik (docs/optik.md). Bekommt das Bild, das die Originalfirmware gezeichnet hätte, und setzt
// daraus das N8-Bild in gfx_fb zusammen. Läuft im N8-Task auf dem Gerät und im Simulator (sim/).
#include "optik.h"
#include "../n8/gfx.h"
#include "stock.h"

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

static int stock_px(const uint8_t stock[8][132], int x, int y) { return (stock[y >> 3][x] >> (y & 7)) & 1; }

// Text in der N8-Schrift 8×16 (dieselbe Tabelle, die der Patch der Originalfirmware gibt), abgeschnitten bei x_end
static int big_text(int x, int y, const char *s, int x_end) {
	for (; *s && x + 8 <= x_end; s++, x += 8) {
		uint8_t c = (uint8_t)*s;
		if (c < 32 || c > 126) continue;
		const uint8_t *g = (const uint8_t *)(V106_FONT16 + 16u * (c - 32u));
		for (int cx = 0; cx < 8; cx++)
			for (int cy = 0; cy < 16; cy++)
				if ((g[cx + (cy >> 3) * 8] >> (cy & 7)) & 1) gfx_pixel(x + cx, y + cy, 1);
	}
	return x;
}

static int line_ok(const uint8_t stock[8][132], const struct optik_scene *sc, int page);

static void round_box(int x, int y, int w, int h) { // invertiert, Ecken abgerundet
	gfx_invert(x, y, w, h);
	gfx_pixel(x, y, 0), gfx_pixel(x + w - 1, y, 0), gfx_pixel(x, y + h - 1, 0), gfx_pixel(x + w - 1, y + h - 1, 0);
}

static void fmt_pos(char *b, unsigned pos, unsigned total) {
	char n[6];
	gfx_fmt_uint(b, pos);
	int i = 0;
	while (b[i]) i++;
	b[i++] = '/';
	gfx_fmt_uint(n, total);
	for (int j = 0; n[j]; j++) b[i++] = n[j];
	b[i] = 0;
}

// Kopfleiste wie in der N8-Firmware: Titel links, Position rechts, invertiert, 9 Punkte hoch
static void menu_bar(const struct optik_scene *sc) {
	char t[SCENE_TEXT];
	for (int i = 0; i < SCENE_TEXT; i++) t[i] = sc->title[i] >= 'a' && sc->title[i] <= 'z' ? sc->title[i] - 32 : sc->title[i];
	gfx_text(3, 1, t, 1);
	if (sc->scroll_seen && sc->total && sc->total < 255) {
		char b[14];
		fmt_pos(b, sc->pos + 1u, sc->total);
		gfx_small(125 - gfx_small_width(b), 2, b);
	}
	gfx_invert(0, 0, 128, 9);
}

// Liste: zwei Zeilen zu 26 Punkten, Symbol der Originalfirmware links, Text in der N8-Schrift, gewählte Zeile
// invertiert mit runden Ecken, schmale Bildlaufleiste rechts (immer 1 Punkt Luft zwischen den Teilen)
#define ROW_Y0 10
#define ROW_H 26
#define ROW_W 124
static void menu_list(const uint8_t stock[8][132], const struct optik_scene *sc_in) {
	// Listen, deren Zeilen die Originalfirmware mit der Namensroutine schreibt (Zonen, Kanäle, Kontakte …):
	// die Zeilen auf Seite 3 und 6 wie Menüzeilen behandeln
	static struct optik_scene tmp; // nicht auf den kleinen Stapel des N8-Tasks
	const struct optik_scene *sc = sc_in;
	if (!sc->n_items) {
		tmp = *sc_in;
		for (int p = 3; p <= 6; p += 3)
			if (line_ok(stock, sc_in, p) && tmp.n_items < SCENE_ITEMS) {
				tmp.item[tmp.n_items].page = (uint8_t)(0xB0 | p);
				tmp.item[tmp.n_items].inv = sc_in->line[p].inv;
				for (int i = 0; i < SCENE_TEXT; i++) tmp.item[tmp.n_items].s[i] = sc_in->line[p].s[i];
				tmp.n_items++;
			}
		sc = &tmp;
	}
	gfx_clear();
	menu_bar(sc);
	for (int i = 0; i < sc->n_items; i++) {
		int page = sc->item[i].page & 7, row = page >= 6;
		int y = ROW_Y0 + row * (ROW_H + 1);
		for (int dy = 0; dy < 16; dy++) // Symbol (Werkzeug, Nummernkasten …) aus dem Originalbild
			for (int x = 1; x < 20; x++)
				if (page * 8 + dy < 63 && stock_px(stock, x, page * 8 + dy)) gfx_pixel(x + 1, y + 5 + dy, 1);
		big_text(24, y + 5, sc->item[i].s, ROW_W - 2);
		if (sc->item[i].inv) round_box(0, y, ROW_W, ROW_H);
	}
	if (sc->total > 2 && sc->total < 255) { // Bildlaufleiste: gepunktete Spur, Schieber 2 Punkte breit
		const int top = ROW_Y0, len = 64 - ROW_Y0;
		for (int y = top; y < 64; y += 2) gfx_pixel(126, y, 1);
		int h = len * 2 / sc->total;
		if (h < 6) h = 6;
		int pos = sc->pos < sc->total ? sc->pos : sc->total - 1;
		gfx_fill(125, top + (len - h) * pos / (sc->total - 1), 3, h, 1);
	}
}

// Bild mit Titel, aber ohne Liste (z. B. Eingaben): Kopfleiste im N8-Stil, darunter der Inhalt der Originalfirmware
// ohne Rahmen und gestrichelte Linie
static void menu_plain(const uint8_t stock[8][132], const struct optik_scene *sc) {
	gfx_clear();
	menu_bar(sc);
	for (int y = 18; y < 63; y++)
		for (int x = 1; x < 127; x++)
			if (stock_px(stock, x, y)) gfx_pixel(x, y - 6, 1);
}

// Bereich aus dem Originalbild übernehmen (Rahmen links/rechts weg)
static void stock_box(const uint8_t stock[8][132], int x0, int x1, int y0, int y1) {
	for (int y = y0; y < y1; y++)
		for (int x = x0; x < x1; x++)
			if (stock_px(stock, x, y)) gfx_pixel(x, y, 1);
}
static void stock_rows(const uint8_t stock[8][132], int y0, int y1, int dy) {
	for (int y = y0; y < y1; y++)
		for (int x = 1; x < 127; x++)
			if (stock_px(stock, x, y)) gfx_pixel(x, y + dy, 1);
}

static int line_ok(const uint8_t stock[8][132], const struct optik_scene *sc, int page) {
	return sc->line[page].valid && !sc->line[page].foreign && sc->line[page].s[0] &&
	       optik_line_sum(stock, page) == sc->line[page].sum;
}

// Text groß und geglättet wie in der N8-Hauptanzeige, mittig; zu breit → N8-Schrift 8×16
static void big_center(int y, const char *s) {
	int w = gfx_text_width(s, 2);
	if (w <= 124) {
		gfx_text((128 - w) / 2, y, s, 2);
		return;
	}
	int n = 0;
	while (s[n]) n++;
	int x = (128 - n * 8) / 2;
	big_text(x < 0 ? 0 : x, y - 1, s, 128);
}

// Hauptanzeige: Statussymbole der Originalfirmware oben, darunter eine durchgehende Linie statt der gestrichelten,
// Kanalname und Frequenz groß und geglättet in der N8-Schrift. Unbekanntes bleibt wie im Original.
static int main_screen(const uint8_t stock[8][132], const struct optik_scene *sc) {
	int name = line_ok(stock, sc, 3), freq = line_ok(stock, sc, 6);
	if (!name && !freq) return 0;
	gfx_clear();
	stock_rows(stock, 1, 16, 0);  // Symbole (Feldstärke, Leistung, Betriebsart, Akku …)
	gfx_hline(0, 17, 128);
	// Name auf Seite 3 (mit Rand: Zeilen 18-39), Frequenz auf Seite 6 (Zeilen 40-62); was die Originalfirmware links
	// und rechts daneben zeichnet (Spalten 1-19 und 119-126), bleibt
	if (name) {
		big_center(22, sc->line[3].s);
		stock_box(stock, 1, 20, 18, 40), stock_box(stock, 119, 127, 18, 40);
	} else
		stock_rows(stock, 18, 40, 0);
	if (freq) {
		big_center(46, sc->line[6].s);
		stock_box(stock, 1, 20, 40, 63), stock_box(stock, 119, 127, 40, 63);
	} else
		stock_rows(stock, 40, 63, 0);
	return 1;
}

void optik_compose(const uint8_t stock[8][132], const struct optik_scene *sc, uint32_t seq) {
	if (optik.logo) {
		boot_logo();
		return;
	}
	// Menü im N8-Stil nur, wenn nach dem letzten bekannten Menüteil nichts mehr gezeichnet wurde und der Text
	// darstellbar ist; sonst unverändert das Bild der Originalfirmware
	if (sc->title_seen && !sc->foreign && sc->seq_end == seq) {
		if (sc->scroll_seen && (sc->n_items || line_ok(stock, sc, 3) || line_ok(stock, sc, 6)))
			menu_list(stock, sc);
		else
			menu_plain(stock, sc);
		return;
	}
	if (!sc->title_seen && main_screen(stock, sc)) return;
	for (int p = 0; p < 8; p++)
		for (int x = 0; x < GFX_W; x++) gfx_fb[p][x] = stock[p][x];
}
