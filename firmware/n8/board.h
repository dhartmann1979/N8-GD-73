// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
#pragma once
#include <stdint.h>

void wdt_feed(void);
void delay(volatile uint32_t n);
void pin_out(uint32_t bank, uint32_t bit, int level);

// Takt wie die Originalfirmware: 24-MHz-Quarz, CPU 168 MHz, Peripherie 42 MHz, USB 48 MHz, alle Freigaben an.
// Liefert, was getan wurde (Bit 8 = Sollzustand, Bit 0 = umgestellt, Bit 7 = nicht eingerastet).
uint32_t clock_setup(void);

// Millisekunden seit dem Start. Aus dem Kerntimer, falls vorhanden, sonst geschätzt aus Schleifendurchläufen.
void time_init(void);
void time_poll(void);
uint32_t millis(void);
int time_from_timer(void);

// Vermutete Selbsthaltung (B20) lösen: Gerät aus, falls B20 wirklich die Versorgung hält.
void power_off(void);
