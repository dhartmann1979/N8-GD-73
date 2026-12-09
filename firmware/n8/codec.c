// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Codec-Slot laden und anschließen (docs/codec.md). Alles hier sind eigene Angaben: wo der Codec in v1.06 liegt,
// welche Stellen beim Verschieben angepasst werden und welche Dienste er von uns braucht.
//
// Ablauf:
//  1. Slot hinter dem eigenen Abbild suchen (nächste 4-KB-Grenze), Kopf und CRC-32 prüfen.
//  2. Code nach CODEC_RAM kopieren (in v1.06 lag er bei CODEC_ORIG), Tabellen an ihre feste Adresse im
//     Modem-SRAM (CODEC_DATA).
//  3. Anpassen: drei absolute Codezeiger um den Versatz verschieben, drei Verweise auf zwei Merker der
//     Echtheitsprüfung nach CODEC_GLOB umlegen, zehn Aufrufe nach außen auf unsere Dienste umbiegen
//     (I2C lesen/schreiben, Pause, Zufallszahl).
#include "codec.h"
#include "board.h"
#include "hw.h"
#include "si2c.h"

#define CODEC_ORIG 0x00016EB0u // Lage des Codec-Kerns in v1.06 (RAM)
#define CODEC_RAM 0x00010000u  // bei uns: Anfang des SRAM, unsere Firmware beginnt erst bei 0x24000
#define CODEC_LEN 81040u
#define CODEC_DATA 0x180011B0u // Tabellen im Modem-SRAM, feste Adresse wie in v1.06
#define CODEC_DATA_LEN 11492u
#define CODEC_CRC 0x8774E876u // CRC-32 des Code-Teils der v1.06
#define CODEC_DATA_CRC 0x9BBE3FD0u
#define GLOB_ORIG 0x00032480u // zwei Merker der Echtheitsprüfung lagen in v1.06 hier ...
#define CODEC_GLOB 0x00057F00u // ... bei uns am Ende des SRAM (Bereich 0x50000-0x58000 gehört dem Codec)

struct slot_head {
	char magic[8]; // "N8CODEC1"
	uint32_t code_len, data_len, code_crc, data_crc, code_orig, data_addr;
};

extern const uint8_t __image_end[]; // Ende unseres Abbilds im Flash (n8.ld)

static enum codec_status status = CODEC_MISSING;

uint32_t codec_slot_addr(void) { return ((uint32_t)(uintptr_t)__image_end + 0xFFFu) & ~0xFFFu; }
enum codec_status codec_status(void) { return status; }

static uint32_t crc32(const uint8_t *p, uint32_t n) {
	uint32_t c = 0xFFFFFFFFu;
	while (n--) {
		c ^= *p++;
		for (int k = 0; k < 8; k++) c = (c >> 1) ^ (0xEDB88320u & -(c & 1u));
		if ((n & 0x3FFFu) == 0) wdt_feed();
	}
	return ~c;
}

// ───────── Dienste für den Codec ─────────

static const struct si2c chip = {5, 6}; // SCL A5, SDA A6 (in v1.06: Bus 0 des Software-I2C)
static uint8_t chip_acked;

static void wait_us(uint32_t us) { delay(40u * us); }

// Lesen: Start, Adresse, Register, Stopp, Start, Adresse | 1, n Byte, Stopp. Rückgabe immer 0 wie in v1.06,
// ob der Chip antwortet, merkt sich chip_acked.
static int hook_i2c_read(uint32_t dev, uint32_t reg, uint8_t *buf, uint32_t n) {
	si2c_start(&chip);
	int ack = si2c_write(&chip, (uint8_t)dev);
	if (ack) chip_acked = 1;
	if (ack && si2c_write(&chip, (uint8_t)reg)) {
		si2c_stop(&chip);
		wait_us(5);
		si2c_start(&chip);
		if (si2c_write(&chip, (uint8_t)(dev | 1u)))
			for (uint32_t i = 0; i < n; i++) buf[i] = si2c_read(&chip, i + 1 < n);
	}
	si2c_stop(&chip);
	return 0;
}

static int hook_i2c_write(uint32_t dev, uint32_t reg, const uint8_t *buf, uint32_t n) {
	si2c_start(&chip);
	int ack = si2c_write(&chip, (uint8_t)dev);
	if (ack) chip_acked = 1;
	if (ack && si2c_write(&chip, (uint8_t)reg))
		for (uint32_t i = 0; i < n; i++)
			if (!si2c_write(&chip, buf[i])) break;
	si2c_stop(&chip);
	return 0;
}

static void hook_delay_ms(uint32_t n) {
	while (n--) {
		wait_us(1000);
		wdt_feed();
	}
}

static uint32_t rnd;
static uint32_t hook_rand(void) {
	if (!rnd) rnd = TIMER1_VAL ^ millis() ^ 0x4E38u;
	rnd ^= rnd << 13; // xorshift32
	rnd ^= rnd >> 17;
	rnd ^= rnd << 5;
	return rnd;
}

// ───────── Anschlussstellen (Versatz im Codec, Ziel in v1.06) ─────────

enum { H_READ, H_WRITE, H_DELAY, H_RAND };
static const struct {
	uint16_t off;
	uint8_t hook;
	uint32_t orig_target;
} calls[] = {
	{0x020, H_WRITE, 0x16070}, {0x030, H_READ, 0x16010}, {0x050, H_WRITE, 0x16070}, {0x060, H_READ, 0x16010},
	{0x0A0, H_RAND, 0x15BB8},  {0x0B8, H_RAND, 0x15BB8}, {0x0D6, H_READ, 0x16010},  {0x0F2, H_WRITE, 0x16070},
	{0x0FC, H_DELAY, 0x15B84}, {0x10A, H_READ, 0x16010},
};
static const struct {
	uint16_t off;
	uint32_t orig;
} code_ptrs[] = {{0x2840, 0x1A644}, {0x2844, 0x21FB8}, {0x3F60, 0x26510}},
  glob_ptrs[] = {{0x0178, 0x3248C}, {0x03AC, 0x32490}, {0x0C54, 0x32490}};

static uint32_t hook_addr(int h) {
	switch (h) {
	case H_READ: return (uint32_t)(uintptr_t)hook_i2c_read;
	case H_WRITE: return (uint32_t)(uintptr_t)hook_i2c_write;
	case H_DELAY: return (uint32_t)(uintptr_t)hook_delay_ms;
	default: return (uint32_t)(uintptr_t)hook_rand;
	}
}

// 32-Bit-bsr: 0xE0000000 | ((Ziel - PC) >> 1) & 0x3FFFFFF, im Speicher oberes Halbwort zuerst
static uint32_t bsr(uint32_t pc, uint32_t to) { return 0xE0000000u | (((to - pc) >> 1) & 0x03FFFFFFu); }
static uint32_t get_insn(uint32_t a) {
	volatile uint16_t *h = (volatile uint16_t *)(uintptr_t)a;
	return (uint32_t)h[0] << 16 | h[1];
}
static void put_insn(uint32_t a, uint32_t v) {
	volatile uint16_t *h = (volatile uint16_t *)(uintptr_t)a;
	h[0] = (uint16_t)(v >> 16);
	h[1] = (uint16_t)v;
}

// Fehlersuche bei FALSCH: Die App hängt hinter die Tabellen eine Liste mit der CRC-32 jedes 1-KB-Blocks des
// Nutzteils (Code + Tabellen, je auf 4 Byte aufgefüllt): "N8BLK1", Anzahl (16 Bit), dann die Werte. Damit zeigt
// der CODEC-TEST, ab welchem Block der Flash anders aussieht (einzelner Fehler oder Verschiebung ab dort).
static struct codec_diag diag;
const struct codec_diag *codec_diag(void) { return &diag; }

static void blocks_check(const uint8_t *payload) {
	uint32_t len = ((CODEC_LEN + 3u) & ~3u) + ((CODEC_DATA_LEN + 3u) & ~3u);
	const uint8_t *t = payload + len;
	static const char m[6] = {'N', '8', 'B', 'L', 'K', '1'};
	for (int i = 0; i < 6; i++)
		if (t[i] != m[i]) return;
	uint32_t n = (uint32_t)t[6] | (uint32_t)t[7] << 8;
	if (n != (len + 1023u) / 1024u) return;
	diag.blocks = (int)n;
	const uint8_t *c = t + 8;
	for (uint32_t b = 0; b < n; b++) {
		uint32_t want = (uint32_t)c[4 * b] | (uint32_t)c[4 * b + 1] << 8 | (uint32_t)c[4 * b + 2] << 16 |
				(uint32_t)c[4 * b + 3] << 24;
		uint32_t sz = b + 1 < n ? 1024u : len - 1024u * b;
		if (crc32(payload + 1024u * b, sz) != want) {
			if (!diag.bad) diag.first_bad = (int)b + 1;
			diag.bad++;
		}
	}
}

enum codec_status codec_load(void) {
	const struct slot_head *h = (const struct slot_head *)(uintptr_t)codec_slot_addr();
	static const char magic[8] = {'N', '8', 'C', 'O', 'D', 'E', 'C', '1'};
	for (int i = 0; i < 8; i++)
		if (h->magic[i] != magic[i]) return status = CODEC_MISSING;
	diag = (struct codec_diag){0};
	if (h->code_len != CODEC_LEN || h->data_len != CODEC_DATA_LEN || h->code_crc != CODEC_CRC ||
	    h->data_crc != CODEC_DATA_CRC || h->code_orig != CODEC_ORIG || h->data_addr != CODEC_DATA) {
		diag.reason = 1;
		return status = CODEC_BAD;
	}
	const uint8_t *code = (const uint8_t *)(h + 1), *data = code + CODEC_LEN;
	diag.code_crc = crc32(code, CODEC_LEN);
	diag.data_crc = crc32(data, CODEC_DATA_LEN);
	if (diag.code_crc != CODEC_CRC || diag.data_crc != CODEC_DATA_CRC) {
		diag.reason = diag.code_crc != CODEC_CRC ? 2 : 3;
		blocks_check(code);
		return status = CODEC_BAD;
	}

	volatile uint32_t *dst = (volatile uint32_t *)(uintptr_t)CODEC_RAM;
	const uint32_t *src = (const uint32_t *)code;
	for (uint32_t i = 0; i < (CODEC_LEN + 3u) / 4u; i++) dst[i] = src[i];
	dst = (volatile uint32_t *)(uintptr_t)CODEC_DATA;
	src = (const uint32_t *)data;
	for (uint32_t i = 0; i < (CODEC_DATA_LEN + 3u) / 4u; i++) dst[i] = src[i];

	for (unsigned i = 0; i < sizeof calls / sizeof calls[0]; i++) {
		uint32_t a = CODEC_RAM + calls[i].off;
		if (get_insn(a) != bsr(CODEC_ORIG + calls[i].off, calls[i].orig_target)) return status = CODEC_PATCH;
	}
	for (unsigned i = 0; i < 3; i++) {
		volatile uint32_t *c = (volatile uint32_t *)(uintptr_t)(CODEC_RAM + code_ptrs[i].off);
		volatile uint32_t *g = (volatile uint32_t *)(uintptr_t)(CODEC_RAM + glob_ptrs[i].off);
		if (*c != code_ptrs[i].orig || *g != glob_ptrs[i].orig) return status = CODEC_PATCH;
	}
	for (unsigned i = 0; i < sizeof calls / sizeof calls[0]; i++) {
		uint32_t a = CODEC_RAM + calls[i].off;
		put_insn(a, bsr(a, hook_addr(calls[i].hook)));
	}
	for (unsigned i = 0; i < 3; i++) {
		volatile uint32_t *c = (volatile uint32_t *)(uintptr_t)(CODEC_RAM + code_ptrs[i].off);
		volatile uint32_t *g = (volatile uint32_t *)(uintptr_t)(CODEC_RAM + glob_ptrs[i].off);
		*c = code_ptrs[i].orig - CODEC_ORIG + CODEC_RAM;
		*g = glob_ptrs[i].orig - GLOB_ORIG + CODEC_GLOB;
	}
	volatile uint8_t *glob = (volatile uint8_t *)(uintptr_t)CODEC_GLOB;
	for (int i = 0; i < 0x20; i++) glob[i] = 0;
	si2c_init(&chip);
	return status = CODEC_READY;
}

// Die Echtheitsprüfung ist der erste Eintrag des Codec-Kerns (Versatz 0), ohne Argumente.
typedef uint32_t (*auth_fn)(void);

void codec_auth_run(struct codec_auth *r) {
	*r = (struct codec_auth){0};
	if (status != CODEC_READY) return;
	auth_fn auth = (auth_fn)(uintptr_t)CODEC_RAM;
	chip_acked = 0;
	uint32_t t0 = millis();
	while (r->runs < 3) {
		uint32_t v = auth();
		r->ret[r->runs++] = v;
		time_poll();
		if (v == 0) break; // wie v1.06: bei 0 hört der Aufrufer auf
	}
	time_poll();
	r->ms = millis() - t0;
	volatile uint8_t *glob = (volatile uint8_t *)(uintptr_t)CODEC_GLOB;
	r->flag = glob[0x0C];
	r->key = (uint32_t)glob[0x10] | (uint32_t)glob[0x11] << 8 | (uint32_t)glob[0x12] << 16 | (uint32_t)glob[0x13] << 24;
	r->chip_ack = chip_acked;
}

// ───────── Sprache dekodieren (Ablauf wie die Decoder-Aufgabe der v1.06, eigene Umsetzung) ─────────
//
// Arbeitsbereich und Felder liegen an denselben Adressen wie in v1.06 (0x50000-0x57FFF gehört dem Codec), die
// Funktionen des Kerns um den Versatz CODEC_RAM - CODEC_ORIG verschoben. Je 20-ms-Rahmen (9 Byte = 72 Bit):
// Bits auspacken, Fehlerkorrektur, Parameter, Zustand fortschreiben, dann zweimal 80 Samples Synthese.

#define K(a) ((uintptr_t)(a) - CODEC_ORIG + CODEC_RAM)
#define ST 0x00051C44u	      // Decoder-Zustand
#define ST_FEC 0x00052C14u    // Zustand der Fehlerkorrektur
#define ST_PAR 0x00052C5Cu    // Parameterblöcke (3 × 52 Byte)
#define ST_BITS 0x00052F98u   // ausgepackte Bits (je Bit ein 16-Bit-Wort)
#define ST_KEY 0x00053028u    // 49 Schlüsselbits (Sprachverschleierung, bei uns 0)
#define ST_RING 0x00052DB2u   // 160 Samples Ausgabe
#define H16(a) (*(volatile int16_t *)(uintptr_t)(a))

typedef void (*fn_init2)(uint32_t, int);
typedef void (*fn_gain)(uint32_t, int, int);
typedef int (*fn_fec)(uint32_t bits, int mode, uint32_t out, int one, int flags, uint32_t fec);
typedef void (*fn_par)(uint32_t par, uint32_t fec);
typedef void (*fn_step)(uint32_t st, uint32_t par);
typedef void (*fn_synth)(uint32_t out, int n, uint32_t bits, int gain, int flags, int half, uint32_t st);

static int dec_ready;

// ───────── Sprache kodieren (Ablauf wie die Encoder-Aufgabe der v1.06, nachgesehen 09.12., eigene Umsetzung) ─────
//
// Zustand ab 0x50268 (Felder wie v1.06), Eingabering 0x519BC (160 Samples), Bits 0x51B00 (je Bit ein 16-Bit-Wort),
// Schlüssel 0x51B90 (49 Bits, bei uns 0), Zustand der Fehlerkorrektur 0x51948. Je 20 ms zwei Analyseschritte zu 80
// Samples: der erste nur Analyse, der zweite liefert 49 Bits; dann Verschleierung (XOR), Fehlerschutz auf 72 Bits.
#define EN 0x00050268u
#define EN_RING 0x000519BCu
#define EN_BITS 0x00051B00u
#define EN_KEY 0x00051B90u
#define EN_FEC 0x00051948u
typedef void (*fn_einit)(uint32_t, int, int);
typedef void (*fn_eparm)(uint32_t, int, int);
typedef int (*fn_anal)(uint32_t bits, int a, uint32_t in, int n, int gain, int last, int b, uint32_t st);
typedef void (*fn_efec)(uint32_t in, uint32_t out, int mode, uint32_t fec);

static int enc_ready;
static void enc_init(void) {
	static const struct {
		uint16_t off;
		int16_t v;
	} f[] = {{0x172C, 6208}, {0x1740, -22}, {0x1742, 20},	{0x1744, -10},	{0x1746, -40}, {0x1748, 16384},
		 {0x174A, 3276}, {0x174C, 3276}, {0x174E, 1310}, {0x1750, 10},	{0x1752, 20},  {0x173C, 128},
		 {0x173E, -20},	 {0x173A, 8192}};
	for (unsigned i = 0; i < sizeof f / sizeof f[0]; i++) H16(EN + f[i].off) = f[i].v;
	((fn_einit)K(0x17F44u))(EN, 1, 1);
	((fn_init2)K(0x19814u))(EN_FEC, 1);
	((fn_eparm)K(0x17E70u))(EN, H16(EN + 0x173C), H16(EN + 0x173E));
	*(volatile uint8_t *)(uintptr_t)(EN + 5930u) = 0;
	H16(EN + 0x1732) = 0, H16(EN + 0x1734) = 0, H16(EN + 0x1736) = 0, H16(EN + 0x1738) = 0;
	H16(EN + 0x1896) = 0, H16(EN + 0x1894) = 0;
	enc_ready = 1;
}

int codec_enc_ready(void) { return dec_ready && enc_ready; }

// 160 Samples (8 kHz) -> ein Rahmen (9 Byte, 72 Bit, höchstwertiges Bit zuerst)
int codec_enc_frame(const int16_t *in160, uint8_t *out9) {
	if (!codec_enc_ready()) return -1;
	for (int half = 0; half < 2; half++) {
		uint32_t idx = (uint16_t)H16(EN + 0x1896) % 160u;
		for (int i = 0; i < 80; i++) H16(EN_RING + 2u * (idx + (uint32_t)i)) = in160[80 * half + i];
		if (half == 0) H16(EN + 0x172E) = H16(EN + 0x172C);
		int r = ((fn_anal)K(0x17DD8u))(EN_BITS, H16(EN + 0x1736), EN_RING + 2u * idx, 80, H16(EN + 0x172E), half,
					       H16(EN + 0x173A), EN);
		if (half) H16(EN + 0x1730) = (int16_t)r;
		H16(EN + 0x1896) = (int16_t)((idx + 80u) % 160u);
		H16(EN + 0x1732) = (int16_t)(half ? 0 : 1);
	}
	for (int i = 0; i < 49; i++) H16(EN_BITS + 2u * (uint32_t)i) ^= H16(EN_KEY + 2u * (uint32_t)i);
	((fn_efec)K(0x1987Cu))(EN_BITS, EN_BITS, H16(EN + 0x1738), EN_FEC);
	for (int i = 0; i < 9; i++) out9[i] = 0;
	for (int i = 0; i < 72; i++)
		if (H16(EN_BITS + 2u * (uint32_t)i) & 1) out9[i >> 3] |= (uint8_t)(0x80u >> (i & 7));
	wdt_feed();
	return 0;
}

int codec_dec_init(void) {
	dec_ready = 0;
	if (status != CODEC_READY) return 0;
	volatile uint32_t *w = (volatile uint32_t *)(uintptr_t)0x50000u;
	for (uint32_t i = 0; i < (0x57F00u - 0x50000u) / 4u; i++) w[i] = 0; // wie BSS in v1.06
	H16(ST + 0x1152) = 0;
	H16(ST + 0x116A) = 128;
	H16(ST + 0x116C) = -20;
	((fn_init2)K(0x17C2Cu))(ST, 1);
	((fn_init2)K(0x19814u))(ST_FEC, 1);
	((fn_synth)K(0x17B44u))(0x00052EF2u, 80, ST_BITS, 0, 8, 0, ST);
	((fn_gain)K(0x17BE8u))(ST, 128, -20);
	enc_init();
	dec_ready = 1;
	return 1;
}

int codec_dec_ready(void) { return dec_ready; }

// Ein Rahmen (9 Byte, sub = 0..2 im Burst) -> 160 Samples (8 kHz, 16 Bit). Rückgabe: Fehlerzahl der Fehlerkorrektur, -1 ohne Codec.
int codec_dec_frame(const uint8_t *in9, int sub, int16_t *out160) {
	if (!dec_ready) return -1;
	uint32_t par = ST_PAR + 52u * (uint32_t)(sub % 3); // Block je Rahmen im Burst (v1.06: 3 Blöcke je Puffer)
	for (int i = 0; i < 72; i++) H16(ST_BITS + 2u * (uint32_t)i) = (int16_t)((in9[i >> 3] >> (7 - (i & 7))) & 1);
	H16(ST + 0x1154) = H16(ST + 0x1152);
	int flags = (uint16_t)H16(ST + 0x1154);
	int err = ((fn_fec)K(0x191FCu))(ST_BITS, H16(ST + 0x1168), ST_BITS, 1, flags, ST_FEC) & 0xFFFF;
	((fn_par)K(0x197E4u))(par, ST_FEC);
	((fn_step)K(0x17B0Cu))(ST, par);
	H16(ST + 0x1474) = H16(par + 0x20);
	H16(ST + 0x1476) = H16(par + 0x30);
	for (int i = 0; i < 49; i++) H16(ST_BITS + 2u * (uint32_t)i) ^= H16(ST_KEY + 2u * (uint32_t)i);
	int gain = H16(ST + 0x1166), fl = (int)(uint16_t)(flags | err);
	((fn_synth)K(0x17B44u))(ST_RING, 80, ST_BITS, gain, (int16_t)fl, 0, ST);
	((fn_synth)K(0x17B44u))(ST_RING + 160u, 80, ST_BITS, gain, (int16_t)fl, 1, ST);
	for (int i = 0; i < 160; i++) out160[i] = H16(ST_RING + 2u * (uint32_t)i);
	wdt_feed();
	return err;
}
