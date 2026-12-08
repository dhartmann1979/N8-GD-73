// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Glue for the N8schicht vocoder decoder on the radio: math the shim <cmath> needs, std::nothrow, C++ runtime stubs,
// and a small C API (voc.h) with one statically placed decoder.
#include <new>

#include "fastmath.h"
#include "halfrate.h"
#include "voc.h"

namespace std {
const nothrow_t nothrow{};
}

float n8_logf(float x) { return halfrate::core::fast_log2(x) * 0.69314718f; }
float n8_expf(float x) { return halfrate::core::fast_exp2(x * 1.44269504f); }

#ifdef N8_TARGET
extern "C" void __cxa_pure_virtual(void) {
	for (;;) {
	}
}
void operator delete(void *) noexcept {}
void operator delete(void *, size_t) noexcept {}
void *operator new(size_t, const std::nothrow_t &) noexcept { return nullptr; }
#endif

alignas(8) static unsigned char dec_mem[7168];
static hr_decoder *dec;

extern "C" int voc_init(void) {
	if (hr_decoder_size() > sizeof dec_mem) return 0;
	dec = hr_decoder_init_at(dec_mem);
	return dec != nullptr;
}

extern "C" int voc_decode_air(const uint8_t air[9], int16_t pcm[160]) { return hr_decode_air(dec, air, pcm); }
extern "C" int voc_decode_lost(int16_t pcm[160]) { return hr_decode(dec, nullptr, pcm); }

// Benchmark for the radio: n frames from a fixed pseudo-random pattern (every third frame repeated to also hit the
// voice path with stable parameters), FNV-1a hash over all samples. The PC gets the same hash from the same code
// (test/voc_test.cc), so the radio shows whether it decodes bit-exactly and how long one frame takes.
extern "C" uint32_t voc_bench(int n, uint32_t (*now_ms)(void), void (*feed)(void), uint32_t *elapsed_ms) {
	voc_init();
	uint32_t x = 12345u, h = 2166136261u;
	uint8_t air[9];
	int16_t pcm[160];
	uint32_t t0 = now_ms ? now_ms() : 0;
	for (int i = 0; i < n; i++) {
		if (i % 3 != 2)
			for (int j = 0; j < 9; j++) x = x * 1103515245u + 12345u, air[j] = (uint8_t)(x >> 16);
		voc_decode_air(air, pcm);
		for (int k = 0; k < 160; k++) h = (h ^ (uint16_t)pcm[k]) * 16777619u;
		if (feed) feed();
	}
	if (elapsed_ms) *elapsed_ms = now_ms ? now_ms() - t0 : 0;
	voc_init();
	return h;
}
