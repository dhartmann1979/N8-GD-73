// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// NF-Weg: Codec des HR_C7000 einschalten, Lautstärke 0..8, Lautsprecher bei offenem Squelch an/aus.
#pragma once
#include <stdint.h>

#define AUDIO_VOL_MAX 8

void audio_init(void);		  // Codec-Einschaltfolge, Ausgang stumm
void audio_volume(int level);	  // 0..8 (Codec-Pegel + AT1846S 0x44)
void audio_open(int on);	  // Lautsprecher an (Squelch offen) oder stumm
int audio_is_open(void);

// Ton aus dem Prozessor (Vocoder, Töne): Tonpuffer des HR_C7000 (0x16000980, 32 Samples zu 16 Bit, 8 kHz).
// Wie die Originalfirmware: SYS+0x084 Bit 0 und SYS+0x080 Bit 4 einschalten, vor jedem Block warten, bis
// SYS+0x080 Bit 31 frei ist. audio_pcm_write liefert 0, wenn der Puffer nicht frei wird (Zeitüberschreitung).
void audio_pcm_start(void);
void audio_pcm_stop(void);
int audio_pcm_write(const int16_t *s, int n); // n Vielfaches von 32
int audio_pcm_ready(void); // Tonpuffer nimmt den nächsten Block

// Menü › Audio-Test (am Gerät herausfinden, welches Glied fehlt)
#define AT_AMP 1u	// NF-Verstärker B18 an (Pegel 0)
#define AT_SWITCH 2u	// Audioschalter B21 = 1
#define AT_UNMUTE 4u	// Stummschaltung B22 = 0
#define AT_RFAF 8u	// AT1846S NF frei (0x30 Bit 7)
#define AT_TONE 16u	// 1-kHz-Ton über den Tonpuffer
#define AT_REC 32u	// Aufnahmeweg SYS 0x084 Bit 1 + 0x080 Bit 5 (wie das Original bei offenem Squelch)
#define AT_ANALOG 64u	// Codec 0xDF Bit 7
#define AT_N 7
void audio_test(unsigned bits);
