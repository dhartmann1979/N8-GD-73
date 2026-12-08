// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Software-I2C über zwei Pins von GPIO A. Das GD-73 hat zwei solche Busse:
//   - AT1846S: SCL A7, SDA A8 (rf.c)
//   - Sicherheitschip des DMR-Codecs: SCL A5, SDA A6 (codec.c, docs/codec.md)
#pragma once
#include <stdint.h>

struct si2c {
	uint8_t scl, sda;
};

void si2c_init(const struct si2c *b);		// beide Pins als Ausgang auf 1
void si2c_start(const struct si2c *b);
void si2c_stop(const struct si2c *b);
int si2c_write(const struct si2c *b, uint8_t v); // 1 = ACK
uint8_t si2c_read(const struct si2c *b, int ack); // ack = 1: weitere Bytes folgen
void si2c_release(const struct si2c *b);	// SDA, dann SCL auf 1 (Bus frei, vor einem wiederholten Start)
