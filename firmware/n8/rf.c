// SPDX-License-Identifier: MIT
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

static int present;
static uint16_t chip_id;
static int speaker;

// Einschaltfolge wie die Originalfirmware (Werte: docs/at1846s.md)
static const uint8_t init_reg[] = {0x04, 0x0A, 0x1F, 0x31, 0x33, 0x34, 0x41, 0x42, 0x43, 0x44, 0x3A, 0x59, 0x47,
				   0x4F, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x5A, 0x63};
static const uint16_t init_val[] = {0x0FD0, 0x4C20, 0x1001, 0x0031, 0x44A5, 0x2B8B, 0x470F, 0x1036, 0x00BB, 0x07F7,
				    0x00C3, 0x00B9, 0x7F2F, 0x2C62, 0x0094, 0x2A18, 0x0081, 0x0B02, 0x00E0, 0x8405,
				    0x0ADD, 0x3FFF};
// Satz für 12,5 kHz (Tabellenzeile 0 der Originalfirmware), auch beim Frequenzwechsel geschrieben
static const uint8_t band_reg[] = {0x15, 0x32, 0x3A, 0x3C, 0x3F, 0x48, 0x60, 0x62, 0x65, 0x66, 0x7F, 0x06,
				   0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x12, 0x7F};
static const uint16_t band_val[] = {0x1100, 0x4495, 0x00C3, 0x0407, 0x28D0, 0x27CD, 0x1BB7, 0x1425,
				    0x2494, 0xEB2E, 0x0001, 0x0014, 0x020C, 0x0214, 0x030C, 0x0314,
				    0x0324, 0x0344, 0x1344, 0x1B44, 0x3F44, 0xE0EB, 0x0000};

static void path_rx(void) {
	pin_out(GPIO_B, 2, 0); // B2: Sendeweg aus
	pin_out(GPIO_B, 3, 0); // B3: Sendeweg aus
	pin_out(GPIO_B, 4, 1); // B4: Empfangsweg an
}

int rf_init(void) {
	path_rx(); // zuerst: Sendeweg sicher aus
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
	rf_speaker(1);
	return 1;
}

uint16_t rf_id(void) { return chip_id; }

void rf_rx(uint32_t hz) {
	if (!present) return;
	path_rx();
	uint32_t f = (hz * 2u / 125u) & 0x3FFFFFFFu; // Hz / 62,5 (hz * 2 passt bis 2,1 GHz in 32 Bit)
	wr(0x05, 0x8543);
	wr(0x29, (uint16_t)(f >> 16));
	wr(0x2A, (uint16_t)f);
	wr(0x30, 0x4006);
	for (unsigned i = 0; i < sizeof band_reg; i++) wr(band_reg[i], band_val[i]);
	ms(2);
	wr(0x30, 0x40A6); // Empfang an (Bit 5), Sender bleibt aus (Bit 6 = 0)
}

int rf_rssi_raw(void) {
	if (!present) return -1;
	int v = rd(0x1B);
	return v < 0 ? -1 : (v >> 8) & 0xFF;
}

int rf_rssi_dbm(void) {
	int r = rf_rssi_raw();
	return r < 0 ? -999 : r - 135;
}

void rf_speaker(int on) {
	speaker = on;
	pin_out(GPIO_B, 18, on); // B18: NF-Verstärker (Pegel für "an" noch am Gerät zu bestätigen)
}

int rf_speaker_on(void) { return speaker; }
