// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// NF-Weg wie in der Originalfirmware nachgesehen (docs/originalfirmware-analyse.md, "NF-Weg"). Eigene Umsetzung.
#include "audio.h"
#include "board.h"
#include "hw.h"
#include "rf.h"

static int level = 4, open_ = -1;

static void ms(uint32_t n) { delay(40000u * n); }

void audio_init(void) {
	// Ruhezustand: Verstärker aus (B18 = 1), Audioschalter aus (B21 = 0), stumm (B22 = 1)
	pin_out(GPIO_B, AMP_PIN, 1);
	pin_out(GPIO_B, AUDIO_PIN, 0);
	pin_out(GPIO_B, MUTE_PIN, 1);
	// Grundeinstellung des Basisband-/Audioteils, wie die Originalfirmware sie beim Start VOR dem Codec setzt
	// (unabhängig von FM/DMR; nachgesehen 08.12. abends): SYS 0x000 = 0x190, 0x070 Bit 31 an / Bit 5 und 2 aus,
	// 0x074 |= 0x41C3, 0x084 = 3 (Ton- und Aufnahmeweg). Bisher setzte die eigene Firmware das nur für DMR.
	REG(SYS + 0x000) = 0x190;
	REG(SYS + 0x070) |= 1u << 31;
	REG(SYS + 0x070) &= ~((1u << 5) | (1u << 2));
	REG(SYS + 0x074) |= 0x41C3u;
	REG(SYS + 0x084) = 3;
	CODEC_B(0xD2) |= 3u; // Analogteil aus, dann der Reihe nach an
	REG(SYS) &= ~(1u << 4);
	ms(2);
	CODEC_B(0xD2) &= (uint8_t)~1u;
	ms(100);
	CODEC_B(0xD2) &= (uint8_t)~2u;
	CODEC_B(0xD3) = 0x40;
	CODEC_B(0xCB) = 0x00;
	CODEC_B(0xCC) |= 0x40;
	CODEC_B(0xC9) = 0xC0;
	CODEC_B(0xCF) &= (uint8_t)~0x10u;
	ms(100);
	CODEC_B(0xCF) &= 0x7F;
	CODEC_B(0xC8) = 0xC0;
	CODEC_B(0xCD) &= (uint8_t)~0x10u;
	for (int i = 0; i < 100 && (SYS_AUDIO & 0x80000000u); i++) ms(10), wdt_feed(); // bis der Codec bereit ist (max. 1 s)
	CODEC_B(0xCD) &= 0x7F;
	ms(100);
	CODEC_B(0xDF) = 0xAB;
	CODEC_B(0xE5) = 0x8B;
	SYS_AUDIO = 1;
	audio_volume(level);
	audio_open(0);
}

// Pegeltabellen (Werte aus der Originalfirmware abgelesen): Codec-Byte 0xDF und AT1846S 0x44 Bits 7:0
static const uint8_t codec_vol[AUDIO_VOL_MAX + 1] = {0x8E, 0x88, 0x82, 0xBC, 0xB7, 0xB4, 0xB0, 0xAE, 0xAA};
static const uint8_t rf_vol[AUDIO_VOL_MAX + 1] = {0x00, 0x22, 0x44, 0x66, 0x88, 0xAA, 0xCC, 0xDD, 0xEE};

void audio_volume(int l) {
	if (l < 0) l = 0;
	if (l > AUDIO_VOL_MAX) l = AUDIO_VOL_MAX;
	level = l;
	SYS_080 |= 1u << 7;
	SYS_AUDIO = l ? 1u : 0u;
	CODEC_B(0xDF) = codec_vol[l] | 0x80u;
	rf_write(0x44, (uint16_t)(0x0700u | rf_vol[l]));
	SYS_080 &= ~(1u << 7);
}

void audio_open(int on) {
	on = on && level > 0;
	if (on == open_) return;
	open_ = on;
	if (on) {
		audio_volume(level); // Original: bei offenem Squelch Lautstärke (Codec 0xDF, AT1846S 0x44) neu setzen
		rf_mute(0);
		pin_out(GPIO_B, AMP_PIN, 0); // Verstärker an
		pin_out(GPIO_B, AUDIO_PIN, 1);
		ms(60);
		pin_out(GPIO_B, MUTE_PIN, 0);
	} else {
		pin_out(GPIO_B, MUTE_PIN, 1);
		pin_out(GPIO_B, AUDIO_PIN, 0);
		pin_out(GPIO_B, AMP_PIN, 1); // Verstärker aus
		rf_mute(1);
	}
}

int audio_is_open(void) { return open_ == 1; }

#define PCM_FIFO ((volatile uint8_t *)(uintptr_t)0x16000980u)

void audio_pcm_start(void) {
	REG(SYS + 0x084) |= 1u;
	SYS_080 |= 1u << 4;
}

void audio_pcm_stop(void) {
	SYS_080 &= ~(1u << 4); // SYS 0x084 bleibt 3 wie im Original
}

int audio_pcm_write(const int16_t *s, int n) {
	for (int b = 0; b + 32 <= n; b += 32) {
		uint32_t spin = 0;
		while (SYS_080 & 0x80000000u) {
			if (++spin > 2000000u) return 0; // weit über 4 ms: Puffer läuft nicht
		}
		for (int i = 0; i < 32; i++) {
			uint16_t v = (uint16_t)s[b + i];
			PCM_FIFO[2 * i] = (uint8_t)v;
			PCM_FIFO[2 * i + 1] = (uint8_t)(v >> 8);
		}
		wdt_feed();
	}
	return 1;
}

int audio_pcm_ready(void) { return !(SYS_080 & 0x80000000u); }

// Menü › Audio-Test: jedes Glied des NF-Wegs einzeln schalten (Bits wie AT_* in audio.h)
void audio_test(unsigned bits) {
	pin_out(GPIO_B, AMP_PIN, (bits & AT_AMP) ? 0 : 1);
	pin_out(GPIO_B, AUDIO_PIN, (bits & AT_SWITCH) ? 1 : 0);
	pin_out(GPIO_B, MUTE_PIN, (bits & AT_UNMUTE) ? 0 : 1);
	rf_mute(!(bits & AT_RFAF));
	if (bits & AT_REC) SYS_080 |= 1u << 5; // SYS 0x084 bleibt 3 (Grundeinstellung)
	else SYS_080 &= ~(1u << 5);
	if (bits & AT_TONE) audio_pcm_start();
	else audio_pcm_stop();
	CODEC_B(0xDF) = (uint8_t)((CODEC_B(0xDF) & 0x7Fu) | ((bits & AT_ANALOG) ? 0x80u : 0u));
	open_ = -1; // danach stellt audio_open den Normalzustand wieder her
}
