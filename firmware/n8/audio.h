// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// NF-Weg: Codec des HR_C7000 einschalten, Lautstärke 0..8, Lautsprecher bei offenem Squelch an/aus.
#pragma once
#include <stdint.h>

#define AUDIO_VOL_MAX 16

void audio_init(void);		  // Codec-Einschaltfolge, Ausgang stumm
void audio_volume(int level);	  // 0..16: Codec-Pegel -14 ... +31 dB in 3-dB-Schritten, AT1846S 0x44 fest
void audio_open(int on);	  // Lautsprecher an (Squelch offen) oder stumm
void audio_route(int codec);	  // Tonquelle B18: 0 = analog vom AT1846S (FM), 1 = aus dem HR_C7000 (DMR)
void audio_fm(int on);		  // FM-Kanal aktiv: HR_C7000 im FM-Betrieb, NF je nach audio_fm_c7000
void audio_fm_c7000(int on);	  // 1 = FM-NF über den HR_C7000 und Codec (Vorgabe), 0 = analog direkt (B18 = 1)
void audio_tx(int on);		  // Senden: FM-Mikrofonweg (B18 = 1) erzwingen
int audio_route_analog(void);	  // 1 = B18 steht auf analog (FM)
void audio_beep(int hz, int ms);  // Piepton über den Tonpuffer (blockiert)
int audio_is_open(void);

// Ton aus dem Prozessor (DMR-Sprache, Töne): Tonpuffer des HR_C7000 (0x16000980, 32 Samples zu 16 Bit, 8 kHz).
// Wie die Originalfirmware beim Piepton: B18 = 0, SYS+0x080 Bit 5 einschalten, vor jedem Block warten, bis
// SYS+0x080 Bit 31 frei ist. audio_pcm_write liefert 0, wenn der Puffer nicht frei wird (Zeitüberschreitung).
void audio_pcm_start(void);
void audio_pcm_stop(void);
int audio_pcm_write(const int16_t *s, int n); // n Vielfaches von 32
int audio_pcm_ready(void); // Tonpuffer nimmt den nächsten Block

// Wiedergabepuffer 0x180000A0 (80 Samples, 10 ms, Weg des Originals für DMR-Sprache; am Gerät hörbar)
void audio_buf_start(uint32_t now);
void audio_buf_stop(void);
int audio_buf_due(uint32_t now);	  // 1 = jetzt 80 neue Samples schreiben
void audio_buf_write(const int16_t *s80);
int audio_buf_mode(void);		  // 2 = Takt aus der Hardware, 1 = eigene Uhr, 0 = noch unbekannt

// Menü › Audio-Test (am Gerät herausfinden, welches Glied fehlt)
#define AT_ROUTE 1u	// Tonquelle B18 = 0 (Prozessor statt AT1846S)
#define AT_SWITCH 2u	// Audioschalter B21 = 1
#define AT_UNMUTE 4u	// Stummschaltung B22 = 0
#define AT_RFAF 8u	// AT1846S NF frei (0x30 Bit 7)
#define AT_TONE 16u	// 440 Hz laufend in den Wiedergabepuffer nachgefüllt (Takt-Test für die Sprache)
#define AT_TONEBUF 32u	// 1 kHz fest im Wiedergabepuffer 0x180000A0 (Weg des Originals für Sprache)
#define AT_ANALOG 64u	// Codec 0xDF Bit 7
#define AT_N 7
void audio_test(unsigned bits);

// Mikrofon über den Codec des HR_C7000 (DMR-Senden): Aufnahme an/aus, je 10 ms 80 Samples (1 = neue da)
void audio_mic_start(uint32_t now);
void audio_mic_stop(void);
int audio_mic_read(uint32_t now, int16_t *s80);
