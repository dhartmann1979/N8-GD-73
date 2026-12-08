// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Display-Treiber: 128 x 64 monochrom, ST7565-Befehlssatz (öffentliches Datenblatt), am SPI-Controller 0x140E0000.
// Ansteuerung wie in Sonde 0.13 erprobt (docs/sonde.md), hier mit Bildspeicher.
#include "lcd.h"
#include "board.h"
#include "gfx.h"
#include "hw.h"

#define SSI_CTRLR0 REG(SSI2 + 0x00)
#define SSI_SSIENR REG(SSI2 + 0x08)
#define SSI_SER REG(SSI2 + 0x10)
#define SSI_BAUDR REG(SSI2 + 0x14)
#define SSI_TXFTLR REG(SSI2 + 0x18)
#define SSI_RXFTLR REG(SSI2 + 0x1C)
#define SSI_SR REG(SSI2 + 0x28) // 0 beschäftigt, 1 Sendepuffer nicht voll, 2 Sendepuffer leer
#define SSI_IMR REG(SSI2 + 0x2C)
#define SSI_DR REG(SSI2 + 0x60)

static uint8_t shown[GFX_H / 8][GFX_W]; // was zuletzt gesendet wurde
static int shown_valid;
static int light_pending; // Licht nach dem ersten Bild einschalten

static void ssi_send(uint8_t b) {
	uint32_t i;
	for (i = 0; i < 100000 && !(SSI_SR & 2u); i++) {
	}
	SSI_DR = b;
	for (i = 0; i < 100000 && !(SSI_SR & 4u); i++) {
	}
	for (i = 0; i < 100000 && (SSI_SR & 1u); i++) {
	}
	(void)SSI_DR;
}

static void lcd_write(int data, const uint8_t *p, uint32_t n) {
	pin_out(GPIO_C, LCD_A0, data);
	SSI_SER = 1u;
	while (n--) ssi_send(*p++);
	SSI_SER = 0;
}

static void lcd_cmd(uint8_t c) { lcd_write(0, &c, 1); }

void lcd_contrast(uint8_t v) {
	lcd_cmd(0x81);
	lcd_cmd(v & 0x3F);
}

void lcd_light(int on) {
	pin_out(GPIO_B, LCD_LIGHT, on);
	pin_out(GPIO_B, KEY_LIGHT, on);
}

void lcd_invert(int on) { lcd_cmd(on ? 0xA7 : 0xA6); }

void lcd_init(uint8_t contrast) {
	PINMUX_038 &= ~0x1F8u;
	PINMUX_03C = (PINMUX_03C & ~((3u << 3) | (3u << 5) | (3u << 11))) | (1u << 3) | (1u << 5) | (1u << 11);
	SSI_SSIENR = 0;
	SSI_CTRLR0 = 7u; // 8 Bit, Modus 0
	SSI_BAUDR = 4u;
	SSI_TXFTLR = 0;
	SSI_RXFTLR = 0;
	SSI_IMR = 0;
	SSI_SER = 0;
	SSI_SSIENR = 1u;
	// Ablauf wie die Originalfirmware: Reset-Leitung als Ausgang auf 1, A0 auf 0, Licht aus; dann Reset 10 ms low,
	// 20 ms high, 100 ms warten, Befehle ohne weitere Pausen. Licht erst an, wenn das erste Bild steht (lcd_flush).
	pin_out(GPIO_C, LCD_RST, 1);
	pin_out(GPIO_C, LCD_A0, 0);
	lcd_light(0);
	pin_out(GPIO_C, LCD_RST, 0);
	delay(400000); // etwa 10 ms
	pin_out(GPIO_C, LCD_RST, 1);
	delay(800000); // etwa 20 ms
	delay(4000000); // etwa 100 ms
	// NOP, Bias 1/9, Spalten normal, Zeilen gespiegelt, Spannungswandler stufenweise, Regler, Kontrast, an, Zeile 0
	static const uint8_t init[] = {0xE3, 0xA2, 0xA0, 0xC8, 0x2C, 0x2E, 0x2F, 0x25};
	for (uint32_t i = 0; i < sizeof init; i++) lcd_cmd(init[i]);
	lcd_contrast(contrast);
	lcd_cmd(0xAF);
	lcd_cmd(0x40);
	shown_valid = 0;
	light_pending = 1;
}

// Nur geänderte Seiten (8 Zeilen hoch) senden: Ein Bild kostet dann meist nur ein paar hundert Byte, die Anzeige
// bleibt flüssig, und die Hauptschleife hat Zeit für Tasten und USB.

static int page_same(uint32_t p) {
	for (uint32_t x = 0; x < GFX_W; x++)
		if (shown[p][x] != gfx_fb[p][x]) return 0;
	return 1;
}

void lcd_flush(void) {
	for (uint32_t p = 0; p < GFX_H / 8; p++) {
		if (shown_valid && page_same(p)) continue;
		for (uint32_t x = 0; x < GFX_W; x++) shown[p][x] = gfx_fb[p][x];
		lcd_cmd((uint8_t)(0xB0 | p));
		lcd_cmd(0x10);
		lcd_cmd(0x00);
		lcd_write(1, gfx_fb[p], GFX_W);
		wdt_feed();
	}
	shown_valid = 1;
	if (light_pending) {
		light_pending = 0;
		lcd_light(1);
	}
}
