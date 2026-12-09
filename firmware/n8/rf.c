// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Eigener AT1846S-Treiber. Was wir in der Originalfirmware nachgesehen haben, steht in docs/at1846s.md: Anschluss,
// Einschaltfolge, Frequenzformel (Hz / 62,5 in die Register 0x29/0x2A), Empfang (0x30 = 0x40A6), RSSI (0x1B Bits
// 15:8) und die Umschaltung des Antennenwegs (Empfang: B2 = 0, B3 = 0, B4 = 1).
#include "rf.h"
#include "board.h"
#include "hw.h"
#include "si2c.h"

#define ADDR 0xE2u

static const struct si2c bus = {7, 8}; // SCL A7, SDA A8

static int present;
static void wr(uint8_t reg, uint16_t v);
void rf_write(uint8_t reg, uint16_t v) {
	if (present) wr(reg, v);
}

static void wr(uint8_t reg, uint16_t v) {
	si2c_start(&bus);
	si2c_write(&bus, ADDR);
	si2c_write(&bus, reg);
	si2c_write(&bus, (uint8_t)(v >> 8));
	si2c_write(&bus, (uint8_t)v);
	si2c_stop(&bus);
}

static int rd(uint8_t reg) {
	si2c_start(&bus);
	if (!si2c_write(&bus, ADDR)) {
		si2c_stop(&bus);
		return -1;
	}
	si2c_write(&bus, reg);
	si2c_release(&bus);
	si2c_start(&bus);
	si2c_write(&bus, ADDR | 1u);
	uint8_t hi = si2c_read(&bus, 1), lo = si2c_read(&bus, 0);
	si2c_stop(&bus);
	return hi << 8 | lo;
}

static void ms(uint32_t n) { delay(40000u * n); } // etwa 1 ms je 40.000 Durchläufe bei 168 MHz

static uint16_t chip_id;
static int muted = 1;
static uint32_t tx_on_hz;
static int dmr_mode; // 1 = AT1846S für DMR eingestellt (Filter aus, AGC wie Original)
static uint16_t tx_dac;

// Einschaltfolge wie die Originalfirmware (Werte: docs/at1846s.md)
static const uint8_t init_reg[] = {0x04, 0x0A, 0x1F, 0x31, 0x33, 0x34, 0x41, 0x42, 0x43, 0x44, 0x3A, 0x59, 0x47,
				   0x4F, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x5A, 0x63};
static const uint16_t init_val[] = {0x0FD0, 0x4C20, 0x1001, 0x0031, 0x44A5, 0x2B8B, 0x470F, 0x1036, 0x00BB, 0x07F7,
				    0x00C3, 0x0B90, 0x7F2F, 0x2C62, 0x0094, 0x2A18, 0x0081, 0x0B02, 0x1C00, 0x8405,
				    0x0ADD, 0x3FFF};
// Satz für 12,5 kHz (Tabellenzeile 0 der Originalfirmware), auch beim Frequenzwechsel geschrieben
static const uint8_t band_reg[] = {0x15, 0x32, 0x3A, 0x3C, 0x3F, 0x48, 0x60, 0x62, 0x65, 0x66, 0x7F, 0x06,
				   0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x12, 0x7F};
static const uint16_t band_val[] = {0x1100, 0x4495, 0x00C3, 0x0407, 0x28D0, 0x27CD, 0x1BB7, 0x1425,
				    0x2494, 0xEB2E, 0x0001, 0x0014, 0x020C, 0x0214, 0x030C, 0x0314,
				    0x0324, 0x0344, 0x1344, 0x1B44, 0x3F44, 0xE0EB, 0x0000};

static void path_rx(void) {
	PINMUX_038 |= PATH_MUX; // B2..B4 als GPIO (wie die Originalfirmware beim Start)
	pin_out(GPIO_B, 2, 0);	// B2: Sendeweg aus
	pin_out(GPIO_B, 3, 0);	// B3: Sendeweg aus
	pin_out(GPIO_B, 4, 1);	// B4: Empfangsweg an
}

// Register 0x05 hängt von der Frequenz ab: an Vielfachen von 11,375 MHz (409,5 ... 511,875 MHz) schaltet die
// Originalfirmware um, sonst 0x8763.
static uint16_t reg05(uint32_t hz) {
	if (hz == 455000000u || hz == 511875000u) return 0x8643;
	if (hz >= 409500000u && hz <= 511875000u && (hz - 409500000u) % 11375000u == 0) return 0x8543;
	return 0x8763;
}

static void tune(uint32_t hz) {
	uint32_t f = (hz * 2u / 125u) & 0x3FFFFFFFu; // Hz / 62,5 (hz * 2 passt bis 2,1 GHz in 32 Bit)
	wr(0x05, reg05(hz));
	wr(0x29, (uint16_t)(f >> 16));
	wr(0x2A, (uint16_t)f);
}

static void dac_init(void) {
	PINMUX_03C &= ~((1u << 28) | (1u << 29));
	REG(DAC + 0x04) = 1;
	REG(DAC + 0x08) = 0;
	DAC_PA = 0;
	REG(DAC + 0x10) = 0;
	REG(DAC + 0x00) = 1;
	REG(DAC + 0x10) = 1950;
}

int rf_init(void) {
	dac_init(); // Leistungs-DAC auf 0
	path_rx();  // zuerst: Sendeweg sicher aus
	si2c_init(&bus);
	ms(1);
	int id = rd(0x00);
	chip_id = id < 0 ? 0 : (uint16_t)id;
	present = id >= 0 && id != 0xFFFF;
	if (!present) return 0;
	wr(0x30, 0x0001); // Soft-Reset
	ms(60);
	wr(0x30, 0x0004);
	for (unsigned i = 0; i < sizeof init_reg; i++) wr(init_reg[i], init_val[i]);
	wr(0x30, 0x40A4);
	ms(100);
	wr(0x30, 0x40A6);
	ms(100);
	wr(0x30, 0x4006);
	ms(100);
	wr(0x40, 0x0031);
	wr(0x33, 0x45F5);
	for (unsigned i = 0; i < sizeof band_reg; i++) wr(band_reg[i], band_val[i]);
	return 1;
}

uint16_t rf_id(void) { return chip_id; }

static uint16_t rx_word(void) { return muted ? 0x4026 : 0x40A6; } // Bit 5 Empfang, Bit 7 NF frei

void rf_rx(uint32_t hz) {
	if (!present || tx_on_hz) return;
	path_rx();
	tune(hz);
	wr(0x30, 0x4006);
	for (unsigned i = 0; i < sizeof band_reg; i++) wr(band_reg[i], band_val[i]);
	// DMR wie die Originalfirmware beim Wechsel auf einen DMR-Kanal: 41=470F, 44=0AD1, 58=BCFD (alle NF-Filter
	// aus), 33=45F5, 3A=00C9. FM: 58=8405, 33=44A5 (Werte der Einschaltfolge), 3A bleibt aus der Bandtabelle.
	wr(0x41, 0x470F);
	if (dmr_mode) {
		wr(0x44, 0x0AD1);
		wr(0x58, 0xBCFD);
		wr(0x33, 0x45F5);
		wr(0x3A, 0x00C9);
		wr(0x4E, 0x20C2); // wie das Original beim Wechsel auf DMR
	} else {
		// FM wie das Original beim Kanalwechsel: 58=8405, 33=44A5, 44=0AD1 (Lautstärke setzt audio danach neu),
		// 3A=40C3 (Bit 14 zusätzlich zur Bandtabelle)
		wr(0x58, 0x8405);
		wr(0x33, 0x44A5);
		wr(0x44, 0x0AD1);
		wr(0x3A, 0x40C3);
		// Danach richtet das Original (nachgesehen 09.12.) bei jedem FM-Empfang noch die Subton-Auswertung ein; für
		// Kanäle ohne Subton: 0x4A = 0x3480, 0x4D = 5500, 0x3A = 0x40C9, 0x4E = 0x2602, 0x58 = 0x8404, 0x5B = 0x1314,
		// dann 0x58 Bit 3 löschen. Bis 1.5.0 fehlte das, und bei FM kam kein Ton (Vermutung: mit 0x3A = 0x40C3
		// gibt der AT1846S die NF nur bei erkanntem Subton frei).
		wr(0x4A, 0x3480);
		wr(0x4D, 5500);
		wr(0x3A, 0x40C9);
		wr(0x4E, 0x2602);
		wr(0x58, 0x8404);
		wr(0x5B, 0x1314);
		int v58 = rd(0x58);
		wr(0x58, (uint16_t)((v58 < 0 ? 0x8404 : v58) & ~0x0008));
	}
	ms(2);
	// Empfang an mit NF aus, wie das Original bei jedem Kanalwechsel (FM und DMR); die NF gibt erst die Rauschsperre
	// frei (rf_mute). Bis 1.4.2 blieb die NF beim Wechsel offen, daher das Rauschen beim Kanalwechsel.
	muted = 1;
	wr(0x30, 0x4026);
}

void rf_dmr(int on) { dmr_mode = on; }

void rf_mute(int m) {
	muted = m;
	if (present && !tx_on_hz && !dmr_mode) wr(0x30, rx_word());
}

// Leistungsrampe wie das Original: weich hoch und runter (Kosinusform, 32 Schritte, zusammen etwa 2 ms)
static const uint16_t ramp[33] = {0,    5,    20,   44,   78,   120,  171,  229,  293,  363,  438,
				  517,  599,  682,  767,  852,  936,  1018, 1098, 1173, 1244, 1310,
				  1370, 1424, 1470, 1510, 1542, 1567, 1584, 1594, 1599, 1600, 1600};

static void pa_ramp(uint16_t target, int up) {
	for (int i = 0; i <= 32; i++) {
		uint32_t k = ramp[up ? i : 32 - i];
		DAC_PA = (uint16_t)((target * k + 800u) / 1600u);
		delay(2500); // etwa 60 µs
	}
}

// Mikrofonverstärkung (ab 1.7.0, Daniel: Mikrofon stark übersteuert): 10 Stufen. Jede Stufe setzt die
// Vorverstärkung des Mikrofon-Eingangs (0x44 Bits 11:8, Original beim Senden fest 0xF) und die digitale
// Sprachverstärkung (0x41 Bits 6:0, Original 0x0B ... 0x28). Stufen 7-10 entsprechen den Original-Stufen 2-6 mit
// voller Vorverstärkung; darunter wird zuerst die digitale Verstärkung, dann die Vorverstärkung kleiner.
#define MIC_N 10
static const uint8_t mic_pga[MIC_N] = {0x6, 0x8, 0xA, 0xC, 0xF, 0xF, 0xF, 0xF, 0xF, 0xF};
static const uint8_t mic_gain[MIC_N] = {0x04, 0x06, 0x08, 0x08, 0x06, 0x08, 0x0B, 0x11, 0x17, 0x28};
static int mic_level = 3;
void rf_mic(int level) {
	if (level < 1) level = 1;
	if (level > MIC_N) level = MIC_N;
	mic_level = level;
}

// Sendeton (CTCSS) in 0,1 Hz für das nächste Senden, 0 = keiner. Ablauf wie das Original (docs/at1846s.md "Senden"):
// 0x59 = 0x0992, 0x4A = Ton in 0,01 Hz, 0x4D = 0x5500, 0x4E = 0x2602 (Bits 10:9 = CTCSS senden).
static uint16_t tx_tone;
void rf_tx_tone(uint16_t hz_x10) { tx_tone = hz_x10; }

int rf_tx_on(uint32_t hz, uint16_t dac) {
	if (!present || tx_on_hz || !dac) return 0;
	tx_on_hz = hz;
	tx_dac = dac;
	DAC_PA = 0;
	pin_out(GPIO_B, 4, 0); // Empfangsweg aus
	ms(1);
	tune(hz);
	// FM-Sendesatz wie die Originalfirmware (nachgesehen 09.12., docs/at1846s.md "Senden"): 0x58 = 0x800D (Filter für
	// Senden), 0x0A = 0x7720, 0x44 = 0x0FFF, 0x41 = Mikrofonstufe, 0x59 = Hub, ohne Subton 0x4E = 0x2082; erst dann
	// 0x30 = 0x4006 und 0x4046. Bis 1.4.2 fehlten 0x58, 0x0A und 0x4E (Mikrofon stark übersteuert).
	wr(0x58, 0x800D);
	wr(0x0A, 0x7720);
	wr(0x44, (uint16_t)(0x00FFu | mic_pga[mic_level - 1] << 8)); // Vorverstärkung Mikrofon
	wr(0x41, (uint16_t)(0x4700u | mic_gain[mic_level - 1]));     // Mikrofonverstärkung
	if (tx_tone) {
		wr(0x59, 0x0992);
		wr(0x4A, (uint16_t)(tx_tone * 10u));
		wr(0x4D, 0x5500);
		wr(0x4E, 0x2602);
	} else {
		wr(0x59, mic_level == MIC_N ? 0x0900u : 0x0A00u); // Hub (höchste Stufe kleiner, wie Original)
		wr(0x4E, 0x2082);				   // kein Subton
	}
	wr(0x30, 0x4006);
	wr(0x30, 0x4046); // Sender an (Bit 6)
	pin_out(GPIO_B, 3, 1);
	ms(4);
	pin_out(GPIO_B, 2, 1);
	pa_ramp(dac, 1);
	return 1;
}

// DMR senden (ab 1.9.0, ungetestet): Satz wie das Original vor dem Sendeeinschalten auf einem DMR-Kanal (nachgesehen
// 09.12.): 0x30 = 0x4006, 2 ms, 0x4026, 0x58 = 0x8405, 0x33 = 0x44A5, 0x44 = 0x0AD1, 0x3A = 0x40C3, Frequenz,
// 0x30 = 0x4046, 0x4E = 0x20C2. Die Modulation kommt vom HR_C7000 (B18 = 0). Der Träger bleibt für
// die ganze Aussendung an (noch kein Ein-/Ausschalten je Burst).
int rf_dmr_tx_on(uint32_t hz, uint16_t dac) {
	if (!present || tx_on_hz || !dac) return 0;
	tx_on_hz = hz;
	tx_dac = dac;
	DAC_PA = 0;
	pin_out(GPIO_B, 4, 0);
	ms(1);
	wr(0x30, 0x4006);
	ms(2);
	wr(0x30, 0x4026);
	wr(0x58, 0x8405);
	wr(0x33, 0x44A5);
	wr(0x44, 0x0AD1);
	wr(0x3A, 0x40C3);
	tune(hz); // 0x05 je nach Frequenz wie beim Empfang
	wr(0x30, 0x4046);
	wr(0x4E, 0x20C2);
	pin_out(GPIO_B, 3, 1);
	ms(4);
	pin_out(GPIO_B, 2, 1);
	pa_ramp(dac, 1);
	return 1;
}

void rf_tx_off(uint32_t rx_hz) {
	if (!tx_on_hz) {
		DAC_PA = 0;
		return;
	}
	pa_ramp(tx_dac, 0);
	DAC_PA = 0;
	pin_out(GPIO_B, 2, 0);
	pin_out(GPIO_B, 3, 0);
	ms(6);
	tx_on_hz = 0;
	rf_rx(rx_hz); // schaltet 0x30 zurück auf Empfang und B4 wieder an
	ms(4);
}

int rf_tx_active(void) { return tx_on_hz != 0; }

// Rauschsperre im AT1846S: Register 0x49 Bits 13:7 Öffnen, 6:0 Schließen, Einheit wie 0x1B (Rohwert = 137 + dBm),
// geschrieben wie die Originalfirmware (Schließen 1 dB unter Öffnen).
void rf_sq_threshold(int open_raw) {
	if (!present) return;
	if (open_raw < 1) open_raw = 1;
	if (open_raw > 127) open_raw = 127;
	wr(0x49, (uint16_t)((open_raw << 7) | (open_raw - 1)));
}

int rf_sq_cmp(void) {
	int v = present ? rd(0x1C) : -1;
	return v < 0 ? -1 : v;
}

int rf_read(uint8_t reg) { return present ? rd(reg) : -1; }

int rf_rssi_reg(void) { return present ? rd(0x1B) : -1; }

int rf_rssi_raw(void) {
	if (!present) return -1;
	int v = rd(0x1B);
	return v < 0 ? -1 : (v >> 8) & 0xFF;
}

// Mikrofonpegel beim Senden: 0x1A Bits 15:8 (wie freie GD-77-Firmware es liest; am GD-73 noch zu bestätigen)
int rf_mic_level_raw(void) {
	if (!present) return -1;
	int v = rd(0x1A);
	return v < 0 ? -1 : (v >> 8) & 0xFF;
}

int rf_rssi_dbm(void) {
	int r = rf_rssi_raw();
	return r < 0 ? -999 : r - RF_RSSI_OFFSET;
}
