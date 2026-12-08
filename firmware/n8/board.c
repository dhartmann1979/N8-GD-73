// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Grundfunktionen: Watchdog, Warten, Pins, Takt, Zeit, Ausschalten.
#include "board.h"
#include "hw.h"

void wdt_feed(void) {
	REG(WDT_BASE + 0x00) = WDT_KEY;
	REG(WDT_BASE + 0x14) = WDT_FEED;
	REG(WDT_BASE + 0x00) = 0;
}

void delay(volatile uint32_t n) {
	while (n--) {
		if ((n & 0xFFFFu) == 0) wdt_feed();
	}
}

void pin_out(uint32_t bank, uint32_t bit, int level) {
	if (level)
		GPIO_DR(bank) |= 1u << bit;
	else
		GPIO_DR(bank) &= ~(1u << bit);
	GPIO_DDR(bank) |= 1u << bit;
}

// ───────────── Takt (Ablauf wie Sonde 0.13, docs/originalfirmware-analyse.md Schritt 4) ─────────────

#define PLL_168 ((1u << 18) | (28u << 6) | (2u << 3) | 2u) // 0x040712: VCO 672 MHz, CPU 168 MHz
#define USB_48 ((3u << 16) | 6u)			   // 0x030006

static int clk_wait(uint32_t bit) {
	for (uint32_t i = 0; i < 2000000; i++) {
		if (CLK_CTRL & bit) return 1;
		if ((i & 0xFFFF) == 0) wdt_feed();
	}
	return 0;
}

uint32_t clock_setup(void) {
	uint32_t ctrl = CLK_CTRL, action = 0x100;
	int on_pll = (ctrl & 0x0Cu) == 0 && (ctrl & (1u << 31));
	if (!(on_pll && (CLK_PLL & 0xFFFFFFu) == PLL_168 && (CLK_USB & 0x3001Fu) == USB_48 && (CLK_DIV & 0xFu) == 4u)) {
		if (on_pll) {
			CLK_CTRL |= 1u << 3;
			delay(2000);
			CLK_CTRL |= 1u << 2;
			delay(2000);
		}
		CLK_030 = 4u;
		CLK_PLL = (CLK_PLL & 0xFF000000u) | PLL_168;
		CLK_USB = USB_48;
		CLK_DIV = (CLK_DIV & ~0xFu) | 4u;
		CLK_CTRL |= 3u;
		action |= 1;
		if (!clk_wait(1u << 31)) {
			action |= 0x80;
		} else {
			CLK_CTRL &= ~(1u << 2);
			delay(2000);
			CLK_CTRL &= ~(1u << 3);
			if (!clk_wait(1u << 30)) action |= 0x40;
		}
	}
	CLK_GATES = 0xFFFFFFFFu;
	return action;
}

// ───────────── Zeit ─────────────
//
// Zeitbasis (nachgesehen 08.12.2026 in der Originalfirmware, docs/originalfirmware-analyse.md "Zeitgeber"): Das
// Original nimmt für den Systemtakt seines Betriebssystems Zeitgeber 1 des HR_C7000 (DesignWare-APB-Timer bei
// 0x14000000, zählt mit dem APB-Takt abwärts). Bis Firmware 1.0.1 versuchten wir den CK803-Kerntimer (CORET); der
// zählt im HR_C7000 nicht, deshalb lief die Zeit nur geschätzt (Vocoder-Test "6 ms"). Jetzt: Zeitgeber 1 frei
// laufend, ohne Interrupt. Reihenfolge der Versuche: APB-Zeitgeber, CORET, Schleifen zählen.

#define APB_HZ 42000000u // 168 MHz / 4 (CLK_DIV = 4 aus clock_setup)
#define CPU_HZ 168000000u
#define POLLS_PER_MS 40u // Schätzung für den Ersatzweg

static int source; // 0 = geschätzt, 1 = CORET, 2 = APB-Zeitgeber 1
static uint32_t last_val, acc, ms, polls, ticks_per_ms;

static int apb_timer_runs(void) {
	TIMER1_CTRL = 0;		// aus
	TIMER1_LOAD = 0xFFFFFFFFu;	// volle 32 Bit
	TIMER1_CTRL = (1u << 2) | 1u;	// an, frei laufend, Interrupt gesperrt
	uint32_t a = TIMER1_VAL;
	delay(1000);
	uint32_t b = TIMER1_VAL;
	return a != b;
}

void time_init(void) {
	if (apb_timer_runs()) {
		source = 2;
		ticks_per_ms = APB_HZ / 1000u;
		last_val = TIMER1_VAL;
		return;
	}
	TIMER1_CTRL = 0;
	CORET_LOAD = 0x00FFFFFFu;
	CORET_VAL = 0;
	CORET_CTRL = 5u; // an, CPU-Takt, ohne Interrupt
	uint32_t a = CORET_VAL;
	delay(1000);
	uint32_t b = CORET_VAL;
	if ((a != b) && (CORET_CTRL & 1u)) {
		source = 1;
		ticks_per_ms = CPU_HZ / 1000u;
		last_val = CORET_VAL;
	}
}

void time_poll(void) {
	if (source == 2) {
		uint32_t v = TIMER1_VAL;
		acc += last_val - v; // zählt abwärts, 32 Bit
		last_val = v;
	} else if (source == 1) {
		uint32_t v = CORET_VAL;
		acc += (last_val - v) & 0x00FFFFFFu;
		last_val = v;
	} else {
		if (++polls >= POLLS_PER_MS) polls = 0, ms++;
		return;
	}
	if (acc >= ticks_per_ms) {
		uint32_t n = acc / ticks_per_ms;
		ms += n;
		acc -= n * ticks_per_ms;
	}
}

uint32_t millis(void) { return ms; }
int time_from_timer(void) { return source; }

// Selbsthaltung lösen: B20 auf 0 (entry.S hat es beim Start auf 1 gelegt). Hängt USB am Gerät, kann es trotzdem
// an bleiben, dann zeigt die Oberfläche einen Hinweis.
void power_off(void) { GPIO_DR(GPIO_B) &= ~(1u << POWER_HOLD); }

// Der Compiler darf Strukturen mit memset/memcpy füllen; ohne C-Bibliothek liefern wir beide selbst.
#include <stddef.h>
void *memset(void *d, int c, size_t n) {
	unsigned char *p = d;
	while (n--) *p++ = (unsigned char)c;
	return d;
}
void *memcpy(void *d, const void *s, size_t n) {
	unsigned char *p = d;
	const unsigned char *q = s;
	while (n--) *p++ = *q++;
	return d;
}
void *memmove(void *d, const void *s, size_t n) {
	unsigned char *p = d;
	const unsigned char *q = s;
	if (p < q)
		while (n--) *p++ = *q++;
	else
		while (n--) p[n] = q[n];
	return d;
}
int strcmp(const char *a, const char *b) {
	while (*a && *a == *b) a++, b++;
	return (unsigned char)*a - (unsigned char)*b;
}
