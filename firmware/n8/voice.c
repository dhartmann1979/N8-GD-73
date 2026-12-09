// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Sprache abspielen: Sprachburst (27 Byte = drei AMBE-Rahmen) vom Basisband holen (dmr_hw),
// mit dem Codec aus der Spenderfirmware dekodieren und über den Tonpuffer ausgeben. Ohne Unterbrechungen: die
// Hauptschleife ruft voice_poll() oft auf; der Takt ergibt sich aus dem Tonpuffer (8000 Samples je Sekunde).
#include "voice.h"
#include "audio.h"
#include "board.h"
#include "codec.h"
#include "dmr_hw.h"
#include "hw.h"

#define RING 1024u // Samples (128 ms), Zweierpotenz
static int16_t ring[RING];
static uint32_t rd, wr;
static uint8_t burst[27];
static int sub = 3, on;
static uint32_t frames, errs, bursts;

static uint32_t fill(void) { return wr - rd; }

void voice_start(void) {
	if (on) return;
	if (!codec_dec_ready()) { // erster Ruf: wie v1.06 Echtheitsprüfung, dann Decoder vorbereiten
		static int tried;
		if (tried || codec_status() != CODEC_READY) return;
		tried = 1;
		struct codec_auth a;
		codec_auth_run(&a);
		if (!codec_dec_init()) return;
	}
	on = 1, rd = wr = 0, sub = 3;
	audio_route(1);
	audio_open(1);
	audio_buf_start(millis());
}

void voice_stop(void) {
	if (!on) return;
	on = 0;
	audio_buf_stop();
	audio_open(0);
}

int voice_active(void) { return on; }

// Nächster Sprachburst vom Basisband (dmr_hw sammelt sie beim Entschlüsseln aus dem Sprachspeicher)
static int fetch(void) {
	if (!dmr_hw_voice_pop(burst)) return 0;
	bursts++;
	return 1;
}

void voice_poll(uint32_t now) {
	if (!on) return;
	// Ausgabe: je 80 Samples in den Wiedergabepuffer, wenn die Hardware (oder die eigene Uhr) nachfragt;
	// ist nichts dekodiert, Stille
	if (audio_buf_due(now)) {
		int16_t b[80];
		int have = fill() >= 80u;
		for (int i = 0; i < 80; i++) b[i] = have ? ring[(rd + (uint32_t)i) & (RING - 1u)] : 0;
		audio_buf_write(b);
		if (have) rd += 80;
	}
	// Nachschub: ein Rahmen (160 Samples), wenn Platz ist
	if (RING - fill() < 160u) return;
	if (sub >= 3) {
		if (!fetch()) return;
		sub = 0;
	}
	int16_t out[160];
	int e = codec_dec_frame(burst + 9 * sub, sub, out);
	sub++;
	if (e < 0) return;
	frames++;
	if (e) errs++;
	for (int i = 0; i < 160; i++) ring[(wr + (uint32_t)i) & (RING - 1u)] = out[i];
	wr += 160;
}

void voice_stats(uint32_t *n_bursts, uint32_t *n_frames, uint32_t *n_err) {
	*n_bursts = bursts, *n_frames = frames, *n_err = errs;
}
