// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
#pragma once

// Zweifarbige LED an B0 und B1 (in der Originalfirmware nachgesehen: beide Ausgänge, je von einem Zeitzähler auf
// high/low geschaltet). Welche Farbe an welchem Pin hängt, ist noch nicht am Gerät bestätigt: Menü › LED-Test.
#define LED_GREEN_PIN 0 // B0, Vermutung
#define LED_RED_PIN 1	// B1, Vermutung

void led_init(void);
void led_set(int green, int red); // gelb = beide
void led_raw(int b0, int b1);	  // für den LED-Test: Pins direkt
