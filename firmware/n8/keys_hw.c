// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Tasten abfragen. Direkte Tasten: B8 (Seite), B9 (lauter), B10 (leiser), B11 (PTT), B12 (Ein/Aus), gedrückt = 0.
// Fronttasten: Matrix mit Spalten B13 und B24 und Zeilen B14 (ESC/P2), B15 (MENU/P1), B16 (auf/ab). Eine Spalte
// nach der anderen wird als Ausgang auf 0 gelegt, die andere bleibt Eingang; eine Zeile, die dann 0 liest, gehört
// zur gedrückten Taste. Danach sind beide Spalten wieder Eingänge (so wie der Bootloader sie hinterlässt).
#include "board.h"
#include "hw.h"
#include "keys.h"

#define COLS ((1u << KEY_COL0) | (1u << KEY_COL1))

void keys_hw_init(void) {
	GPIO_DR(GPIO_B) &= ~COLS;  // Ausgangswert der Spalten: 0
	GPIO_DDR(GPIO_B) &= ~COLS; // zunächst Eingänge
}

static uint32_t rows_with(uint32_t col) {
	GPIO_DDR(GPIO_B) |= 1u << col;
	for (volatile int i = 0; i < 200; i++) {
	}
	uint32_t ext = GPIO_EXT(GPIO_B);
	GPIO_DDR(GPIO_B) &= ~(1u << col);
	return ~ext >> KEY_ROW0 & 7u; // Bit 0 = B14, 1 = B15, 2 = B16; 1 = gedrückt
}

uint32_t keys_hw_scan(void) {
	uint32_t ext = GPIO_EXT(GPIO_B), k = 0;
	if (!(ext & (1u << KEY_PIN_PTT))) k |= 1u << K_PTT;
	if (!(ext & (1u << KEY_PIN_SIDE))) k |= 1u << K_SIDE;
	if (!(ext & (1u << KEY_PIN_VOLUP))) k |= 1u << K_VOLUP;
	if (!(ext & (1u << KEY_PIN_VOLDN))) k |= 1u << K_VOLDN;
	if (!(ext & (1u << KEY_PIN_POWER))) k |= 1u << K_POWER;
	uint32_t a = rows_with(KEY_COL0), b = rows_with(KEY_COL1);
	if (a & 1u) k |= 1u << K_ESC;
	if (a & 2u) k |= 1u << K_MENU;
	if (a & 4u) k |= 1u << K_UP;
	if (b & 1u) k |= 1u << K_P2;
	if (b & 2u) k |= 1u << K_P1;
	if (b & 4u) k |= 1u << K_DOWN;
	return k;
}
