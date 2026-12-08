// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Software-I2C (siehe si2c.h). Ein Halbtakt sind etwa 5 µs bei 168 MHz, also rund 100 kHz.
#include "si2c.h"
#include "hw.h"

static void bit_delay(void) {
	for (volatile int i = 0; i < 200; i++) { // etwa 5 µs
	}
}
static void pin(uint8_t bit, int v) {
	if (v)
		GPIO_DR(GPIO_A) |= 1u << bit;
	else
		GPIO_DR(GPIO_A) &= ~(1u << bit);
}
static void sda_out(const struct si2c *b, int out) {
	if (out)
		GPIO_DDR(GPIO_A) |= 1u << b->sda;
	else
		GPIO_DDR(GPIO_A) &= ~(1u << b->sda);
}
static int sda_in(const struct si2c *b) { return (GPIO_EXT(GPIO_A) >> b->sda) & 1u; }

void si2c_init(const struct si2c *b) {
	pin(b->scl, 1);
	pin(b->sda, 1);
	GPIO_DDR(GPIO_A) |= (1u << b->scl) | (1u << b->sda);
}

void si2c_start(const struct si2c *b) {
	sda_out(b, 1);
	pin(b->sda, 1);
	pin(b->scl, 1);
	bit_delay();
	pin(b->sda, 0);
	bit_delay();
	pin(b->scl, 0);
	bit_delay();
}

void si2c_stop(const struct si2c *b) {
	sda_out(b, 1);
	pin(b->sda, 0);
	bit_delay();
	pin(b->scl, 1);
	bit_delay();
	pin(b->sda, 1);
	bit_delay();
}

void si2c_release(const struct si2c *b) {
	pin(b->sda, 1);
	bit_delay();
	pin(b->scl, 1);
	bit_delay();
}

int si2c_write(const struct si2c *b, uint8_t v) {
	sda_out(b, 1);
	for (int i = 7; i >= 0; i--) {
		pin(b->sda, (v >> i) & 1);
		bit_delay();
		pin(b->scl, 1);
		bit_delay();
		pin(b->scl, 0);
	}
	sda_out(b, 0);
	bit_delay();
	pin(b->scl, 1);
	bit_delay();
	int ack = !sda_in(b);
	pin(b->scl, 0);
	bit_delay();
	sda_out(b, 1);
	return ack;
}

uint8_t si2c_read(const struct si2c *b, int ack) {
	uint8_t v = 0;
	sda_out(b, 0);
	for (int i = 0; i < 8; i++) {
		bit_delay();
		pin(b->scl, 1);
		bit_delay();
		v = (uint8_t)(v << 1 | sda_in(b));
		pin(b->scl, 0);
	}
	sda_out(b, 1);
	pin(b->sda, !ack);
	bit_delay();
	pin(b->scl, 1);
	bit_delay();
	pin(b->scl, 0);
	bit_delay();
	return v;
}
