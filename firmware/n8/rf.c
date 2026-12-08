// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Eigener AT1846S-Treiber. Was wir in der Originalfirmware nachgesehen haben, steht in docs/at1846s.md: Anschluss,
// Einschaltfolge, Frequenzformel (Hz / 62,5 in die Register 0x29/0x2A), Empfang (0x30 = 0x40A6), RSSI (0x1B Bits
// 15:8) und die Umschaltung des Antennenwegs (Empfang: B2 = 0, B3 = 0, B4 = 1).
#include "rf.h"
#include "board.h"
#include "hw.h"

#define SCL 7u
#define SDA 8u
#define ADDR 0xE2u

static void bit_delay(void) {
	for (volatile int i = 0; i < 200; i++) { // etwa 5 µs
	}
}
static void scl(int v) {
	if (v)
		GPIO_DR(GPIO_A) |= 1u << SCL;
	else
		GPIO_DR(GPIO_A) &= ~(1u << SCL);
}
static void sda(int v) {
	if (v)
		GPIO_DR(GPIO_A) |= 1u << SDA;
	else
		GPIO_DR(GPIO_A) &= ~(1u << SDA);
}
static void sda_out(int out) {
	if (out)
		GPIO_DDR(GPIO_A) |= 1u << SDA;
	else
		GPIO_DDR(GPIO_A) &= ~(1u << SDA);
}
static int sda_in(void) { return (GPIO_EXT(GPIO_A) >> SDA) & 1u; }

static void i2c_start(void) {
	sda_out(1);
	sda(1);
	scl(1);
	bit_delay();
	sda(0);
	bit_delay();
	scl(0);
	bit_delay();
}

static void i2c_stop(void) {
	sda_out(1);
	sda(0);
	bit_delay();
	scl(1);
	bit_delay();
	sda(1);
	bit_delay();
}

static int i2c_write(uint8_t b) { // 1 = ACK
	sda_out(1);
	for (int i = 7; i >= 0; i--) {
		sda((b >> i) & 1);
		bit_delay();
		scl(1);
		bit_delay();
		scl(0);
	}
	sda_out(0);
	bit_delay();
	scl(1);
	bit_delay();
	int ack = !sda_in();
	scl(0);
	bit_delay();
	sda_out(1);
	return ack;
}

static uint8_t i2c_read(int ack) {
	uint8_t b = 0;
	sda_out(0);
	for (int i = 0; i < 8; i++) {
		bit_delay();
		scl(1);
		bit_delay();
		b = (uint8_t)(b << 1 | sda_in());
		scl(0);
	}
	sda_out(1);
	sda(!ack);
	bit_delay();
	scl(1);
	bit_delay();
	scl(0);
	bit_delay();
	return b;
}

static int present;
static void wr(uint8_t reg, uint16_t v);
void rf_write(uint8_t reg, uint16_t v) {
	if (present) wr(reg, v);
}

static void wr(uint8_t reg, uint16_t v) {
	i2c_start();
	i2c_write(ADDR);
	i2c_write(reg);
	i2c_write((uint8_t)(v >> 8));
	i2c_write((uint8_t)v);
	i2c_stop();
}

static int rd(uint8_t reg) {
	i2c_start();
	if (!i2c_write(ADDR)) {
		i2c_stop();
		return -1;
	}
	i2c_write(reg);
	sda(1);
	bit_delay();
	scl(1);
	bit_delay();
	i2c_start();
	i2c_write(ADDR | 1u);
	uint8_t hi = i2c_read(1), lo = i2c_read(0);
	i2c_stop();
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
				    0x00C3, 0x0B90, 0x7F2F, 0x2C62, 0x0094, 0x2A18, 0x0081, 0x0B02, 0x00E0, 0x8405,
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
	if (hz == 455000000u) return 0x8643;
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
	GPIO_DDR(GPIO_A) |= (1u << SCL) | (1u << SDA);
	scl(1);
	sda(1);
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
	}
	ms(2);
	wr(0x30, dmr_mode ? 0x4026 : rx_word()); // Empfang an (DMR wie Original mit NF aus), Sender aus (Bit 6 = 0)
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

// Mikrofonverstärkung: Register 0x41 Bits 6:0 (Sprachpegel beim Senden), Stufen wie in der Originalfirmware
// nachgesehen (docs/at1846s.md "Senden"); Stufe 6 zusätzlich mit kleinerem Hub (0x59).
static const uint8_t mic_gain[6] = {0x0B, 0x0E, 0x11, 0x17, 0x1D, 0x28};
static int mic_level = 3;
void rf_mic(int level) {
	if (level < 1) level = 1;
	if (level > 6) level = 6;
	mic_level = level;
}

int rf_tx_on(uint32_t hz, uint16_t dac) {
	if (!present || tx_on_hz || !dac) return 0;
	tx_on_hz = hz;
	tx_dac = dac;
	DAC_PA = 0;
	pin_out(GPIO_B, 4, 0); // Empfangsweg aus
	ms(1);
	tune(hz);
	wr(0x30, 0x4006);
	wr(0x41, (uint16_t)(0x4700u | mic_gain[mic_level - 1])); // Mikrofonverstärkung
	wr(0x44, 0x0FFFu);					   // Sendepegel wie das Original im FM-Betrieb
	wr(0x59, mic_level == 6 ? 0x0900u : 0x0A00u);		   // Hub
	wr(0x30, 0x4046); // Sender an (Bit 6)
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
