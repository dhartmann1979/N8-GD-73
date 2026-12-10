/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Copyright (c) 2026 Die N8schicht */
/* Einsprungstellen der Originalfirmware GD-73 v1.06 (SHA-256 382ffc74…), die der N8-Optik-Patch aufruft oder
 * ersetzt. Nur Adressen und unsere Beschreibung in eigenen Worten (docs/optik.md); kein Code der Originalfirmware.
 * Gefunden durch Nachsehen im disassemblierten Abbild (erlaubt seit 08.12.2026, siehe docs/originalfirmware-analyse.md).
 *
 * Aufrufkonvention wie unser Compiler (C-SKY ABIv2): Argumente r0-r3, dann Stapel; r4-r11 bleiben erhalten. */
#pragma once
#include <stdint.h>

/* ── Laufen im RAM (vom Start der Originalfirmware dorthin kopiert) ── */
#define V106_GPIO_LOW   0x0002B568u /* (pin): Ausgang auf 0, Pins 0-31 A, 32-63 B, 64-95 C */
#define V106_GPIO_HIGH  0x0002B524u /* (pin): Ausgang auf 1 */
#define V106_SPI_WRITE  0x0002BE34u /* (nr, cs, puffer, länge): DesignWare-SSI Nr. nr schreiben, nur Senden */
#define V106_TASK_NEW   0x00012F88u /* Taskanlage des Betriebssystems (µC/OS-III, 13 Argumente, 9 auf dem Stapel) */

/* ── Laufen aus dem Flash ── */
#define V106_DELAY_MS   0x0301CA38u /* (ms): aktuelle Aufgabe schlafen legen */
#define V106_LOCK       0x0301CA7Cu /* (sperre, warten 0 = unbegrenzt): Sperre belegen */
#define V106_UNLOCK     0x0301CAB8u /* (sperre): Sperre freigeben */

/* Sperre, mit der die Originalfirmware alle Zeichenroutinen gegeneinander schützt */
#define V106_LCD_LOCK   0x00040824u

/* ── Stellen, die der Patch ersetzt (Einträge in hooks.txt) ──
 * 0x0301DFCC  ein Befehlsbyte ans Display (A0 = C6 low, dann SPI Nr. 2)            → n8_lcd_cmd
 * 0x0301E044  ein Datenbyte ans Display (A0 = C6 high, dann SPI Nr. 2)              → n8_lcd_data
 * 0x0301E5DA  Aufruf der Display-Einschaltfolge im Einschaltablauf                   → n8_lcd_power_on
 * 0x0301E064  Startbild aus dem Datenflash zeichnen                                   → n8_boot_logo
 * 0x03060784  Tabelle der 8×16-Zeichen für ASCII 32-126 (je 16 Byte: obere Seite, untere Seite) → font16.bin
 */
#define V106_LCD_INIT   0x0301DFECu /* Display-Reset und Einschaltfolge (Befehle über 0x0301DFCC) */

/* ── Menüs (Stufe 2) ──
 * 0x0301E584  ganzes Bild löschen (Sperre, 8 Seiten mit Nullen)                     → n8_clear (ersetzt)
 * 0x0301F548  Titelzeile (seite, text, invers): Text mittig in Zeile 0-15           → n8_title (ersetzt)
 * 0x0301F588  Menüzeile (seite, x, text, invers)                                     → n8_item (ersetzt)
 * 0x0301FAB8  Bildlaufleiste rechts (anzahl, position)                               → n8_scroll (an 6 Aufrufstellen)
 * 0x0301F308  Name (UTF-16) zeichnen                                                 → n8_label (an 24 Aufrufstellen)
 * 0x0301F5E6, 0x0301F644  in den printf-artigen Textroutinen: fertigen Text zeichnen → n8_ptext
 * Text ist UTF-8 (Chinesisch 3 Byte, 2 Zellen breit); Seitenangaben als Befehlsbyte 0xB0 + Seite. */
#define V106_TEXT       0x0301F4ACu /* (seite, x, text, invers): Text in 8×16-Zellen ab x+2 */
#define V106_TEXT_CELLS 0x0301F088u /* (text): Breite in 8-Punkt-Zellen */
#define V106_SCROLL     0x0301FAB8u
#define V106_LABEL      0x0301F308u /* (seite, x, mittig, text UTF-16, invers): Name in 8×16/16×16-Zellen */
#define V106_FONT16     0x03060784u /* Tabelle der 8×16-Zeichen (im Patch ersetzt durch font16.bin) */

/* Display: SPI-Controller Nr. 2, Befehl/Daten-Leitung A0 = GPIO C6 */
#define LCD_SPI_NR 2
#define LCD_PIN_A0 70

/* Taskanlage (Reihenfolge der Argumente wie µC/OS-III OSTaskCreate) */
typedef void (*v106_task_new_t)(void *tcb, const char *name, void (*fn)(void *), void *arg, uint32_t prio,
				uint32_t *stk_base, uint32_t stk_limit, uint32_t stk_size, uint32_t q_size,
				uint32_t quanta, void *ext, uint32_t opt, uint16_t *err);

static inline void v106_gpio(int pin, int on) { ((void (*)(int))(on ? V106_GPIO_HIGH : V106_GPIO_LOW))(pin); }
static inline void v106_spi(const uint8_t *b, int n) {
	((int (*)(int, int, const uint8_t *, int))V106_SPI_WRITE)(LCD_SPI_NR, 0, b, n);
}
static inline void v106_delay(uint32_t ms) { ((void (*)(uint32_t))V106_DELAY_MS)(ms); }
static inline void v106_lock(void) { ((void (*)(uint32_t, uint32_t))V106_LOCK)(V106_LCD_LOCK, 0); }
static inline void v106_unlock(void) { ((void (*)(uint32_t))V106_UNLOCK)(V106_LCD_LOCK); }
