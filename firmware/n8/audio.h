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
