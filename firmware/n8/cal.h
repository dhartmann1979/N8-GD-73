// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Abgleichdaten des Geräts aus dem Datenflash (Adresse 0, 154 Byte), wie sie die Originalfirmware beim Start liest.
// Wir brauchen daraus nur die Sendeleistung: zwei Tabellen mit je 7 Stützstellen (405,025 bis 465,025 MHz in
// 10-MHz-Schritten) für den Leistungs-DAC. Wir nehmen immer die KLEINERE der beiden Tabellen (kleine Leistung).
#pragma once
#include <stdint.h>

#define CAL_LEN 154u

int cal_load(void);		   // 1 = gelesen und plausibel
int cal_ok(void);
const uint8_t *cal_raw(void);	   // CAL_LEN Byte (für Info/USB)
uint16_t cal_pa_low(uint32_t hz);  // DAC-Wert kleine Leistung, 0 = unbekannt (dann nicht senden)
// Stufe 0..4: 0 = kleine Tabelle (0,5 W), 4 = große Tabelle (2 W), dazwischen 0,8/1/1,5 W unter der Annahme,
// dass die Ausgangsspannung linear mit dem DAC wächst (Leistung ~ Quadrat). 0 = unbekannt.
uint16_t cal_pa_level(uint32_t hz, int step);
uint16_t cal_pa_level_from(const uint8_t *raw, uint32_t hz, int step);
// Ohne Hardware testbar: Tabellen auswerten
uint16_t cal_pa_from(const uint8_t *raw, uint32_t hz);
int cal_check(const uint8_t *raw);
// Rauschsperre: Öffnungsschwelle in -dBm aus dem Abgleich (Byte 0x7A + 2 * Bereich + breit), 0 = unbekannt
int cal_sq(uint32_t hz, int wide);
int cal_sq_from(const uint8_t *raw, uint32_t hz, int wide);
