// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Register und Pins des GD-73 (HR_C7000), wie wir sie gemessen bzw. in der Originalfirmware nachgesehen haben
// (docs/hardware-gd73.md, docs/originalfirmware-analyse.md). Nur Adressen, kein fremder Code.
#pragma once
#include <stdint.h>

#define REG(a) (*(volatile uint32_t *)(uintptr_t)(a))

// Systemsteuerung (Takt, Pin-Funktionen)
#define SYS 0x11000000u
#define CLK_CTRL REG(SYS + 0x004) // 1:0 PLL an, 3:2 Taktquelle (11 = Quarz), 30 umgeschaltet, 31 eingerastet
#define CLK_PLL REG(SYS + 0x010)
#define CLK_DIV REG(SYS + 0x024)
#define CLK_USB REG(SYS + 0x028)
#define CLK_GATES REG(SYS + 0x02C)
#define CLK_030 REG(SYS + 0x030)
#define PINMUX_038 REG(SYS + 0x038)
#define PINMUX_03C REG(SYS + 0x03C)

// Watchdog
#define WDT_BASE 0x14010000u
#define WDT_KEY 0x5ADA7200u
#define WDT_FEED 0x55AADD22u

// GPIO: DR (Ausgangswert) +0, DDR (1 = Ausgang) +4, EXT (gelesener Pegel) +0x50
#define GPIO_A 0x14020000u
#define GPIO_B 0x14100000u
#define GPIO_C 0x14110000u
#define GPIO_DR(b) REG((b) + 0x00)
#define GPIO_DDR(b) REG((b) + 0x04)
#define GPIO_EXT(b) REG((b) + 0x50)

// Display: SPI-Controller (DesignWare SSI) 0x140E0000, A0 an C6, Reset an C2, Licht (vermutlich) an B17
#define SSI2 0x140E0000u
#define LCD_A0 6u
#define LCD_RST 2u
#define LCD_LIGHT 17u
#define KEY_LIGHT 27u // Originalfirmware schaltet B17 und B27 immer gemeinsam: Licht an = beide 1

// Tasten (gemessen 08.12.2026): direkt an GPIO B, gedrückt = 0
#define KEY_PIN_SIDE 8u
#define KEY_PIN_VOLUP 9u
#define KEY_PIN_VOLDN 10u
#define KEY_PIN_PTT 11u
#define KEY_PIN_POWER 12u
// Matrix: Spalten B13, B24 (Ausgang 0 zum Abfragen), Zeilen B14, B15, B16 (Eingang, Pull-up)
#define KEY_COL0 13u
#define KEY_COL1 24u
#define KEY_ROW0 14u

// Vermutete Selbsthaltung der Versorgung (Originalfirmware setzt B20 nach dem Einschalten auf 1)
#define POWER_HOLD 20u

// Zeitgeber (DesignWare-APB-Timer, 0x14000000, je Zeitgeber 0x14 Byte): +0 Ladewert, +4 aktueller Wert (zählt
// abwärts mit dem APB-Takt), +8 Steuerung (Bit 0 an, Bit 1 periodisch, Bit 2 Interrupt gesperrt)
#define TIMER_BASE 0x14000000u
#define TIMER1_LOAD REG(TIMER_BASE + 0x00)
#define TIMER1_VAL REG(TIMER_BASE + 0x04)
#define TIMER1_CTRL REG(TIMER_BASE + 0x08)

// CK803-Kerntimer (CORET), 24-Bit-Abwärtszähler mit dem CPU-Takt
#define CORET_CTRL REG(0xE000E010u)
#define CORET_LOAD REG(0xE000E014u)
#define CORET_VAL REG(0xE000E018u)

// NF-Weg (Originalfirmware nachgesehen 08.12.2026, docs/originalfirmware-analyse.md "NF-Weg"):
// Codec-Register des HR_C7000 (Byte-Zugriffe), NF-Verstärker B18 (0 = an), Audioschalter B21 (1 = an) und
// Stummschaltung B22 (1 = stumm), dazwischen 60 ms gegen Knacken.
#define CODEC 0x16000900u
#define CODEC_B(o) (*(volatile uint8_t *)(uintptr_t)(CODEC + (o)))
#define SYS_AUDIO REG(SYS + 0x088) // Bit 0: NF-Ausgang an (Lautstärke > 0); Bit 31: Codec noch nicht bereit
#define SYS_080 REG(SYS + 0x080)
#define ROUTE_PIN 18u // Tonquelle: 1 = AT1846S (FM), 0 = HR_C7000 (DMR, Töne)
#define AUDIO_PIN 21u
#define MUTE_PIN 22u

// Antennenweg (Pins B2/B3/B4 brauchen die GPIO-Funktion: SYS 0x038 Bits 27..29)
#define PATH_MUX (7u << 27)

// DAC 0x140F0000: +0 an, +4 an, Kanal 1 +8, Kanal 2 +0x0C (Sendeleistung), Kanal 4 +0x10 (Ruhewert 1950)
#define DAC 0x140F0000u
#define DAC_PA REG(DAC + 0x0C)

// Datenflash: SPI-Controller 0 (0x140A0000), Chip-Select A18 von Hand. Abgleichdaten ab Adresse 0, 154 Byte.
#define SSI0 0x140A0000u
#define FLASH_CS 18u
