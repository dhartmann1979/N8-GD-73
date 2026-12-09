// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Kontakt- und Sprechgruppenliste. Block "N8K1" (Little Endian):
//   0  4  Kennung "N8K1"     4  1  Version 1     5  1  reserviert
//   6  2  Anzahl Kontakte    8  2  Anzahl Sprechgruppen   10 2 reserviert
//   12 …  Kontakte je 24 Byte: ID (4), Rufzeichen (8), Name (12), nach ID aufsteigend
//   …     Sprechgruppen je 20 Byte: TG (4), Name (16), nach TG aufsteigend
//   Ende  2  CRC-16/CCITT-FALSE über alles davor
#include "contacts.h"

#define MAX_CT 600
#define MAX_TG 64

static struct contact ct[MAX_CT];
static struct talkgroup tg[MAX_TG];
static int nct, ntg;

uint16_t crc16_ccitt(const uint8_t *p, uint32_t n) {
	uint16_t c = 0xFFFF;
	while (n--) {
		c ^= (uint16_t)(*p++ << 8);
		for (int i = 0; i < 8; i++) c = (uint16_t)(c & 0x8000 ? c << 1 ^ 0x1021 : c << 1);
	}
	return c;
}

static uint32_t rd32(const uint8_t *p) { return (uint32_t)p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }
static uint16_t rd16(const uint8_t *p) { return (uint16_t)(p[0] | p[1] << 8); }
static void text(char *dst, const uint8_t *src, int n) {
	int i;
	for (i = 0; i < n && src[i]; i++) dst[i] = (char)(src[i] < 0x20 || src[i] > 0x7E ? '?' : src[i]);
	dst[i] = 0;
}

void contacts_defaults(void) {
	static const struct talkgroup def[] = {
		{9, "Lokal"}, {91, "Weltweit"}, {92, "Europa"}, {262, "Deutschland"}, {9990, "Echo"},
	};
	nct = 0;
	ntg = (int)(sizeof def / sizeof def[0]);
	for (int i = 0; i < ntg; i++) tg[i] = def[i];
}

// Nur prüfen (Kennung, Längen, CRC, Sortierung), ohne die Listen anzufassen
int contacts_check(const uint8_t *b, uint32_t len) {
	if (len < 14 || b[0] != 'N' || b[1] != '8' || b[2] != 'K' || b[3] != '1' || b[4] != 1) return 0;
	uint32_t n1 = rd16(b + 6), n2 = rd16(b + 8), need = 12 + n1 * 24 + n2 * 20 + 2;
	if (n1 > MAX_CT || n2 > MAX_TG || len < need) return 0;
	if (crc16_ccitt(b, need - 2) != rd16(b + need - 2)) return 0;
	const uint8_t *p = b + 12;
	for (uint32_t i = 1; i < n1; i++)
		if (rd32(p + 24 * i) <= rd32(p + 24 * (i - 1))) return 0;
	p += 24 * n1;
	for (uint32_t i = 1; i < n2; i++)
		if (rd32(p + 20 * i) <= rd32(p + 20 * (i - 1))) return 0;
	return 1;
}

int contacts_load(const uint8_t *b, uint32_t len) {
	if (len < 14 || b[0] != 'N' || b[1] != '8' || b[2] != 'K' || b[3] != '1' || b[4] != 1) return 0;
	uint32_t n1 = rd16(b + 6), n2 = rd16(b + 8), need = 12 + n1 * 24 + n2 * 20 + 2;
	if (n1 > MAX_CT || n2 > MAX_TG || len < need) return 0;
	if (crc16_ccitt(b, need - 2) != rd16(b + need - 2)) return 0;
	const uint8_t *p = b + 12;
	uint32_t last = 0;
	for (uint32_t i = 0; i < n1; i++, p += 24) {
		ct[i].id = rd32(p);
		if (i && ct[i].id <= last) return nct = ntg = 0, 0; // muss sortiert sein
		last = ct[i].id;
		text(ct[i].call, p + 4, CT_CALL);
		text(ct[i].name, p + 12, CT_NAME);
	}
	last = 0;
	for (uint32_t i = 0; i < n2; i++, p += 20) {
		tg[i].id = rd32(p);
		if (i && tg[i].id <= last) return nct = ntg = 0, 0;
		last = tg[i].id;
		text(tg[i].name, p + 4, TG_NAME);
	}
	nct = (int)n1, ntg = (int)n2;
	return 1;
}

int contacts_count(void) { return nct; }
int talkgroups_count(void) { return ntg; }
const struct contact *contact_at(int i) { return i >= 0 && i < nct ? &ct[i] : 0; }
const struct talkgroup *talkgroup_at(int i) { return i >= 0 && i < ntg ? &tg[i] : 0; }

const struct contact *contact_find(uint32_t id) {
	int lo = 0, hi = nct - 1;
	while (lo <= hi) {
		int m = (lo + hi) / 2;
		if (ct[m].id == id) return &ct[m];
		if (ct[m].id < id) lo = m + 1;
		else hi = m - 1;
	}
	return 0;
}

const struct talkgroup *talkgroup_find(uint32_t id) {
	int lo = 0, hi = ntg - 1;
	while (lo <= hi) {
		int m = (lo + hi) / 2;
		if (tg[m].id == id) return &tg[m];
		if (tg[m].id < id) lo = m + 1;
		else hi = m - 1;
	}
	return 0;
}

static void wr32(uint8_t *p, uint32_t v) { p[0] = (uint8_t)v, p[1] = (uint8_t)(v >> 8), p[2] = (uint8_t)(v >> 16), p[3] = (uint8_t)(v >> 24); }

uint32_t contacts_build(uint8_t *o, uint32_t max, const struct contact *c, int nc, const struct talkgroup *t, int nt) {
	uint32_t need = 12 + (uint32_t)nc * 24 + (uint32_t)nt * 20 + 2;
	if (need > max) return 0;
	for (uint32_t i = 0; i < need; i++) o[i] = 0;
	o[0] = 'N', o[1] = '8', o[2] = 'K', o[3] = '1', o[4] = 1;
	o[6] = (uint8_t)nc, o[7] = (uint8_t)(nc >> 8), o[8] = (uint8_t)nt, o[9] = (uint8_t)(nt >> 8);
	uint8_t *p = o + 12;
	for (int i = 0; i < nc; i++, p += 24) {
		wr32(p, c[i].id);
		for (int k = 0; k < CT_CALL && c[i].call[k]; k++) p[4 + k] = (uint8_t)c[i].call[k];
		for (int k = 0; k < CT_NAME && c[i].name[k]; k++) p[12 + k] = (uint8_t)c[i].name[k];
	}
	for (int i = 0; i < nt; i++, p += 20) {
		wr32(p, t[i].id);
		for (int k = 0; k < TG_NAME && t[i].name[k]; k++) p[4 + k] = (uint8_t)t[i].name[k];
	}
	uint16_t crc = crc16_ccitt(o, need - 2);
	p[0] = (uint8_t)crc, p[1] = (uint8_t)(crc >> 8);
	return need;
}
