// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Oberfläche im N8-Stil, zeichnet in den Bildspeicher (gfx). Ohne Hardware, läuft auch im Simulator.
#pragma once
#include <stdint.h>
#include "keys.h"

struct ui_status {
	uint32_t clock_action; // aus clock_setup
	int timer;	       // 1 = Kerntimer zählt
	int usb;	       // 1 = vom Rechner konfiguriert
	uint32_t faults;
	int rf;		       // 1 = AT1846S antwortet
	uint16_t rf_id;
	int rssi_raw;
};

enum ui_request { UI_REQ_NONE, UI_REQ_POWER_OFF, UI_REQ_CONTRAST, UI_REQ_LIGHT, UI_REQ_INVERT, UI_REQ_SPEAKER };

void ui_init(uint32_t now);
void ui_event(enum key k, enum key_event e, uint32_t now);
void ui_tick(uint32_t now); // z. B. lange gedrückte Ein/Aus-Taste
// Empfangspegel in dBm für das S-Meter (unter -200: kein Wert, z. B. solange der RF-Teil fehlt)
void ui_rssi(int dbm);
void ui_draw(const struct ui_status *st, uint32_t now);
enum ui_request ui_take_request(void);
uint8_t ui_contrast(void);
int ui_light(void);
int ui_inverted(void);
int ui_speaker(void);
uint32_t ui_freq_hz(void); // gewählte Empfangsfrequenz

// Für Simulator und Tests: Bildschirm direkt wählen
enum ui_screen { SCR_BOOT, SCR_MAIN, SCR_MENU, SCR_KEYTEST, SCR_DISPLAY, SCR_INFO, SCR_OFF };
void ui_show(enum ui_screen s);
