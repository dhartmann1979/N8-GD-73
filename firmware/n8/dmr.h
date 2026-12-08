// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Protokollschicht (ETSI TS 102 361-1/-2), eigene Umsetzung ohne Hardware: Link Control auswerten, Embedded LC
// aus vier Fragmenten zusammensetzen, Talker Alias sammeln, GPS-Info (Position) lesen und daraus Richtung und
// Geschwindigkeit schätzen. Läuft auch im Simulator und in den Tests am PC (test/dmr_test.c).
#pragma once
#include <stdint.h>

enum dmr_flco { FLCO_GROUP = 0, FLCO_PRIVATE = 3, FLCO_TA_HDR = 4, FLCO_TA_1 = 5, FLCO_TA_2 = 6, FLCO_TA_3 = 7,
		FLCO_GPS = 8 };

#define DMR_TA_MAX 31 // Zeichen (7-Bit-Format), bei 8 Bit 27, bei UTF-16 13

struct dmr_call {
	int active;		// 1 = Ruf läuft
	int group;		// 1 = Gruppenruf, 0 = Einzelruf
	uint32_t src, dst;	// Rufer-ID, Ziel (TG bzw. ID)
	uint32_t start_ms, last_ms;
	// Talker Alias
	uint8_t ta_fmt, ta_len, ta_have; // Format 0..3, Länge in Zeichen, Bit k = Block k empfangen (0 = Kopf)
	uint8_t ta_raw[4][7];
	char alias[DMR_TA_MAX + 1];      // lesbarer Text (ASCII, Umlaute als \x10-\x12 bzw. ?)
	// Position (GPS-Info-LC)
	int has_pos;
	int32_t lat_e6, lon_e6;	// Mikrograd
	uint8_t pos_err;	// 0..7 (ETSI-Klassen)
	uint32_t pos_ms;
	int has_motion;		// Richtung/Geschwindigkeit aus zwei Positionen
	uint16_t course_deg;	// 0..359
	uint16_t speed_kmh;
	int32_t prev_lat_e6, prev_lon_e6;
	uint32_t prev_ms;
};

// Eine Full LC (9 Byte, nach FEC und Prüfung) in den Rufzustand übernehmen. now: Zeit in ms.
void dmr_lc(struct dmr_call *c, const uint8_t lc[9], uint32_t now);
void dmr_call_end(struct dmr_call *c, uint32_t now);

// Embedded LC: 4 Fragmente zu je 32 Bit (aus Burst B, C, D, E). Liefert 1 und lc[9], wenn Prüfsumme und
// Spaltenparität stimmen. frag: 4 × 4 Byte, Bits wie gesendet (MSB zuerst).
int dmr_emb_lc(const uint8_t frag[4][4], uint8_t lc[9]);
// Gegenrichtung (für Tests und den Simulator)
void dmr_emb_lc_build(const uint8_t lc[9], uint8_t frag[4][4]);
uint8_t dmr_emb_cs(const uint8_t lc[9]); // 5-Bit-Prüfsumme (Summe der Bytes mod 31)

// Hilfen
void dmr_locator(int32_t lat_e6, int32_t lon_e6, char out[7]); // Maidenhead, 6 Stellen ("JO41or")
const char *dmr_compass(uint16_t deg);			      // N, NO, O, SO, S, SW, W, NW
// Strecke (m) und Richtung (Grad) zwischen zwei Punkten, Näherung für kurze Strecken
uint32_t dmr_distance_m(int32_t lat1, int32_t lon1, int32_t lat2, int32_t lon2, uint16_t *bearing);

// Bausteine für Tests/Simulator: LC erzeugen
void dmr_lc_voice(uint8_t lc[9], int group, uint32_t dst, uint32_t src);
void dmr_lc_gps(uint8_t lc[9], int32_t lat_e6, int32_t lon_e6, uint8_t err);
int dmr_lc_ta(uint8_t lc[4][9], const char *text); // 7-Bit-Format, liefert Anzahl LCs (1..4)
