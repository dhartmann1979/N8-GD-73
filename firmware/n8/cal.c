// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Datenflash lesen (SPI-Controller 0, Chip-Select A18) und Sendeleistung aus den Abgleichdaten. Ablauf in eigenen
// Worten in docs/originalfirmware-analyse.md, Abschnitt "Senden".
#include "cal.h"
#include "board.h"
#include "hw.h"

#define S(o) REG(SSI0 + (o))

static uint8_t raw[CAL_LEN];
static int ok, stuck;

// Ein Byte senden und das gleichzeitig empfangene zurückgeben. Hängt der Controller (z. B. falsche Pin-Funktion),
// merkt sich stuck das, und alle weiteren Übertragungen fallen sofort aus: lieber kein Abgleich als ein Hänger.
static uint8_t xfer(uint8_t b) {
	int i, j, k;
	if (stuck) return 0xFF;
	for (i = 0; i < 20000 && !(S(0x28) & 2u); i++) { // Sendepuffer nicht voll
	}
	S(0x60) = b;
	for (j = 0; j < 20000 && !(S(0x28) & 4u); j++) { // Sendepuffer leer
	}
	for (k = 0; k < 20000 && (S(0x28) & 1u); k++) { // fertig
	}
	if (i >= 20000 || j >= 20000 || k >= 20000) stuck = 1;
	return (uint8_t)S(0x60);
}

static void cs(int level) { pin_out(GPIO_A, FLASH_CS, level); }

static void spi_init(void) {
	PINMUX_038 &= ~0x1F8u; // wie beim Display: gemeinsame Pin-Funktionen der SPI-Controller
	PINMUX_03C = (PINMUX_03C & ~((3u << 3) | (3u << 5) | (3u << 11))) | (1u << 3) | (1u << 5) | (1u << 11);
	cs(1);
	S(0x08) = 0; // aus
	S(0x00) = 7; // 8 Bit, Modus 0
	S(0x14) = 4; // Teiler
	S(0x18) = 7;
	S(0x1C) = 7;
	S(0x2C) = 0;
	S(0x10) = 0;
	S(0x08) = 1;
	S(0x10) = 1;
}

static int read(uint32_t addr, uint8_t *dst, unsigned n) {
	int tries;
	for (tries = 0; tries < 1000; tries++) { // warten, bis der Flash nicht mehr beschäftigt ist
		cs(0);
		xfer(0x05);
		uint8_t sr = xfer(0xFF);
		cs(1);
		if (stuck) return 0;
		if (!(sr & 1u)) break;
		delay(4000);
		wdt_feed();
	}
	if (tries >= 1000) return 0;
	cs(0);
	xfer(0x03);
	xfer((uint8_t)(addr >> 16));
	xfer((uint8_t)(addr >> 8));
	xfer((uint8_t)addr);
	for (unsigned i = 0; i < n; i++) dst[i] = xfer(0xFF);
	cs(1);
	return !stuck;
}

// ───── Schreiben (nur für den Codeplug-Bereich, cp.c; der Abgleich ab Adresse 0 wird nie gelöscht) ─────
static int wait_ready(unsigned tries_max) {
	for (unsigned t = 0; t < tries_max; t++) {
		cs(0);
		xfer(0x05);
		uint8_t sr = xfer(0xFF);
		cs(1);
		if (stuck) return 0;
		if (!(sr & 1u)) return 1;
		delay(4000);
		wdt_feed();
	}
	return 0;
}

static int spi_ready;
static void ensure_spi(void) {
	if (!spi_ready) spi_init(), spi_ready = 1;
}

uint32_t df_jedec(void) {
	ensure_spi();
	if (!wait_ready(1000)) return 0;
	cs(0);
	xfer(0x9F);
	uint32_t v = (uint32_t)xfer(0xFF) << 16;
	v |= (uint32_t)xfer(0xFF) << 8;
	v |= xfer(0xFF);
	cs(1);
	return stuck ? 0 : v;
}

uint32_t df_size(void) {
	uint32_t id = df_jedec(), cap = id & 0xFFu;
	if (id == 0 || id == 0xFFFFFFu || cap < 0x13 || cap > 0x18) return 0; // 512 KB ... 16 MB, sonst unbekannt
	return 1u << cap;
}

int df_read(uint32_t addr, uint8_t *dst, unsigned n) {
	ensure_spi();
	return read(addr, dst, n);
}

static void wren(void) {
	cs(0);
	xfer(0x06);
	cs(1);
}

int df_erase4k(uint32_t addr) {
	if (addr < DF_PROTECT) return 0; // Abgleich und alles davor bleibt unangetastet
	ensure_spi();
	if (!wait_ready(1000)) return 0;
	wren();
	cs(0);
	xfer(0x20);
	xfer((uint8_t)(addr >> 16));
	xfer((uint8_t)(addr >> 8));
	xfer((uint8_t)addr);
	cs(1);
	return wait_ready(2000) && !stuck; // bis 8 s
}

// Höchstens bis zum Ende der 256-Byte-Seite
int df_program(uint32_t addr, const uint8_t *src, unsigned n) {
	if (addr < DF_PROTECT || n == 0 || (addr & 0xFFu) + n > 256u) return 0;
	ensure_spi();
	if (!wait_ready(1000)) return 0;
	wren();
	cs(0);
	xfer(0x02);
	xfer((uint8_t)(addr >> 16));
	xfer((uint8_t)(addr >> 8));
	xfer((uint8_t)addr);
	for (unsigned i = 0; i < n; i++) xfer(src[i]);
	cs(1);
	return wait_ready(1000) && !stuck;
}

static const uint32_t points[7] = {405025000u, 415025000u, 425025000u, 435025000u,
				   445025000u, 455025000u, 465025000u};

static uint16_t u16(const uint8_t *p) { return (uint16_t)(p[0] | p[1] << 8); }

static uint16_t interp(const uint8_t *tab, uint32_t hz) {
	unsigned i = 0;
	while (i < 7 && points[i] < hz) i++;
	if (i == 0) return u16(tab);
	if (i == 7) return u16(tab + 12); // über 465 MHz: letzte Stützstelle (das Gerät endet bei 470 MHz)
	int32_t lo = u16(tab + 2 * (i - 1)), hi = u16(tab + 2 * i);
	int32_t num = (int32_t)((hz - points[i - 1]) / 1000u) * (hi - lo); // kHz: bleibt in 32 Bit
	int32_t den = (int32_t)((points[i] - points[i - 1]) / 1000u);
	int32_t v = lo + (num >= 0 ? (num + den / 2) / den : (num - den / 2) / den);
	return v < 0 ? 0 : (uint16_t)v;
}

int cal_check(const uint8_t *r) {
	for (unsigned k = 0; k < 7; k++) {
		uint16_t a = u16(r + 0x46 + 2 * k), b = u16(r + 0x57 + 2 * k);
		if (a < 50 || a > 4000 || b < 50 || b > 4000) return 0; // leer (0xFFFF/0) oder unplausibel
	}
	return 1;
}

uint16_t cal_pa_from(const uint8_t *r, uint32_t hz) {
	if (!cal_check(r)) return 0;
	uint16_t a = interp(r + 0x46, hz), b = interp(r + 0x57, hz);
	return a < b ? a : b;
}

int cal_load(void) {
	spi_init();
	spi_ready = 1;
	ok = read(0, raw, CAL_LEN) && cal_check(raw);
	return ok;
}

int cal_ok(void) { return ok; }
const uint8_t *cal_raw(void) { return raw; }
uint16_t cal_pa_low(uint32_t hz) { return ok ? cal_pa_from(raw, hz) : 0; }

// Anteil zwischen kleiner und großer Tabelle in 1/1000: (sqrt(P) - sqrt(0,5)) / (sqrt(2) - sqrt(0,5))
static const uint16_t step_k[5] = {0, 265, 414, 732, 1000};

uint16_t cal_pa_level_from(const uint8_t *r, uint32_t hz, int step) {
	if (!cal_check(r)) return 0;
	if (step < 0) step = 0;
	if (step > 4) step = 4;
	uint32_t a = interp(r + 0x46, hz), b = interp(r + 0x57, hz);
	uint32_t lo = a < b ? a : b, hi = a < b ? b : a;
	return (uint16_t)(lo + ((hi - lo) * step_k[step] + 500u) / 1000u);
}

uint16_t cal_pa_level(uint32_t hz, int step) { return ok ? cal_pa_level_from(raw, hz, step) : 0; }

// Rauschsperre wie die Originalfirmware (nachgesehen 08.12. spät): je Frequenzbereich ein Byte ab 0x7A, zwei
// Spalten (12,5 / 25 kHz). Stützstellen 405,025 ... 475,025 MHz; genommen wird die erste Stützstelle, die nicht
// unter der Frequenz liegt (ab der achten immer die letzte). Wert = Öffnungsschwelle in -dBm.
static const uint32_t sq_points[8] = {405025000u, 415025000u, 425025000u, 435025000u,
				      445025000u, 455025000u, 465025000u, 475025000u};

int cal_sq_from(const uint8_t *r, uint32_t hz, int wide) {
	unsigned i = 0;
	while (i < 8 && sq_points[i] < hz) i++;
	if (i > 7) i = 7;
	int v = r[0x7A + 2 * i + (wide ? 1 : 0)];
	return v >= 90 && v <= 136 ? v : 0; // leer oder unplausibel: 0
}

int cal_sq(uint32_t hz, int wide) { return ok ? cal_sq_from(raw, hz, wide) : 0; }
