// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// RF-Teil: AT1846S an Software-I2C (SCL A7, SDA A8, Adresse 0xE2), Umschaltung Empfangs-/Sendeweg B2/B3/B4,
// Leistungs-DAC (0x140F000C). Senden nur über rf_tx_on() mit einem DAC-Wert aus den Abgleichdaten (cal.c); die
// Grenzen (Frequenz, Leistung, Zeit) prüft main.c/ui.c vorher.
#pragma once
#include <stdint.h>

int rf_init(void);			// 1 = AT1846S antwortet
uint16_t rf_id(void);			// Register 0x00 beim Start
void rf_write(uint8_t reg, uint16_t v); // einzelnes Register (z. B. Lautstärke 0x44)
void rf_rx(uint32_t hz);		// Empfang auf hz
void rf_dmr(int on);			// vor rf_rx: AT1846S für DMR (1) oder FM (0) einstellen
void rf_mute(int m);			// NF im AT1846S sperren (0x30 Bit 7)
// Original: S-Balken 1–5 ab Rohwert 21/31/45/55/64, Kanal belegt ab 45 -> oberster Balken (64) als S9 = -93 dBm
#define RF_RSSI_OFFSET 157
// Rauschsperre: Schwelle im AT1846S (Rohwert-Einheit von 0x1B, laut Datenblatt Rohwert = 137 + dBm)
void rf_sq_threshold(int open_raw);
int rf_sq_cmp(void); // Register 0x1C (Bit 0 sq_cmp laut Datenblatt), -1 ohne Chip
int rf_rssi_raw(void);			// Register 0x1B Bits 15:8, -1 ohne Chip
int rf_read(uint8_t reg);		// einzelnes Register lesen, -1 ohne Chip
int rf_rssi_reg(void);			// Register 0x1B ganz (Bits 7:0 zum Vergleich in INFO), -1 ohne Chip
int rf_mic_level_raw(void); // beim Senden: Mikrofonpegel roh (0x1A Bits 15:8), -1 ohne Chip
int rf_rssi_dbm(void);			// aus rf_rssi_raw (dBm = raw - RF_RSSI_OFFSET), -999 ohne Chip
void rf_tx_tone(uint16_t hz_x10);		// CTCSS beim nächsten Senden (0,1 Hz), 0 = keiner
void rf_mic(int level);			// Mikrofonverstärkung 1..10 für das nächste Senden
int rf_tx_on(uint32_t hz, uint16_t dac); // 1 = Sender an
int rf_dmr_tx_on(uint32_t hz, uint16_t dac); // DMR: Träger und PA an, Modulation vom HR_C7000
void rf_tx_off(uint32_t rx_hz);		 // Sender aus, zurück auf Empfang
int rf_tx_active(void);
