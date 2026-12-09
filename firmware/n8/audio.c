// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// NF-Weg wie in der Originalfirmware nachgesehen (docs/originalfirmware-analyse.md, "NF-Weg"). Eigene Umsetzung.
#include "audio.h"
#include "board.h"
#include "hw.h"
#include "rf.h"

static int level = 4, open_ = -1, route_codec, pcm_on, fm_c7000 = 1, fm_on, tx_on;

// B18 wählt die Tonquelle für den Lautsprecherverstärker (nachgesehen 08.12. spät): 1 = analog vom AT1846S (FM),
// 0 = Ton aus dem HR_C7000 (DMR-Sprache, Pieptöne). Die Originalfirmware legt B18 beim Start und bei jedem
// FM-Kanal auf 1, bei DMR-Kanälen und während eines Pieptons auf 0. Bis 1.3.0 stand B18 bei FM falsch auf 0.
// Beim FM-Senden immer B18 = 1 wie im Original (das Mikrofon erreicht den AT1846S so; mit B18 = 1 kam am Gerät
// Mikrofonton an)
static void route_apply(void) {
	int codec = route_codec || pcm_on || (fm_c7000 && !tx_on);
	if (tx_on) codec = route_codec;
	pin_out(GPIO_B, ROUTE_PIN, codec ? 0 : 1);
}

void audio_tx(int on) {
	tx_on = on;
	route_apply();
}

// FM-Empfang über den HR_C7000 (nach RadioFoundry hrc7000_fm_rx, MIT; dort am DM-32 gemessen): der AT1846S liefert
// seine NF an den Analogeingang des HR_C7000 (B18 = 0, wie bei DMR), der HR_C7000 läuft im FM-Betrieb
// (WORK_MODE = 0x80; das Original setzt bei FM-Kanälen ebenfalls WORK_MODE Bit 7) und spielt die NF über den Codec
// ab (AUDIO_CONTROL Bit 6). Damit regelt die Lautstärke über den Codec (0xDF) wie im Original. Über Menü › FM-TON
// lässt sich der direkte Weg (B18 = 1, NF vom AT1846S zum Verstärker) wählen.
#define FM_BANDWIDTH REG(SYS + 0x500)
#define FM_DEV_COEF REG(SYS + 0x504)
#define FM_PTT REG(SYS + 0x560)
#define WORK_MODE REG(SYS + 0x100)
static void fm_apply(void) {
	if (fm_on) {
		FM_BANDWIDTH = 0x40; // 12,5 kHz, Bandpass an
		FM_DEV_COEF = 0x40A25;
		FM_PTT = 0;
		WORK_MODE = 0x80;
		if (fm_c7000) SYS_080 |= 1u << 6;
		else SYS_080 &= ~(1u << 6);
	} else {
		SYS_080 &= ~(1u << 6);
	}
	route_apply();
}

void audio_fm(int on) {
	fm_on = on;
	fm_apply();
}

void audio_fm_c7000(int on) {
	fm_c7000 = on;
	fm_apply();
}

void audio_route(int codec) {
	route_codec = codec;
	route_apply();
}

int audio_route_analog(void) { return !(route_codec || pcm_on || fm_c7000); }

static void ms(uint32_t n) { delay(40000u * n); }

void audio_init(void) {
	// Ruhezustand: Tonquelle analog (B18 = 1), Audioschalter aus (B21 = 0), stumm (B22 = 1)
	pin_out(GPIO_B, ROUTE_PIN, 1);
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

// Lautstärke (ab 1.7.0, Daniel: feiner und lauter): 16 Stufen nur über den digitalen Pegel des Codecs (Byte 0xDF,
// Bits 5:0: 0..31 = 0..-31 dB, 32..63 = +32..+1 dB), 3 dB je Stufe von -14 dB (Stufe 1) bis +31 dB (Stufe 16). Das
// Original nutzt 9 Stufen von -14 bis +22 dB und dreht dabei zusätzlich AT1846S 0x44 mit; hier steht 0x44 fest auf
// dem Höchstwert des Originals (0xEE), damit jede Stufe gleich groß ist.
#define RF_VOL 0xEEu
static uint8_t codec_code(int l) {
	int db = l ? -14 + 3 * (l - 1) : -14;
	return (uint8_t)(db <= 0 ? -db : 64 - db);
}

void audio_volume(int l) {
	if (l < 0) l = 0;
	if (l > AUDIO_VOL_MAX) l = AUDIO_VOL_MAX;
	level = l;
	SYS_080 |= 1u << 7;
	SYS_AUDIO = l ? 1u : 0u;
	CODEC_B(0xDF) = codec_code(l) | 0x80u;
	if (!route_codec) rf_write(0x44, (uint16_t)(0x0700u | (l ? RF_VOL : 0u))); // DMR: nur der Codec-Pegel
	SYS_080 &= ~(1u << 7);
}

void audio_open(int on) {
	on = on && level > 0;
	if (on == open_) return;
	open_ = on;
	if (on) {
		audio_volume(level); // Original: bei offenem Squelch Lautstärke (Codec 0xDF, AT1846S 0x44) neu setzen
		rf_mute(0);
		route_apply();
		pin_out(GPIO_B, AUDIO_PIN, 1);
		ms(60);
		pin_out(GPIO_B, MUTE_PIN, 0);
	} else {
		pin_out(GPIO_B, MUTE_PIN, 1);
		pin_out(GPIO_B, AUDIO_PIN, 0);
		rf_mute(1);
	}
}

int audio_is_open(void) { return open_ == 1; }

#define PCM_FIFO ((volatile uint8_t *)(uintptr_t)0x16000980u)
#define PLAY_BUF 0x180000A0u // Wiedergabepuffer (80 Samples) wie im Original

// Wiedergabe wie das Original beim Piepton: B18 = 0 (Ton aus dem Prozessor), SYS 0x080 Bit 5 an, dann je 32 Samples
// in den Tonpuffer, sobald SYS 0x080 Bit 31 frei ist. Bit 4 ist der Aufnahmeweg (Mikrofon), nicht die Wiedergabe.
void audio_pcm_start(void) {
	volatile int16_t *pb = (volatile int16_t *)(uintptr_t)PLAY_BUF;
	for (int i = 0; i < 80; i++) pb[i] = 0; // Wiedergabepuffer still, Ton kommt über den Tonpuffer
	pcm_on = 1;
	route_apply();
	SYS_080 |= 1u << 5;
}

void audio_pcm_stop(void) {
	SYS_080 &= ~(1u << 5); // SYS 0x084 bleibt 3 wie im Original
	pcm_on = 0;
	route_apply();
}

// Kurzer Piepton über den Tonpuffer (blockiert ms Millisekunden), Lautsprecher dabei an
void audio_beep(int hz, int ms_len) {
	int was = open_;
	audio_open(1);
	audio_pcm_start();
	uint32_t ph = 0, step = (uint32_t)hz * 65536u / 8000u;
	for (int n = 0; n < ms_len * 8; n += 32) {
		int16_t blk[32];
		for (int i = 0; i < 32; i++, ph += step) {
			int q = (int)((ph >> 14) & 3u), f = (int)(ph & 0x3FFFu); // Dreieck, reicht für einen Piepton
			int v = q == 0 ? f : q == 1 ? 0x4000 - f : q == 2 ? -f : f - 0x4000;
			blk[i] = (int16_t)(v / 2);
		}
		if (!audio_pcm_write(blk, 32)) break;
	}
	audio_pcm_stop();
	if (was != 1) audio_open(0);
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

// ───────── Wiedergabepuffer 0x180000A0 (am Gerät bestätigt: TON PUFFER A0 piept, 09.12.) ─────────
// Die Hardware spielt die 80 Samples darin im Kreis (10 ms). Das Original füllt ihn in Unterbrechung 59 nach,
// freigegeben über SYS 0x3B0 Bit 5. Wir arbeiten ohne Unterbrechungen und achten stattdessen darauf, ob sich
// Bit 5 von selbst ändert (Hardware löscht die Freigabe bzw. meldet das Ereignis): dann nachfüllen und Bit 5
// wieder setzen, wie es die Unterbrechung des Originals als Erstes tut. Ändert es sich nie, füllen wir nach
// eigener Uhr alle 10 ms nach.
#define IRQ3B0 REG(SYS + 0x3B0)
static uint32_t buf_bit, buf_last, buf_events;
static int buf_timer;

void audio_buf_start(uint32_t now) {
	volatile int16_t *pb = (volatile int16_t *)(uintptr_t)PLAY_BUF;
	for (int i = 0; i < 80; i++) pb[i] = 0;
	pin_out(GPIO_B, ROUTE_PIN, 0);
	IRQ3B0 |= 1u << 5;
	SYS_080 |= 1u << 5;
	buf_bit = IRQ3B0 & (1u << 5);
	buf_last = now, buf_events = 0, buf_timer = 0;
}

void audio_buf_stop(void) {
	SYS_080 &= ~(1u << 5);
	volatile int16_t *pb = (volatile int16_t *)(uintptr_t)PLAY_BUF;
	for (int i = 0; i < 80; i++) pb[i] = 0;
	route_apply();
}

int audio_buf_due(uint32_t now) {
	uint32_t b = IRQ3B0 & (1u << 5);
	if (b != buf_bit) { // Ereignis der Hardware
		IRQ3B0 |= 1u << 5;
		buf_bit = IRQ3B0 & (1u << 5);
		buf_events++;
		buf_last = now;
		return 1;
	}
	if (!buf_events && now - buf_last >= 25u) buf_timer = 1; // keine Ereignisse: eigene Uhr
	if (buf_timer && now - buf_last >= 10u) {
		buf_last += 10u;
		if (now - buf_last >= 10u) buf_last = now; // weit zurück: nicht aufholen
		return 1;
	}
	return 0;
}

void audio_buf_write(const int16_t *s80) {
	volatile int16_t *pb = (volatile int16_t *)(uintptr_t)PLAY_BUF;
	for (int i = 0; i < 80; i++) pb[i] = s80[i];
}

// ───────── Mikrofon für DMR-Senden: Aufnahmepuffer 0x18000000 (80 Samples, 10 ms) ─────────
// Das Original liest ihn in Unterbrechung 60 (SYS 0x080 Bit 4 = Aufnahme an, Ereignis in 0x3B0 Bit 4). Wie beim
// Wiedergabepuffer: Ereignisbit beobachten, sonst eigene 10-ms-Uhr.
#define MIC_BUF 0x18000000u
static uint32_t mic_bit, mic_last, mic_events;

void audio_mic_start(uint32_t now) {
	SYS_080 |= 1u << 4;
	IRQ3B0 |= 1u << 4;
	mic_bit = IRQ3B0 & (1u << 4);
	mic_last = now, mic_events = 0;
}

void audio_mic_stop(void) { SYS_080 &= ~(1u << 4); }

int audio_mic_read(uint32_t now, int16_t *s80) {
	uint32_t b = IRQ3B0 & (1u << 4);
	int due = 0;
	if (b != mic_bit) {
		IRQ3B0 |= 1u << 4;
		mic_bit = IRQ3B0 & (1u << 4);
		mic_events++;
		mic_last = now;
		due = 1;
	} else if (!mic_events && now - mic_last >= 10u) {
		mic_last += 10u;
		if (now - mic_last >= 10u) mic_last = now;
		due = 1;
	}
	if (!due) return 0;
	volatile int16_t *mb = (volatile int16_t *)(uintptr_t)MIC_BUF;
	for (int i = 0; i < 80; i++) s80[i] = mb[i];
	return 1;
}

int audio_buf_mode(void) { return buf_events ? 2 : buf_timer ? 1 : 0; }

// Menü › Audio-Test: jedes Glied des NF-Wegs einzeln schalten (Bits wie AT_* in audio.h)
void audio_test(unsigned bits) {
	pin_out(GPIO_B, ROUTE_PIN, (bits & (AT_ROUTE | AT_TONE | AT_TONEBUF)) ? 0 : 1);
	// TON schaltet den Lautsprecher selbst mit ein (B21 = 1, B22 = 0), damit er allein hörbar ist
	pin_out(GPIO_B, AUDIO_PIN, (bits & (AT_SWITCH | AT_TONE | AT_TONEBUF)) ? 1 : 0);
	pin_out(GPIO_B, MUTE_PIN, (bits & (AT_UNMUTE | AT_TONE | AT_TONEBUF)) ? 0 : 1);
	rf_mute(!(bits & AT_RFAF));
	// Wiedergabepuffer 0x180000A0 (80 Samples, das Original füllt ihn alle 10 ms in Unterbrechung 59): bei TON
	// PUFFER fest mit 1 kHz (genau 10 Schwingungen, läuft ohne Nachfüllen rund), sonst Stille, damit beim Ton über
	// den Tonpuffer 0x16000980 nichts anderes mitspielt.
	static const int16_t sine8[8] = {0, 5657, 8000, 5657, 0, -5657, -8000, -5657};
	volatile int16_t *pb = (volatile int16_t *)(uintptr_t)PLAY_BUF;
	for (int i = 0; i < 80; i++) pb[i] = (bits & AT_TONEBUF) ? sine8[i & 7] : 0;
	if (bits & (AT_TONE | AT_TONEBUF)) SYS_080 |= 1u << 5; // Wiedergabe (TON TAKT füllt main.c nach)
	else SYS_080 &= ~(1u << 5);
	pcm_on = 0;
	CODEC_B(0xDF) = (uint8_t)((CODEC_B(0xDF) & 0x7Fu) | ((bits & AT_ANALOG) ? 0x80u : 0u));
	open_ = -1; // danach stellt audio_open den Normalzustand wieder her
}
