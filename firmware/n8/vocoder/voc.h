// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// AMBE+2 (DMR half-rate) decoder of the N8schicht vocoder (vocoder/src, from N8Crosslink, GPL-3.0-or-later).
// One decoder, 8 kHz, 160 samples per 20 ms frame.
#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
int voc_init(void);					// 1 = ready
int voc_decode_air(const uint8_t air[9], int16_t pcm[160]); // 9-byte on-air frame (FEC + interleave)
int voc_decode_lost(int16_t pcm[160]);			// frame missing: conceal
// Rechenzeit und Bitgleichheit am Gerät messen (siehe voc_glue.cc); liefert den Prüfwert über alle Samples
uint32_t voc_bench(int n, uint32_t (*now_ms)(void), void (*feed)(void), uint32_t *elapsed_ms);
#define VOC_BENCH_FRAMES 250 // 5 s Sprache: am Gerät mit der Stoppuhr nachprüfbar
#define VOC_BENCH_HASH 0xCADA8478u // Prüfwert am PC (make test)
#ifdef __cplusplus
}
#endif
