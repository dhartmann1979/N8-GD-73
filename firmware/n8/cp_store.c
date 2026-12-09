// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Codeplug im Datenflash ablegen und per USB mit dem CPS austauschen (docs/spec/codeplug.md).
//
// Ablage: die obersten 64 KB des Datenflash (bei 2 MB ab 0x1F0000). Das Abbild steht am Anfang dieses Bereichs, im
// letzten 4-KB-Sektor steht unsere Besitzmarke. Bevor zum ersten Mal etwas gelöscht wird, muss der ganze Bereich leer
// (0xFF) sein; liegen dort fremde Daten, verweigert die Firmware das Schreiben (CP_E_FOREIGN). Den Abgleich ab Adresse 0
// fasst sie nie an (cal.c verweigert Löschen/Schreiben unter DF_PROTECT).
#include "cp.h"
#include "board.h"
#include "cal.h"

#define AREA_LEN 0x10000u
#define MARK_OFF 0xF000u
static const char mark[16] = "N8-GD-73 CP-AREA";

enum { C_CP_INFO = 7, C_CP_READ = 8, C_CP_WRITE = 9, C_CP_COMMIT = 10, C_DF_READ = 11 };
enum { AREA_OURS = 0, AREA_FREE = 1, AREA_FOREIGN = 2, AREA_NONE = 3 };

static uint8_t img[CP_MAX], stage[CP_MAX], buf[256];
static uint32_t img_len, base, size, jedec;
static int source, area = -1, last_err;

static uint32_t get32(const uint8_t *p) { return (uint32_t)p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }
static void put32(uint8_t *p, uint32_t v) {
	p[0] = (uint8_t)v, p[1] = (uint8_t)(v >> 8), p[2] = (uint8_t)(v >> 16), p[3] = (uint8_t)(v >> 24);
}

static int area_state(void) {
	if (area >= 0) return area;
	jedec = df_jedec();
	size = df_size();
	if (!size || size < 2 * DF_PROTECT) return area = AREA_NONE;
	base = size - AREA_LEN;
	if (!df_read(base + MARK_OFF, buf, 16)) return area = AREA_NONE;
	int ours = 1;
	for (int i = 0; i < 16; i++)
		if (buf[i] != (uint8_t)mark[i]) ours = 0;
	if (ours) return area = AREA_OURS;
	for (uint32_t o = 0; o < AREA_LEN; o += sizeof buf) {
		if (!df_read(base + o, buf, sizeof buf)) return area = AREA_NONE;
		for (unsigned i = 0; i < sizeof buf; i++)
			if (buf[i] != 0xFF) return area = AREA_FOREIGN;
		wdt_feed();
	}
	return area = AREA_FREE;
}

int cp_source(void) { return source; }

void cp_boot(void) {
	source = 0;
	if (area_state() == AREA_OURS && df_read(base, img, CP_HDR)) {
		uint32_t n = cp_image_len(img);
		if (n && df_read(base, img, n) && cp_apply(img, n) == CP_OK) {
			img_len = n, source = 1;
			return;
		}
	}
	img_len = cp_build(img, CP_MAX);
}

static int write_flash(uint32_t len) {
	int a = area_state();
	if (a == AREA_NONE) return CP_E_FLASH;
	if (a == AREA_FOREIGN) return CP_E_FOREIGN;
	if (a == AREA_FREE) {
		if (!df_program(base + MARK_OFF, (const uint8_t *)mark, 16)) return CP_E_FLASH;
		area = AREA_OURS;
	}
	for (uint32_t o = 0; o < len; o += 0x1000u) {
		if (!df_erase4k(base + o)) return CP_E_FLASH;
		wdt_feed();
	}
	for (uint32_t o = 0; o < len; o += 256u) {
		uint32_t n = len - o < 256u ? len - o : 256u;
		if (!df_program(base + o, stage + o, n)) return CP_E_FLASH;
	}
	for (uint32_t o = 0; o < len; o += 256u) {
		uint32_t n = len - o < 256u ? len - o : 256u;
		if (!df_read(base + o, buf, n)) return CP_E_FLASH;
		for (uint32_t i = 0; i < n; i++)
			if (buf[i] != stage[o + i]) return CP_E_VERIFY;
		wdt_feed();
	}
	return CP_OK;
}

// Nur den ersten 4-KB-Sektor neu schreiben (dort liegen Kopf und Einstellungsblock)
static int write_first_sector(uint32_t len) {
	uint32_t l = len < 0x1000u ? len : 0x1000u;
	if (!df_erase4k(base)) return CP_E_FLASH;
	for (uint32_t o = 0; o < l; o += 256u) {
		uint32_t n = l - o < 256u ? l - o : 256u;
		if (!df_program(base + o, stage + o, n)) return CP_E_FLASH;
	}
	for (uint32_t o = 0; o < l; o += 256u) {
		uint32_t n = l - o < 256u ? l - o : 256u;
		if (!df_read(base + o, buf, n)) return CP_E_FLASH;
		for (uint32_t i = 0; i < n; i++)
			if (buf[i] != stage[o + i]) return CP_E_VERIFY;
	}
	return CP_OK;
}

// Menü-/Tastenänderungen speichern: alle 0,5 s den Zustand ins Abbild eintragen (auf einer Kopie); ist er anders
// als gespeichert und 5 s lang unverändert, wird geschrieben. Nur der erste Sektor, wenn das Abbild schon im Flash
// liegt, sonst das ganze Abbild (erstes Speichern).
static uint32_t save_check_at, save_changed_at;
static uint16_t save_candidate;
static int save_failed;

void cp_save_poll(uint32_t now, int busy) {
	if ((int32_t)(now - save_check_at) < 0 || !img_len || save_failed) return;
	save_check_at = now + 500;
	for (uint32_t i = 0; i < img_len; i++) stage[i] = img[i];
	if (cp_patch_settings(stage, img_len) != 1) {
		save_candidate = 0;
		return;
	}
	uint16_t c = (uint16_t)(stage[28] | stage[29] << 8);
	if (c != save_candidate) {
		save_candidate = c;
		save_changed_at = now;
		return;
	}
	if (busy || now - save_changed_at < 5000u) return;
	int e = source == 1 && area_state() == AREA_OURS ? write_first_sector(img_len) : write_flash(img_len);
	if (e) {
		last_err = e;
		save_failed = e == CP_E_FOREIGN || e == CP_E_FLASH; // nicht dauernd neu versuchen
		return;
	}
	for (uint32_t i = 0; i < img_len; i++) img[i] = stage[i];
	source = 1;
	save_candidate = 0;
}

// Vor dem Ausschalten: sofort speichern, was sich geändert hat
void cp_save_flush(uint32_t now) {
	save_check_at = now;
	save_candidate = 0;
	cp_save_poll(now, 0); // trägt den Kandidaten ein
	save_check_at = now, save_changed_at = now - 5000u;
	cp_save_poll(now, 0);
}

int cp_usb(const uint8_t *in, uint32_t len, uint8_t *out, uint32_t *n) {
	switch (in[0]) {
	case C_CP_INFO:
		area_state();
		put32(out + 4, jedec);
		put32(out + 8, size);
		put32(out + 12, base);
		put32(out + 16, img_len);
		out[20] = (uint8_t)source, out[21] = (uint8_t)area;
		out[22] = (uint8_t)CP_MAX, out[23] = (uint8_t)(CP_MAX >> 8);
		out[24] = (uint8_t)last_err, out[25] = out[26] = out[27] = 0;
		*n = 28;
		return 0;
	case C_CP_READ: {
		uint32_t a = get32(in + 4), c = in[8];
		if (len < 9 || c == 0 || c > 56 || a > img_len || c > img_len - a) return 2;
		for (uint32_t i = 0; i < c; i++) out[4 + i] = img[a + i];
		*n = 4 + c;
		return 0;
	}
	case C_CP_WRITE: {
		uint32_t a = get32(in + 4), c = in[8];
		if (c == 0 || c > 48 || len < 12 + c || a > CP_MAX || c > CP_MAX - a) return 2;
		for (uint32_t i = 0; i < c; i++) stage[a + i] = in[12 + i];
		*n = 4;
		return 0;
	}
	case C_CP_COMMIT: {
		uint32_t l = get32(in + 4);
		int e = len < 8 || l > CP_MAX ? CP_E_LEN : cp_check(stage, l);
		if (!e) e = write_flash(l);
		if (!e) {
			for (uint32_t i = 0; i < l; i++) img[i] = stage[i];
			img_len = l, source = 1;
			e = cp_apply(img, l);
		}
		last_err = e;
		out[4] = (uint8_t)e, out[5] = out[6] = out[7] = 0;
		*n = 8;
		return 0;
	}
	case C_DF_READ: {
		uint32_t a = get32(in + 4), c = in[8];
		if (len < 9 || c == 0 || c > 56) return 2;
		if (!df_read(a, out + 4, c)) return 3;
		*n = 4 + c;
		return 0;
	}
	}
	return 1;
}
