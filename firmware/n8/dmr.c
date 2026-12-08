// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Protokollschicht, eigene Umsetzung nach den öffentlichen ETSI-Normen TS 102 361-1/-2. Siehe docs/dmr.md.
#include "dmr.h"

static int32_t sext(uint32_t v, int bits) { // Zweierkomplement mit "bits" Stellen
	uint32_t m = 1u << (bits - 1);
	return (int32_t)((v ^ m) - m);
}

// ───────────── Talker Alias ─────────────

static char map_latin1(uint32_t c) { // Zeichen auf unsere Schrift abbilden
	if (c >= 0x20 && c < 0x7F) return (char)c;
	switch (c) {
	case 0xE4: return '\x10';
	case 0xF6: return '\x11';
	case 0xFC: return '\x12';
	case 0xC4: return '\x01';
	case 0xD6: return '\x02';
	case 0xDC: return '\x03';
	case 0xDF: return 's';
	default: return '?';
	}
}

static int ta_bit(const struct dmr_call *c, int fmt7, int i, int *ok) {
	// Bit i des Datenstroms: Kopf (Bytes 2..8 der LC, beim 7-Bit-Format ab Bit 0 von Byte 2, sonst ab Byte 3),
	// dann Block 1..3 mit je 7 Byte.
	int hdr_bits = fmt7 ? 49 : 48;
	int blk, pos;
	if (i < hdr_bits) {
		blk = 0, pos = fmt7 ? i + 7 : i + 8; // Bitposition in den 56 Bit des Kopfs (Bit 7 von Byte 2 = 0)
	} else {
		i -= hdr_bits;
		blk = 1 + i / 56, pos = i % 56;
	}
	if (blk > 3 || !(c->ta_have & (1u << blk))) {
		*ok = 0;
		return 0;
	}
	return (c->ta_raw[blk][pos >> 3] >> (7 - (pos & 7))) & 1;
}

static void ta_decode(struct dmr_call *c) {
	int fmt = c->ta_fmt, n = 0, ok = 1, i = 0;
	int unit = fmt == 0 ? 7 : fmt == 3 ? 16 : 8;
	int chars = c->ta_len;
	uint32_t pend = 0; // UTF-8: angefangenes Zeichen
	int need = 0;
	for (int k = 0; ok && k < chars && n < DMR_TA_MAX; k++) {
		uint32_t v = 0;
		for (int b = 0; b < unit; b++) v = v << 1 | (uint32_t)ta_bit(c, fmt == 0, i++, &ok);
		if (!ok) break;
		if (fmt == 2) { // UTF-8
			if (need) {
				pend = pend << 6 | (v & 0x3F);
				if (--need == 0) c->alias[n++] = map_latin1(pend);
				continue;
			}
			if (v < 0x80) c->alias[n++] = (char)v;
			else if ((v & 0xE0) == 0xC0) pend = v & 0x1F, need = 1;
			else if ((v & 0xF0) == 0xE0) pend = v & 0x0F, need = 2;
			else c->alias[n++] = '?';
		} else {
			c->alias[n++] = map_latin1(v);
		}
	}
	while (n > 0 && c->alias[n - 1] == ' ') n--;
	c->alias[n] = 0;
}

// ───────────── Position ─────────────

// cos(x) für x in Grad × 1e6, auf etwa 1e-3 genau (reicht für Strecken bis einige km)
static float cos_deg(float d) {
	float x = d * 0.0174532925f; // rad
	if (x < 0) x = -x;
	float x2 = x * x;
	return 1 - x2 / 2 + x2 * x2 / 24 - x2 * x2 * x2 / 720;
}

static float atan2_deg(float y, float x) { // Näherung, Fehler < 0,3°
	float ax = x < 0 ? -x : x, ay = y < 0 ? -y : y;
	if (ax < 1e-9f && ay < 1e-9f) return 0;
	float a = ax > ay ? ay / ax : ax / ay;
	float r = a * (45.0f - (a - 1) * (14.0f + 3.83f * a)); // Grad
	if (ay > ax) r = 90 - r;
	if (x < 0) r = 180 - r;
	if (y < 0) r = -r;
	return r;
}

uint32_t dmr_distance_m(int32_t lat1, int32_t lon1, int32_t lat2, int32_t lon2, uint16_t *bearing) {
	float k = 0.111195f; // m je Mikrograd Breite
	float dy = (float)(lat2 - lat1) * k;
	float dx = (float)(lon2 - lon1) * k * cos_deg((float)(lat1 + lat2) / 2e6f);
	float d = dx * dx + dy * dy, s = d > 0 ? d : 0;
	// Wurzel mit Newton
	float r = s > 1 ? s / 2 : 1;
	for (int i = 0; i < 20 && r > 0; i++) r = (r + s / r) / 2;
	if (bearing) {
		float b = atan2_deg(dx, dy); // 0 = Nord, 90 = Ost
		if (b < 0) b += 360;
		*bearing = (uint16_t)((int)(b + 0.5f) % 360);
	}
	return s > 0 ? (uint32_t)(r + 0.5f) : 0;
}

const char *dmr_compass(uint16_t deg) {
	static const char *const n[] = {"N", "NO", "O", "SO", "S", "SW", "W", "NW"};
	return n[((deg + 22) % 360) / 45];
}

void dmr_locator(int32_t lat_e6, int32_t lon_e6, char out[7]) {
	int32_t lo = lon_e6 + 180000000, la = lat_e6 + 90000000;
	if (lo < 0) lo = 0;
	if (la < 0) la = 0;
	out[0] = (char)('A' + lo / 20000000);
	out[1] = (char)('A' + la / 10000000);
	out[2] = (char)('0' + (lo % 20000000) / 2000000);
	out[3] = (char)('0' + (la % 10000000) / 1000000);
	out[4] = (char)('a' + (lo % 2000000) / 83334);	// 2° / 24
	out[5] = (char)('a' + (la % 1000000) / 41667);	// 1° / 24
	out[6] = 0;
}

static void gps(struct dmr_call *c, const uint8_t lc[9], uint32_t now) {
	uint64_t v = 0;
	for (int i = 2; i < 9; i++) v = v << 8 | lc[i];
	c->pos_err = (uint8_t)((v >> 49) & 7);
	int32_t lon = sext((uint32_t)((v >> 24) & 0x1FFFFFF), 25), lat = sext((uint32_t)(v & 0xFFFFFF), 24);
	int32_t lon_e6 = (int32_t)((int64_t)lon * 360000000 / 33554432);
	int32_t lat_e6 = (int32_t)((int64_t)lat * 180000000 / 16777216);
	if (c->has_pos && now - c->prev_ms >= 5000) { // Bewegung aus zwei Positionen
		uint16_t brg;
		uint32_t d = dmr_distance_m(c->prev_lat_e6, c->prev_lon_e6, lat_e6, lon_e6, &brg);
		uint32_t dt = now - c->prev_ms;
		c->speed_kmh = (uint16_t)(d * 3600u / dt);
		if (d >= 10) c->course_deg = brg; // unter 10 m: Richtung nicht neu bestimmen
		c->has_motion = 1;
		c->prev_lat_e6 = lat_e6, c->prev_lon_e6 = lon_e6, c->prev_ms = now;
	} else if (!c->has_pos) {
		c->prev_lat_e6 = lat_e6, c->prev_lon_e6 = lon_e6, c->prev_ms = now;
	}
	c->lat_e6 = lat_e6, c->lon_e6 = lon_e6, c->pos_ms = now, c->has_pos = 1;
}

// ───────────── Link Control ─────────────

void dmr_lc(struct dmr_call *c, const uint8_t lc[9], uint32_t now) {
	int flco = lc[0] & 0x3F;
	if (lc[1] != 0 && flco != FLCO_GROUP && flco != FLCO_PRIVATE) return; // nur Standard-Merkmale (FID 0)
	switch (flco) {
	case FLCO_GROUP:
	case FLCO_PRIVATE: {
		uint32_t dst = (uint32_t)lc[3] << 16 | lc[4] << 8 | lc[5], src = (uint32_t)lc[6] << 16 | lc[7] << 8 | lc[8];
		int group = flco == FLCO_GROUP;
		if (!c->active || c->src != src || c->dst != dst || c->group != group) {
			// neuer Ruf: Alias und Position nur behalten, wenn es derselbe Rufer ist
			int same = c->src == src;
			struct dmr_call keep = *c;
			for (unsigned i = 0; i < sizeof *c; i++) ((uint8_t *)c)[i] = 0;
			if (same) {
				c->has_pos = keep.has_pos, c->lat_e6 = keep.lat_e6, c->lon_e6 = keep.lon_e6;
				c->pos_err = keep.pos_err, c->pos_ms = keep.pos_ms, c->has_motion = keep.has_motion;
				c->course_deg = keep.course_deg, c->speed_kmh = keep.speed_kmh;
				c->prev_lat_e6 = keep.prev_lat_e6, c->prev_lon_e6 = keep.prev_lon_e6, c->prev_ms = keep.prev_ms;
				for (int i = 0; i <= DMR_TA_MAX; i++) c->alias[i] = keep.alias[i];
			}
			c->start_ms = now;
		}
		c->active = 1, c->group = group, c->src = src, c->dst = dst, c->last_ms = now;
		break;
	}
	case FLCO_TA_HDR:
	case FLCO_TA_1:
	case FLCO_TA_2:
	case FLCO_TA_3: {
		int k = flco - FLCO_TA_HDR;
		if (k == 0) {
			uint8_t fmt = lc[2] >> 6, len = (lc[2] >> 1) & 0x1F;
			if ((c->ta_have & 1) && (fmt != c->ta_fmt || len != c->ta_len)) c->ta_have = 0; // anderer Alias
			c->ta_fmt = fmt, c->ta_len = len;
		}
		for (int i = 0; i < 7; i++) c->ta_raw[k][i] = lc[2 + i];
		c->ta_have |= (uint8_t)(1u << k);
		if (c->ta_have & 1) ta_decode(c);
		c->last_ms = now;
		break;
	}
	case FLCO_GPS:
		gps(c, lc, now);
		c->last_ms = now;
		break;
	default:
		break;
	}
}

void dmr_call_end(struct dmr_call *c, uint32_t now) {
	c->active = 0;
	c->last_ms = now;
}

// ───────────── Embedded LC ─────────────
// 72 Bit LC + 5 Bit Prüfsumme in einer Matrix 8 Zeilen × 16 Spalten: Zeilen 0 und 1 tragen je 11 LC-Bits,
// Zeilen 2..6 je 10 LC-Bits und in Spalte 10 ein Prüfsummenbit; Spalten 11..15 Hamming-Prüfbits (werden hier nicht
// ausgewertet), Zeile 7 gerade Spaltenparität. Gesendet wird spaltenweise, 32 Bit je Burst.

uint8_t dmr_emb_cs(const uint8_t lc[9]) {
	unsigned s = 0;
	for (int i = 0; i < 9; i++) s += lc[i];
	return (uint8_t)(s % 31);
}

static int lc_bit(const uint8_t lc[9], int i) { return (lc[i >> 3] >> (7 - (i & 7))) & 1; }

static void matrix_fill(const uint8_t lc[9], uint8_t m[8][16]) {
	int k = 0;
	uint8_t cs = dmr_emb_cs(lc);
	for (int r = 0; r < 8; r++)
		for (int col = 0; col < 16; col++) m[r][col] = 0;
	for (int r = 0; r < 7; r++) {
		int n = r < 2 ? 11 : 10;
		for (int col = 0; col < n; col++) m[r][col] = (uint8_t)lc_bit(lc, k++);
		if (r >= 2) m[r][10] = (cs >> (6 - r)) & 1;
	}
}

void dmr_emb_lc_build(const uint8_t lc[9], uint8_t frag[4][4]) {
	uint8_t m[8][16];
	matrix_fill(lc, m);
	for (int col = 0; col < 16; col++) {
		int p = 0;
		for (int r = 0; r < 7; r++) p ^= m[r][col];
		m[7][col] = (uint8_t)p;
	}
	for (int f = 0; f < 4; f++)
		for (int b = 0; b < 4; b++) frag[f][b] = 0;
	for (int i = 0; i < 128; i++) {
		int col = i / 8, r = i % 8;
		if (m[r][col]) frag[i / 32][(i % 32) / 8] |= (uint8_t)(0x80u >> (i % 8));
	}
}

int dmr_emb_lc(const uint8_t frag[4][4], uint8_t lc[9]) {
	uint8_t m[8][16];
	for (int i = 0; i < 128; i++) m[i % 8][i / 8] = (frag[i / 32][(i % 32) / 8] >> (7 - (i % 8))) & 1;
	for (int col = 0; col < 16; col++) { // Spaltenparität
		int p = 0;
		for (int r = 0; r < 8; r++) p ^= m[r][col];
		if (p) return 0;
	}
	int k = 0;
	uint8_t cs = 0;
	for (int i = 0; i < 9; i++) lc[i] = 0;
	for (int r = 0; r < 7; r++) {
		int n = r < 2 ? 11 : 10;
		for (int col = 0; col < n; col++, k++)
			if (m[r][col]) lc[k >> 3] |= (uint8_t)(0x80u >> (k & 7));
		if (r >= 2) cs = (uint8_t)(cs << 1 | m[r][10]);
	}
	return cs == dmr_emb_cs(lc);
}

// ───────────── Bausteine (Tests, Simulator) ─────────────

void dmr_lc_voice(uint8_t lc[9], int group, uint32_t dst, uint32_t src) {
	lc[0] = group ? FLCO_GROUP : FLCO_PRIVATE, lc[1] = 0, lc[2] = 0;
	lc[3] = (uint8_t)(dst >> 16), lc[4] = (uint8_t)(dst >> 8), lc[5] = (uint8_t)dst;
	lc[6] = (uint8_t)(src >> 16), lc[7] = (uint8_t)(src >> 8), lc[8] = (uint8_t)src;
}

void dmr_lc_gps(uint8_t lc[9], int32_t lat_e6, int32_t lon_e6, uint8_t err) {
	int32_t lon = (int32_t)((int64_t)lon_e6 * 33554432 / 360000000), lat = (int32_t)((int64_t)lat_e6 * 16777216 / 180000000);
	uint64_t v = (uint64_t)(err & 7) << 49 | (uint64_t)((uint32_t)lon & 0x1FFFFFF) << 24 | ((uint32_t)lat & 0xFFFFFF);
	lc[0] = FLCO_GPS, lc[1] = 0;
	for (int i = 8; i >= 2; i--) lc[i] = (uint8_t)v, v >>= 8;
}

int dmr_lc_ta(uint8_t lc[4][9], const char *text) {
	int len = 0;
	while (text[len] && len < DMR_TA_MAX) len++;
	uint8_t bits[4 * 56] = {0};
	// 7-Bit-Format: Datenstrom beginnt beim letzten Bit von Byte 2 des Kopfs
	int pos = 7;
	for (int i = 0; i < len; i++)
		for (int b = 6; b >= 0; b--) {
			int p = pos++;
			bits[p] = (uint8_t)((text[i] >> b) & 1);
		}
	int total = 7 + len * 7, n = total <= 56 ? 1 : 1 + (total - 56 + 55) / 56;
	for (int k = 0; k < n; k++) {
		lc[k][0] = (uint8_t)(FLCO_TA_HDR + k), lc[k][1] = 0;
		for (int i = 0; i < 7; i++) {
			uint8_t v = 0;
			for (int b = 0; b < 8; b++) v = (uint8_t)(v << 1 | bits[k * 56 + i * 8 + b]);
			lc[k][2 + i] = v;
		}
	}
	lc[0][2] = (uint8_t)((0u << 6) | ((unsigned)len << 1) | (lc[0][2] & 1)); // Format 0, Länge, erstes Datenbit
	return n;
}
