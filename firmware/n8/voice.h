// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Sprache: Sprachpuffer des HR_C7000 -> Codec (Spenderfirmware v1.06) -> Tonpuffer -> Lautsprecher.
#pragma once
#include <stdint.h>

void voice_start(void); // bei Rufbeginn (nur mit geladenem Codec)
void voice_stop(void);	// bei Rufende
int voice_active(void);
// oft aufrufen: irq_sum = Summe der gezählten Basisband-Unterbrechungen (neuer Burst), now in ms
void voice_poll(uint32_t irq_sum, uint32_t now);
void voice_stats(uint32_t *n_bursts, uint32_t *n_frames, uint32_t *n_err);
