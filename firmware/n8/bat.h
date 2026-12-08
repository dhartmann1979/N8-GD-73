// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Akku: Messwert (ADC-Kanal 2, 10 Bit) in Stufen umrechnen. Schwellen wie in der Originalfirmware nachgesehen
// (docs/originalfirmware-analyse.md "Akku und Laden"), eigene Umsetzung. Ohne Hardware, läuft auch im Simulator.
#pragma once
#include <stdint.h>

#define BAT_EMPTY (-1) // Akku leer: Symbol blinkt
#define BAT_FULL_RAW 481 // beim Laden ab diesem Wert "voll"

// Stufe 0..3 (oder BAT_EMPTY) aus dem Messwert; zwischen den Bereichen bleibt die vorige Stufe (Hysterese).
int bat_level(int raw, int prev);
// Ladestand in Prozent (0 bei 354 = leer, 100 ab 481 = voll, dazwischen linear), -1 ohne Messwert
int bat_percent(int raw);
// Spannung in mV, geschätzt: voll geladen (4,2 V) entspricht etwa dem Messwert 481
uint32_t bat_mv(int raw);
