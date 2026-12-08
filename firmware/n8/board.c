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
// Der CK803 hat einen Kerntimer (CORET, 24 Bit, zählt mit dem CPU-Takt abwärts). Ob er im HR_C7000 eingebaut ist,
// wissen wir noch nicht (die Originalfirmware nutzt ihn nicht). time_init prüft, ob er zählt. Wenn nicht, zählt
// time_poll Schleifendurchläufe und schätzt daraus die Zeit (für Entprellen und "lang drücken" reicht das).

#define CPU_HZ 168000000u
#define TICKS_PER_MS (CPU_HZ / 1000u)
#define POLLS_PER_MS 40u // Schätzung für den Ersatzweg

static int use_timer;
static uint32_t last_val, acc, ms, polls;

void time_init(void) {
	CORET_LOAD = 0x00FFFFFFu;
	CORET_VAL = 0;
	CORET_CTRL = 5u; // an, CPU-Takt, ohne Interrupt
	uint32_t a = CORET_VAL;
	delay(1000);
	uint32_t b = CORET_VAL;
	use_timer = (a != b) && (CORET_CTRL & 1u);
	last_val = CORET_VAL;
}

void time_poll(void) {
	if (use_timer) {
		uint32_t v = CORET_VAL;
		acc += (last_val - v) & 0x00FFFFFFu;
		last_val = v;
		while (acc >= TICKS_PER_MS) acc -= TICKS_PER_MS, ms++;
	} else if (++polls >= POLLS_PER_MS) {
		polls = 0;
		ms++;
	}
}

uint32_t millis(void) { return ms; }
int time_from_timer(void) { return use_timer; }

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
