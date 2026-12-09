// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Codec aus der Spenderfirmware (Radioddity v1.06). Die App schneidet ihn beim Flashen aus der Datei des
// Nutzers aus und hängt ihn als "Codec-Slot" hinter unser Abbild (4-KB-Grenze). Im Repository und in den Releases
// steht davon kein Byte, nur wo er liegt und wie er angeschlossen wird (docs/codec.md).
#pragma once
#include <stdint.h>

enum codec_status {
	CODEC_MISSING, // kein Slot hinter dem Abbild (ohne Spender geflasht)
	CODEC_BAD,     // Slot da, aber Kopf, Länge oder Prüfsumme passen nicht zu v1.06
	CODEC_PATCH,   // Slot passt, aber eine Anschlussstelle sieht anders aus als erwartet
	CODEC_READY,   // geladen und angeschlossen
};

enum codec_status codec_load(void);
// Warum FALSCH: reason 1 = Kopf, 2 = CRC Code, 3 = CRC Tabellen; mit Blockliste der App: Zahl der Blöcke (1 KB),
// erster schlechter Block (ab 1) und Zahl der schlechten Blöcke.
struct codec_diag {
	int reason, blocks, first_bad, bad;
	uint32_t code_crc, data_crc;
};
const struct codec_diag *codec_diag(void);
enum codec_status codec_status(void);
uint32_t codec_slot_addr(void);

// Echtheitsprüfung des Codecs mit dem Sicherheitschip (I2C A5/A6) wie in der Originalfirmware: bis zu drei
// Durchläufe. Ergebnis je Durchlauf in ret[0..2], Rückgabe = Anzahl Durchläufe, Dauer in *ms.
struct codec_auth {
	int runs;
	uint32_t ret[3];
	uint32_t ms;
	uint8_t flag;	  // Merker des Codecs nach der Prüfung (1 = Chip erkannt)
	uint8_t chip_ack; // 1 = Chip hat auf seine Adresse geantwortet
	uint32_t key;	  // vom Codec abgelegter Wert nach der Prüfung (4 Byte)
};
void codec_auth_run(struct codec_auth *r);

// DMR-Sprache: Decoder des Codecs vorbereiten (nach codec_load), dann je 9-Byte-Rahmen 160 Samples (8 kHz).
// Die 27 Byte eines Sprachbursts legt das DMR-Basisband des HR_C7000 bei 0x16000960 ab (drei Rahmen).
int codec_dec_init(void);
int codec_dec_ready(void);
int codec_dec_frame(const uint8_t *in9, int sub, int16_t *out160); // Fehlerzahl, -1 ohne Codec
// Kodieren (für DMR-Senden): nach codec_dec_init bereit; 160 Samples -> 9 Byte. -1 ohne Codec
int codec_enc_ready(void);
int codec_enc_frame(const int16_t *in160, uint8_t *out9);
#define CODEC_VOICE_BUF 0x16000960u
