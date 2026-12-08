// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
#pragma once
#include <stdint.h>

void lcd_init(uint8_t contrast);
void lcd_flush(void); // Bildspeicher (gfx_fb) aufs Display
void lcd_contrast(uint8_t v); // 0-63 (ST7565: Befehl 0x81, dann Wert)
void lcd_light(int on); // Hintergrundlicht: B17 und B27
void lcd_invert(int on); // ST7565 0xA7 / 0xA6
