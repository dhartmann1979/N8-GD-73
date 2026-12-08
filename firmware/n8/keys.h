// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Tasten des GD-73 (gemessen 08.12.2026 mit Sonde 0.13 und dem Tasten-Assistenten der App).
#pragma once
#include <stdint.h>

enum key {
	K_PTT,
	K_SIDE, // Seitentaste unter der PTT
	K_VOLUP,
	K_VOLDN,
	K_POWER,
	K_MENU,
	K_UP,
	K_ESC,
	K_P1,
	K_DOWN,
	K_P2,
	K_COUNT
};

enum key_event { KE_NONE, KE_PRESS, KE_LONG, KE_REPEAT, KE_RELEASE };

#define KEY_DEBOUNCE_MS 30u
#define KEY_LONG_MS 800u
#define KEY_REPEAT_MS 150u
#define KEY_POWER_OFF_MS 3000u

uint32_t keys_hw_scan(void); // Bit k = Taste k gedrückt (keys_hw.c, nur am Gerät)
void keys_hw_init(void);

// Entprellen und Ereignisse, ohne Hardware (läuft auch im Simulator)
void keys_feed(uint32_t raw, uint32_t now_ms);
int keys_next(enum key *k, enum key_event *e);
uint32_t keys_state(void); // entprellt, Bit k = gedrückt
uint32_t keys_held_ms(enum key k, uint32_t now_ms);
const char *key_name(enum key k);
