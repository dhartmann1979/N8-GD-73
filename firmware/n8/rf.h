// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// RF-Teil: AT1846S an Software-I2C (SCL A7, SDA A8, Adresse 0xE2), Umschaltung Empfangs-/Sendeweg B2/B3/B4,
// NF-Verstärker B18. Stand Firmware 0.5: NUR EMPFANG. Der Sender wird nie eingeschaltet (0x30 Bit 6 bleibt 0,
// B2 und B3 bleiben 0).
#pragma once
#include <stdint.h>

int rf_init(void);			// 1 = AT1846S antwortet (Kennung 0x1846)
uint16_t rf_id(void);			// Register 0x00 beim Start
void rf_rx(uint32_t hz);		// Empfang auf hz
int rf_rssi_raw(void);			// Register 0x1B Bits 15:8, -1 ohne Chip
int rf_rssi_dbm(void);			// aus rf_rssi_raw (Annahme: dBm = raw - 135), -999 ohne Chip
void rf_speaker(int on);		// NF-Verstärker (B18)
int rf_speaker_on(void);
