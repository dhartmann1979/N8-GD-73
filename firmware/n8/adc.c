// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Ablauf wie im Original nachgesehen: Pinfunktion (SYS 0x03C Bits 20/21 löschen), Wandler zurücksetzen, Status
// löschen, Grundeinstellung; zum Messen Kanalmaske setzen und starten. Die Ergebnisse stehen paarweise in 0x30..0x3C
// (Bits 9:0 und 25:16).
#include "adc.h"
#include "board.h"
#include "hw.h"

#define ADC 0x140D0000u
#define CHARGE_PIN 18u // GPIO C

static int ready(void) {
	for (int i = 0; i < 10000; i++) {
		uint32_t s = REG(ADC + 0x18);
		if (!(s & 1u) && !(s & 0x3Eu)) return 1;
		REG(ADC + 0x20) = 2u; // Status löschen
	}
	return 0;
}

void adc_init(void) {
	PINMUX_03C &= ~((1u << 20) | (1u << 21));
	REG(ADC + 0x00) = 0;
	REG(ADC + 0x00) = 8u;
	REG(ADC + 0x20) = 2u;
	ready();
	REG(ADC + 0x00) = 0;
	REG(ADC + 0x28) = 0xA20u;
	REG(ADC + 0x2C) = 0;
	REG(ADC + 0x08) = 0;
	REG(ADC + 0x24) = 0;
	PINMUX_03C |= (1u << 19) | (1u << 22);	  // wie das Original vor dem Einrichten von C15/C18
	GPIO_DDR(GPIO_C) &= ~(1u << CHARGE_PIN); // Eingang
}

int adc_read(int ch) {
	if (ch < 0 || ch > 6) return -1;
	if (!ready()) return -1;
	REG(ADC + 0x24) = 1u << ch;
	REG(ADC + 0x14) = 1u; // Wandlung starten
	for (volatile int i = 0; i < 2000; i++) { // kurz warten, damit das Ergebnis zur neuen Wandlung gehört
	}
	ready();
	uint32_t w = REG(ADC + 0x30 + (uint32_t)(ch / 2) * 4u);
	return (int)((ch & 1) ? (w >> 16) & 0x3FFu : w & 0x3FFu);
}

int charger_on(void) { return (GPIO_EXT(GPIO_C) >> CHARGE_PIN) & 1u; }
