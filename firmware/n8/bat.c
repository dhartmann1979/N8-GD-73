// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
#include "bat.h"

int bat_level(int raw, int prev) {
	if (raw > 450) return 3;
	if (raw >= 411 && raw <= 444) return 2;
	if (raw >= 381 && raw <= 404) return 1;
	if (raw >= 361 && raw <= 374) return 0;
	if (raw <= 354) return BAT_EMPTY;
	return prev; // Lücke zwischen zwei Bereichen: Stufe halten
}

uint32_t bat_mv(int raw) { return raw <= 0 ? 0 : ((uint32_t)raw * 4200u + BAT_FULL_RAW / 2) / BAT_FULL_RAW; }

int bat_percent(int raw) {
	if (raw < 0) return -1;
	if (raw <= 354) return 0;
	if (raw >= BAT_FULL_RAW) return 100;
	return (raw - 354) * 100 / (BAT_FULL_RAW - 354);
}
