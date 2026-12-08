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
