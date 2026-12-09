// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Codeplug-Abbild "N8CP" bauen, prüfen und übernehmen (docs/spec/codeplug.md). Ohne Hardware, läuft auch im Test.
#include "cp.h"
#include "contacts.h"
#include "ui.h"
#include <stddef.h>

static uint16_t rd16(const uint8_t *p) { return (uint16_t)(p[0] | p[1] << 8); }
static uint32_t rd32(const uint8_t *p) { return (uint32_t)p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }
static void wr16(uint8_t *p, uint32_t v) { p[0] = (uint8_t)v, p[1] = (uint8_t)(v >> 8); }
static void wr32(uint8_t *p, uint32_t v) { wr16(p, v), wr16(p + 2, v >> 16); }
static void zero(uint8_t *p, uint32_t n) {
	while (n--) *p++ = 0;
}
static void put_str(uint8_t *d, const char *s, int n) {
	for (int i = 0; i < n && s[i]; i++) d[i] = (uint8_t)s[i];
}
static void get_str(char *d, const uint8_t *s, int n) {
	int i = 0;
	for (; i < n && s[i]; i++) d[i] = (char)(s[i] < 0x20 || s[i] > 0x7E ? '?' : s[i]);
	d[i] = 0;
}

static uint16_t crc_step(uint16_t c, const uint8_t *p, uint32_t n) {
	while (n--) {
		c ^= (uint16_t)(*p++ << 8);
		for (int i = 0; i < 8; i++) c = (uint16_t)(c & 0x8000 ? c << 1 ^ 0x1021 : c << 1);
	}
	return c;
}

// Über das ganze Abbild, das Prüfsummenfeld (Byte 28/29) zählt als 0
uint16_t cp_crc(const uint8_t *img, uint32_t len) {
	static const uint8_t z[2] = {0, 0};
	uint16_t c = crc_step(0xFFFF, img, 28);
	c = crc_step(c, z, 2);
	return crc_step(c, img + 30, len - 30);
}

uint32_t cp_image_len(const uint8_t *img) {
	if (img[0] != 'N' || img[1] != '8' || img[2] != 'C' || img[3] != 'P' || img[4] != 1) return 0;
	uint32_t n = rd32(img + 8);
	return n >= CP_HDR && n <= CP_MAX ? n : 0;
}

// Gerätezustand ab Byte 78 (docs/spec/einstellungsblock.md), gültig nur mit Marke 0xA5 in Byte 85
static void put_state(uint8_t *b, const struct ui_settings *s) {
	b[78] = (uint8_t)s->volume, b[79] = (uint8_t)s->mic, b[80] = (uint8_t)s->fm_analog;
	b[81] = (uint8_t)s->contrast;
	wr16(b + 82, (uint32_t)s->channel);
	b[84] = (uint8_t)s->pmr_dmr, b[85] = 0xA5;
}

static void get_state(const uint8_t *b, struct ui_settings *s) {
	s->has_state = b[85] == 0xA5;
	s->volume = b[78], s->mic = b[79], s->fm_analog = b[80], s->contrast = b[81];
	s->channel = rd16(b + 82), s->pmr_dmr = b[84];
}

static uint32_t build_settings(uint8_t *b) {
	struct ui_settings s;
	ui_get_settings(&s);
	zero(b, CP_SET_LEN);
	b[0] = 'N', b[1] = '8', b[2] = 'S', b[3] = '1', b[4] = 1;
	b[5] = (uint8_t)((s.freifunk ? 1 : 0) | 4 | 16); // Tastenton, Akku sparen wie Vorgabe im CPS
	b[6] = 0, b[7] = 0;				   // GD-73A, Deutsch
	wr32(b + 8, s.dmr_id);
	put_str(b + 12, s.callsign, 8);
	put_str(b + 20, "N8-GD-73", 16);
	put_str(b + 36, s.line1[0] ? s.line1 : "Die N8schicht", 16);
	put_str(b + 52, s.line2, 16);
	wr16(b + 68, (uint32_t)s.power_mw);
	b[70] = (uint8_t)s.squelch;
	b[71] = 0;
	wr16(b + 72, 180);
	wr16(b + 74, (uint32_t)s.light_s);
	b[76] = 1, b[77] = 1;
	put_state(b, &s);
	wr16(b + 126, crc_step(0xFFFF, b, 126));
	return CP_SET_LEN;
}

static uint32_t build_channels(uint8_t *b, uint32_t room) {
	int n = ui_channel_count();
	if (8u + (uint32_t)n * CP_CH_ENTRY + 2u > room) n = (int)((room - 10u) / CP_CH_ENTRY);
	b[0] = 'N', b[1] = '8', b[2] = 'C', b[3] = '1', b[4] = 1, b[5] = 0;
	wr16(b + 6, (uint32_t)n);
	uint8_t *p = b + 8;
	for (int i = 0; i < n; i++, p += CP_CH_ENTRY) {
		const struct ui_chan *c = ui_channel_at(i);
		zero(p, CP_CH_ENTRY);
		wr32(p, c->hz);
		wr32(p + 4, c->tx ? c->hz : 0);
		put_str(p + 8, c->name, 16);
		p[24] = c->dmr ? 1 : 0;
		p[25] = c->cc, p[26] = c->ts;
		wr16(p + 28, c->power_mw);
		wr16(p + 30, c->ctcss);
		wr32(p + 32, c->tg);
	}
	uint32_t len = (uint32_t)(p - b);
	wr16(p, crc_step(0xFFFF, b, len));
	return len + 2;
}

uint32_t cp_build(uint8_t *img, uint32_t max) {
	if (max < CP_HDR + CP_SET_LEN + 10u) return 0;
	zero(img, CP_HDR);
	img[0] = 'N', img[1] = '8', img[2] = 'C', img[3] = 'P', img[4] = 1;
	wr16(img + 6, CP_HDR);
	uint32_t o = CP_HDR, l = build_settings(img + o);
	wr16(img + 12, o), wr16(img + 14, l);
	o += l;
	l = build_channels(img + o, max - o);
	wr16(img + 16, o), wr16(img + 18, l);
	o += l;
	wr32(img + 8, o);
	wr16(img + 28, cp_crc(img, o));
	return o;
}

static int check_settings(const uint8_t *b, uint32_t len) {
	if (len != CP_SET_LEN || b[0] != 'N' || b[1] != '8' || b[2] != 'S' || b[3] != '1' || b[4] != 1) return 0;
	return crc_step(0xFFFF, b, 126) == rd16(b + 126);
}

static int check_channels(const uint8_t *b, uint32_t len) {
	if (len < 10 || b[0] != 'N' || b[1] != '8' || b[2] != 'C' || b[3] != '1' || b[4] != 1) return 0;
	uint32_t n = rd16(b + 6);
	if (n > UI_CH_MAX || len != 8u + n * CP_CH_ENTRY + 2u) return 0;
	return crc_step(0xFFFF, b, len - 2) == rd16(b + len - 2);
}

// Abschnitt aus dem Kopf; 0 = fehlt, -1 = außerhalb
static int section(const uint8_t *img, uint32_t len, int i, const uint8_t **p, uint32_t *n) {
	uint32_t o = rd16(img + 12 + 4 * i), l = rd16(img + 14 + 4 * i);
	if (!o && !l) return 0;
	if (o < CP_HDR || o + l > len) return -1;
	*p = img + o, *n = l;
	return 1;
}

int cp_check(const uint8_t *img, uint32_t len) {
	if (len < CP_HDR || cp_image_len(img) != len) return CP_E_MAGIC;
	if (rd16(img + 6) != CP_HDR) return CP_E_MAGIC;
	if (cp_crc(img, len) != rd16(img + 28)) return CP_E_CRC;
	const uint8_t *p;
	uint32_t n;
	int r = section(img, len, 0, &p, &n);
	if (r < 0) return CP_E_LEN;
	if (r && !check_settings(p, n)) return CP_E_SETTINGS;
	if ((r = section(img, len, 1, &p, &n)) < 0) return CP_E_LEN;
	if (r && !check_channels(p, n)) return CP_E_CHANNELS;
	if ((r = section(img, len, 2, &p, &n)) < 0) return CP_E_LEN;
	if (r && !contacts_check(p, n)) return CP_E_CONTACTS;
	return CP_OK;
}

int cp_apply(const uint8_t *img, uint32_t len) {
	int e = cp_check(img, len);
	if (e) return e;
	const uint8_t *p;
	uint32_t n;
	if (section(img, len, 0, &p, &n) > 0) {
		struct ui_settings s;
		s.freifunk = p[5] & 1;
		s.dmr_id = rd32(p + 8);
		get_str(s.callsign, p + 12, 8);
		get_str(s.line1, p + 36, 16);
		get_str(s.line2, p + 52, 16);
		s.power_mw = rd16(p + 68);
		s.squelch = p[70];
		s.light_s = rd16(p + 74);
		get_state(p, &s);
		ui_apply_settings(&s);
	}
	if (section(img, len, 1, &p, &n) > 0) {
		static struct ui_chan ch[UI_CH_MAX];
		int cnt = rd16(p + 6);
		const uint8_t *q = p + 8;
		for (int i = 0; i < cnt; i++, q += CP_CH_ENTRY) {
			uint32_t rx = rd32(q), tx = rd32(q + 4);
			ch[i].hz = rx;
			get_str(ch[i].name, q + 8, 16);
			ch[i].tx = tx != 0 && tx == rx; // nur Simplex sendet (Relaiskanäle: nur hören)
			ch[i].dmr = q[24] & 1;
			ch[i].cc = q[25] & 15;
			ch[i].ts = q[26] <= 2 ? q[26] : 0;
			ch[i].tg = rd32(q + 32);
			ch[i].power_mw = rd16(q + 28);
			uint16_t ct = rd16(q + 30);
			ch[i].ctcss = ct >= 600 && ct <= 2600 ? ct : 0; // 60,0 ... 260,0 Hz
		}
		ui_set_channels(ch, cnt); // 0 Kanäle: eingebaute Liste
	}
	if (section(img, len, 2, &p, &n) > 0) contacts_load(p, n);
	else contacts_defaults();
	return CP_OK;
}

// Aktuellen Zustand (Menü, Tasten) in den Einstellungsblock des Abbilds schreiben; alle anderen Felder (vom CPS)
// bleiben. 1 = geändert, 0 = nichts zu tun, -1 = kein Einstellungsblock im Abbild.
int cp_patch_settings(uint8_t *img, uint32_t len) {
	const uint8_t *cp;
	uint32_t n;
	if (cp_check(img, len) || section(img, len, 0, &cp, &n) <= 0) return -1;
	uint8_t *b = (uint8_t *)(uintptr_t)cp, old[CP_SET_LEN];
	for (uint32_t i = 0; i < CP_SET_LEN; i++) old[i] = b[i];
	struct ui_settings s;
	ui_get_settings(&s);
	b[5] = (uint8_t)((b[5] & ~1u) | (s.freifunk ? 1u : 0u));
	wr32(b + 8, s.dmr_id);
	wr16(b + 68, (uint32_t)s.power_mw);
	b[70] = (uint8_t)s.squelch;
	wr16(b + 74, (uint32_t)s.light_s);
	put_state(b, &s);
	wr16(b + 126, crc_step(0xFFFF, b, 126));
	int same = 1;
	for (uint32_t i = 0; i < CP_SET_LEN; i++)
		if (old[i] != b[i]) same = 0;
	if (same) return 0;
	wr16(img + 28, cp_crc(img, len));
	return 1;
}
