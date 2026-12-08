// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
// Prüfwert des Vocoder-Benchmarks am PC (derselbe Code wie am Gerät, mit den Ersatz-Headern aus vocoder/shim).
#include <stdio.h>
#include "../vocoder/voc.h"
int main(void) {
	uint32_t h = voc_bench(VOC_BENCH_FRAMES, 0, 0, 0);
	printf("VOC_BENCH_HASH 0x%08X\n", (unsigned)h);
	return 0;
}
