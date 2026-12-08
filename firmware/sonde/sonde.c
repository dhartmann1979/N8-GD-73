// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// N8-GD-73-Sonde: die erste eigene Firmware für das GD-73. Sie meldet sich per USB und lässt den Rechner Speicher und
// Register lesen und schreiben. Damit messen wir am Gerät, an welchen Pins Tasten, LEDs, Display und RF-Chip hängen.
//
// Was sie bewusst NICHT tut: Sie schaltet keinen Sender. Pins ändert sie nur für das Display (ab 0.13: A0 an C6,
// Reset an C2, Licht an B17); alle anderen GPIO bleiben so, wie der Bootloader sie hinterlassen hat. Schreiben tut nur der Rechner, auf Befehl. Den Takt
// stellt sie ab 0.12 so ein wie die Originalfirmware (24-MHz-Quarz, CPU 168 MHz, USB 48 MHz, alle Taktfreigaben an).
//
// USB: Der HR_C7000 hat einen Synopsys-DWC2-Kern (nur Gerät, Full Speed) bei 0x13000000, mit fest vergebenen
// Endpunktrichtungen (EP1 IN, EP2 OUT, EP3 IN, EP4 OUT) und 122 Worten FIFO. Die Fakten stammen aus RadioFoundry,
// docs/spec/hardware-dm32.md 3.11 (MIT). Der Treiber hier ist eigener Code: ohne Interrupts, im Polling, im
// Slave-Modus (ohne DMA). Der Bootloader nutzt USB selbst, der 48-MHz-Takt läuft also schon.
//
// Ab 0.3 läuft die Sonde ganz aus dem SRAM (entry.S kopiert sie dorthin) und hat eine eigene Ausnahmetabelle. Eine
// CPU-Ausnahme startet den USB-Teil neu, im vorsichtigen Modus (ohne Eingriff ins USB-Pad). Nummer, Adresse und
// Startschritt der letzten Ausnahme meldet INFO.

#include <stdint.h>
#include <stddef.h>

#define REG(a) (*(volatile uint32_t *)(uintptr_t)(a))

#define SONDE_VERSION 0x000Du // 0.13
#define SONDE_TEXT "N8-GD-73 Sonde 0.13"

// ───────────────────────────── Takt, Watchdog ─────────────────────────────

#define CLK_MGR_GATES 0x1100002Cu // Bit 16 usb_clk_en, Bit 17 usb_hclk_en
#define WDT_BASE 0x14010000u
#define WDT_LOCK REG(WDT_BASE + 0x00)
#define WDT_KNOCK REG(WDT_BASE + 0x14)
#define WDT_KEY 0x5ADA7200u
#define WDT_FEED 0x55AADD22u

// Falls der Bootloader den Watchdog scharf gelassen hat: regelmäßig füttern. Ist er aus, schadet das nicht.
static void wdt_feed(void) {
	WDT_LOCK = WDT_KEY;
	WDT_KNOCK = WDT_FEED;
	WDT_LOCK = 0;
}

static void delay(volatile uint32_t n) {
	while (n--) {
		if ((n & 0xFFFFu) == 0) wdt_feed();
	}
}

// ───────────────────────────── Startschritte und Ausnahmen ─────────────────────────────
//
// stage zählt mit, wie weit der Start kam. Fällt die CPU in eine Ausnahme, merkt sich sonde_fault Nummer (PSR-VEC),
// Adresse (EPC) und Schritt; INFO meldet sie. Diese Werte liegen in .bss und überleben den Neustart von main.

enum {
	ST_ENTRY = 1,	  // main erreicht (Einsprung, Kopie ins RAM, VBR fertig)
	ST_CLOCK = 2,	  // USB-Taktfreigaben gesetzt
	ST_PAD = 3,	  // USB-Pad und Pull-ups (GGPIO) eingestellt
	ST_CORE_RESET = 4, // Kern-Reset fertig
	ST_CONNECT = 5,	  // am Bus angemeldet
	ST_ENUM = 6,	  // vom Rechner aufgezählt (Reset und Geschwindigkeit erkannt)
	ST_CONFIG = 7,	  // konfiguriert, Endpunkte bereit
	ST_LCD = 8,	  // Display wird eingerichtet (ab 0.13)
};

static volatile uint32_t stage;
static volatile uint32_t faults, fault_vec, fault_pc, fault_stage;
static uint32_t pcgcctl_boot; // PCGCCTL, wie der Bootloader es hinterließ
static uint32_t nak_clears;   // so oft ein globales NAK gelöscht (ab 0.6)
static uint32_t setups;       // so viele SETUP-Pakete verarbeitet (ab 0.6)
static uint32_t dctl_boot;    // DCTL, wie der Bootloader es hinterließ (ab 0.6)
static uint32_t usb_resets, enum_dones, rx_events; // Zähler für die Anzeige (ab 0.13)
static int lcd_ok;			     // Display eingerichtet und ohne Ausnahme (ab 0.13)

int main(void);
void sonde_fault(uint32_t vec, uint32_t pc);

// ───────────────────────────── Takt wie die Originalfirmware (ab 0.12) ─────────────────────────────
//
// Verlauf: 0.5 hat den PLL selbst gestellt und war danach ganz still; 0.6 bis 0.11 haben den Takt nur abgelesen und
// kamen nie über "Gerät da, keine Antwort" (dmesg -110/-62) hinaus.
//
// Seit dem 08.12.2026 dürfen wir in der Originalfirmware nachsehen (nur lesen, alles selbst schreiben). Ergebnis, in
// eigenen Worten (docs/hardware-gd73.md, Abschnitt "Takt"):
//  - Der Systemquarz hat 24 MHz (die Firmware rechnet mit 24.000.000 Hz).
//  - Sie stellt den Takt nach dem Sprung vollständig selbst ein, aus dem RAM: PLL Referenzteiler 1, Faktor 28 (VCO
//    672 MHz), Nachteiler 2 und 2 (CPU 168 MHz), Peripherieteiler 4 (42 MHz), USB-/Hilfsteiler-Register 0x30006
//    (USB 48 MHz), Register 0x030 = 4. Dann PLL einschalten, auf Einrasten warten, erst Bit 2, dann Bit 3 der
//    Taktquelle löschen (vom Quarz auf den PLL), auf "Umschaltung fertig" warten.
//  - Zum Schluss schaltet sie ALLE Taktfreigaben ein (0x02C = 0xFFFFFFFF). Die Sonde hatte bisher nur Bit 16/17 gesetzt.
// Gegenüber 0.5 weichen damit drei Dinge ab: Peripherieteiler (0.5: 2), USB-Register (0.5: 0x70006) und die
// Freigaben. Die Sonde folgt jetzt genau diesem Ablauf. Sie läuft ganz aus dem RAM und liest danach nichts mehr aus
// dem Flash, der langsamere Flash-Takt stört sie also nicht.

#define SYS 0x11000000u
#define CLK_CTRL REG(SYS + 0x004) // Bits 1:0 PLL-Freigaben, 3:2 Taktquelle (11 = Quarz), 30 Umschaltung fertig, 31 eingerastet
#define CLK_PLL REG(SYS + 0x010)  // 23:18 refdiv, 17:6 fbdiv, 5:3 postdiv1, 2:0 postdiv2
#define CLK_DIV REG(SYS + 0x024)  // 3:0 Peripherieteiler
#define CLK_USB REG(SYS + 0x028)  // 4:0 USB-Teiler (VCO / 2 / (n + 1)), 17:16 Hilfsteiler
#define CLK_030 REG(SYS + 0x030)
#define PLL_168 ((1u << 18) | (28u << 6) | (2u << 3) | 2u) // 0x040712
#define USB_48 ((3u << 16) | 6u)			   // 0x030006

enum { CK_LEFT = 0, CK_SET = 1, CK_STOCK = 0x100, CK_NO_LOCK = 0x80, CK_NO_SWITCH = 0x40 };

static uint32_t boot_ctrl, boot_pll, boot_div, boot_usb, boot_gates, clock_action;
static volatile uint32_t good_setups; // gültige GET_DESCRIPTOR-Anfragen

static void clock_record(void) {
	boot_ctrl = CLK_CTRL, boot_pll = CLK_PLL, boot_div = CLK_DIV, boot_usb = CLK_USB, boot_gates = REG(CLK_MGR_GATES);
	clock_action = 0;
}

static int clk_wait(uint32_t bit) {
	for (uint32_t i = 0; i < 2000000; i++) {
		if (CLK_CTRL & bit) return 1;
		if ((i & 0xFFFF) == 0) wdt_feed();
	}
	return 0;
}

static void clock_setup(void) {
	int on_pll = (boot_ctrl & 0x0Cu) == 0 && (boot_ctrl & (1u << 31));
	if (on_pll && (boot_pll & 0x00FFFFFFu) == PLL_168 && (boot_usb & 0x3001Fu) == USB_48 && (boot_div & 0xFu) == 4u) {
		clock_action = CK_STOCK | CK_LEFT; // läuft schon genau so: nichts umstellen
	} else {
		if (on_pll) { // erst zurück auf den Quarz, dann den PLL neu stellen
			CLK_CTRL |= 1u << 3;
			delay(2000);
			CLK_CTRL |= 1u << 2;
			delay(2000);
		}
		CLK_030 = 4u;
		CLK_PLL = (CLK_PLL & 0xFF000000u) | PLL_168;
		CLK_USB = USB_48;
		CLK_DIV = (CLK_DIV & ~0xFu) | 4u;
		CLK_CTRL |= 3u;
		clock_action = CK_STOCK | CK_SET;
		if (!clk_wait(1u << 31)) {
			clock_action |= CK_NO_LOCK; // bleibt auf dem Quarz
		} else {
			CLK_CTRL &= ~(1u << 2);
			delay(2000);
			CLK_CTRL &= ~(1u << 3);
			if (!clk_wait(1u << 30)) clock_action |= CK_NO_SWITCH;
		}
	}
	REG(CLK_MGR_GATES) = 0xFFFFFFFFu;
}

// Aus fault_entry (entry.S), mit frischem Stapel. Kehrt nicht zurück.
void sonde_fault(uint32_t vec, uint32_t pc) {
	faults++;
	fault_vec = vec;
	fault_pc = pc;
	fault_stage = stage;
	wdt_feed();
	if (faults > 32) // Hört nicht auf: still stehen, Watchdog weiter füttern
		for (;;) {
			delay(100000);
		}
	main();
	for (;;) {
	}
}

// ───────────────────────────── Display (ab 0.13) ─────────────────────────────
//
// Bis 0.12 kam der Rechner nie über "Gerät da, keine Antwort" hinaus, und ohne USB sahen wir nicht, was die Sonde tut.
// Ab 0.13 zeigt sie ihren Zustand auf dem Display. Die Ansteuerung kennen wir aus der Analyse der Originalfirmware
// (docs/originalfirmware-analyse.md, Schritt 5), der Code ist eigener:
//  - 128 x 64 Punkte monochrom, Befehlssatz wie ST7565 (öffentliches Datenblatt).
//  - SPI-Controller (DesignWare SSI) bei 0x140E0000, 8 Bit, Modus 0, Teiler 4, Chip-Select über SER Bit 0.
//  - A0 (Befehl/Daten) an GPIO C6, Reset an GPIO C2. Pin-Funktion für die SSI-Leitungen in CLK_MGR 0x038/0x03C.
//  - GPIO B17 (vermutlich Hintergrundlicht) wird eingeschaltet.
// Die Schrift (5 x 7) ist selbst gezeichnet: font5x7.py erzeugt font5x7.h.

#include "font5x7.h"

#define GPIO_B 0x14100000u
#define GPIO_C 0x14110000u
#define SSI2 0x140E0000u
#define SSI_CTRLR0 REG(SSI2 + 0x00)
#define SSI_SSIENR REG(SSI2 + 0x08)
#define SSI_SER REG(SSI2 + 0x10)
#define SSI_BAUDR REG(SSI2 + 0x14)
#define SSI_TXFTLR REG(SSI2 + 0x18)
#define SSI_RXFTLR REG(SSI2 + 0x1C)
#define SSI_IMR REG(SSI2 + 0x2C)
#define SSI_SR REG(SSI2 + 0x28) // Bit 0 beschäftigt, 1 Sendepuffer nicht voll, 2 Sendepuffer leer
#define SSI_DR REG(SSI2 + 0x60)
#define LCD_A0 6u  // GPIO C6
#define LCD_RST 2u // GPIO C2
#define LCD_LIGHT 17u // GPIO B17

static void pin_out(uint32_t bank, uint32_t bit, int level) {
	if (level)
		REG(bank) |= 1u << bit;
	else
		REG(bank) &= ~(1u << bit);
	REG(bank + 4) |= 1u << bit;
}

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

static void lcd_init(void) {
	REG(SYS + 0x038) &= ~0x1F8u;
	REG(SYS + 0x03C) = (REG(SYS + 0x03C) & ~((3u << 3) | (3u << 5) | (3u << 11))) | (1u << 3) | (1u << 5) | (1u << 11);
	SSI_SSIENR = 0;
	SSI_CTRLR0 = 7u; // 8 Bit, Modus 0
	SSI_BAUDR = 4u;
	SSI_TXFTLR = 0;
	SSI_RXFTLR = 0;
	SSI_IMR = 0;
	SSI_SER = 0;
	SSI_SSIENR = 1u;
	pin_out(GPIO_C, LCD_A0, 0);
	pin_out(GPIO_C, LCD_RST, 0);
	delay(1000000);
	pin_out(GPIO_C, LCD_RST, 1);
	delay(2000000);
	static const uint8_t init[] = {0xE3, 0xA2, 0xA0, 0xC8, 0x2C, 0x2E, 0x2F, 0x25, 0x81, 0x1C, 0xAF, 0x40};
	for (uint32_t i = 0; i < sizeof init; i++) {
		lcd_cmd(init[i]);
		if (init[i] == 0x2C || init[i] == 0x2E) delay(200000); // Spannung hochlaufen lassen
	}
	pin_out(GPIO_B, LCD_LIGHT, 1);
}

static uint8_t lcd_line[128];

static void line_clear(void) {
	for (uint32_t i = 0; i < sizeof lcd_line; i++) lcd_line[i] = 0;
}

static uint32_t put_char(uint32_t x, char c) {
	if (c >= 'a' && c <= 'z') c = (char)(c - 32);
	uint32_t k = 0;
	while (font_chars[k] && font_chars[k] != c) k++;
	if (!font_chars[k]) k = 16; // '?'
	for (uint32_t i = 0; i < 5 && x + i < 128; i++) lcd_line[x + i] = font_cols[k][i];
	return x + 6;
}

static uint32_t put_str(uint32_t x, const char *s) {
	while (*s) x = put_char(x, *s++);
	return x;
}

static uint32_t put_hex(uint32_t x, uint32_t v, int digits) {
	for (int i = digits - 1; i >= 0; i--) x = put_char(x, "0123456789ABCDEF"[(v >> (4 * i)) & 0xF]);
	return x;
}

static void line_show(uint32_t page) {
	lcd_cmd((uint8_t)(0xB0 | page));
	lcd_cmd(0x10);
	lcd_cmd(0x00);
	lcd_write(1, lcd_line, sizeof lcd_line);
}

// ───────────────────────────── USB (DWC2) ─────────────────────────────

#define USB 0x13000000u
#define GAHBCFG REG(USB + 0x008)
#define GUSBCFG REG(USB + 0x00C)
#define GRSTCTL REG(USB + 0x010)
#define GINTSTS REG(USB + 0x014)
#define GINTMSK REG(USB + 0x018)
#define GRXSTSP REG(USB + 0x020)
#define GRXFSIZ REG(USB + 0x024)
#define GNPTXFSIZ REG(USB + 0x028)
#define GGPIO REG(USB + 0x038) // herstellerspezifisch: Pad-Steuerung und Pull-ups
#define GSNPSID REG(USB + 0x040)
#define DIEPTXF1 REG(USB + 0x104)
#define DCFG REG(USB + 0x800)
#define DCTL REG(USB + 0x804)
#define DSTS REG(USB + 0x808)
#define DIEPCTL(n) REG(USB + 0x900 + 0x20 * (n))
#define DIEPINT(n) REG(USB + 0x908 + 0x20 * (n))
#define DIEPTSIZ(n) REG(USB + 0x910 + 0x20 * (n))
#define DTXFSTS(n) REG(USB + 0x918 + 0x20 * (n))
#define DOEPCTL(n) REG(USB + 0xB00 + 0x20 * (n))
#define DOEPINT(n) REG(USB + 0xB08 + 0x20 * (n))
#define DOEPTSIZ(n) REG(USB + 0xB10 + 0x20 * (n))
#define PCGCCTL REG(USB + 0xE00) // Bit 0 StopPclk (PHY-Takt aus), Bit 1 GateHclk (AHB-Takt aus)
#define FIFO(n) REG(USB + 0x1000 * ((n) + 1))

#define GINT_RXFLVL (1u << 4)
#define GINT_USBRST (1u << 12)
#define GINT_ENUMDNE (1u << 13)
#define GINT_USBSUSP (1u << 11)

#define EP_ENA (1u << 31)
#define EP_SNAK (1u << 27)
#define EP_CNAK (1u << 26)
#define EP_STALL (1u << 21)
#define EP_SD0PID (1u << 28)
#define EP_USBACT (1u << 15)

#define EP_IN 1	 // 0x81, TX-FIFO 1
#define EP_OUT 2 // 0x02
#define MPS 64

#define VID 0x1209 // pid.codes
#define PID 0x0001 // pid.codes-Test-PID für die Entwicklung
#define MS_VENDOR_CODE 0x20

static const uint8_t dev_desc[18] = {
	18, 1, 0x00, 0x02, 0xFF, 0x00, 0x00, MPS, VID & 0xFF, VID >> 8, PID & 0xFF, PID >> 8,
	SONDE_VERSION & 0xFF, SONDE_VERSION >> 8, 1, 2, 3, 1,
};

static const uint8_t cfg_desc[32] = {
	9, 2, 32, 0, 1, 1, 0, 0x80, 250,  // Konfiguration, 500 mA
	9, 4, 0, 0, 2, 0xFF, 0x00, 0x00, 0, // Herstellerspezifische Schnittstelle
	7, 5, 0x80 | EP_IN, 2, MPS, 0, 0,   // Bulk IN
	7, 5, EP_OUT, 2, MPS, 0, 0,	    // Bulk OUT
};

// MS-OS-1.0-Beschreibung: Windows bindet WinUSB ohne Treiberinstallation
static const uint8_t ms_compat[40] = {
	40, 0, 0, 0, 0x00, 0x01, 0x04, 0x00, 1, 0, 0, 0, 0, 0, 0, 0,
	0, 1, 'W', 'I', 'N', 'U', 'S', 'B', 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0,
};

static const char *const strings[] = {"", "Die N8schicht", SONDE_TEXT, "GD73-SONDE"};

static uint8_t ep0_buf[64];
static uint32_t setup_pkt[2];
static uint8_t out_buf[64];
static uint32_t out_len;
static uint8_t cmd_buf[64];
static uint32_t cmd_len;
static int cmd_ready;
static int configured;

static void wait_ahb_idle(void) {
	for (uint32_t i = 0; i < 1000000 && !(GRSTCTL & (1u << 31)); i++) {
	}
}

static void flush_fifos(void) {
	wait_ahb_idle();
	GRSTCTL = (0x10u << 6) | (1u << 5); // alle TX-FIFOs
	for (uint32_t i = 0; i < 1000000 && (GRSTCTL & (1u << 5)); i++) {
	}
	GRSTCTL = 1u << 4; // RX-FIFO
	for (uint32_t i = 0; i < 1000000 && (GRSTCTL & (1u << 4)); i++) {
	}
}

static void write_fifo(int ep, const uint8_t *p, uint32_t n) {
	for (uint32_t i = 0; i < n; i += 4) {
		uint32_t w = 0;
		for (uint32_t k = 0; k < 4 && i + k < n; k++) w |= (uint32_t)p[i + k] << (8 * k);
		FIFO(ep) = w;
	}
}

static void read_fifo(uint8_t *p, uint32_t n, uint32_t cap) {
	for (uint32_t i = 0; i < n; i += 4) {
		uint32_t w = FIFO(0);
		for (uint32_t k = 0; k < 4 && i + k < n; k++)
			if (i + k < cap) p[i + k] = (uint8_t)(w >> (8 * k));
	}
}

static void ep0_arm_out(void) {
	DOEPTSIZ(0) = (3u << 29) | (1u << 19) | MPS;
	DOEPCTL(0) |= EP_ENA | EP_CNAK;
}

static void ep0_send(const uint8_t *p, uint32_t n) {
	DIEPTSIZ(0) = (1u << 19) | n;
	DIEPCTL(0) |= EP_ENA | EP_CNAK;
	if (n) write_fifo(0, p, n);
}

static void ep0_stall(void) {
	DIEPCTL(0) |= EP_STALL;
	DOEPCTL(0) |= EP_STALL;
}

static void ep_in_send(const uint8_t *p, uint32_t n) {
	// Auf den vorigen Transfer warten (höchstens kurz: der Rechner holt die Antwort sofort ab)
	for (uint32_t i = 0; i < 200000 && (DIEPCTL(EP_IN) & EP_ENA); i++) {
	}
	DIEPTSIZ(EP_IN) = (1u << 19) | n;
	DIEPCTL(EP_IN) |= EP_ENA | EP_CNAK;
	write_fifo(EP_IN, p, n);
}

static void ep_out_arm(void) {
	DOEPTSIZ(EP_OUT) = (1u << 19) | MPS;
	DOEPCTL(EP_OUT) |= EP_ENA | EP_CNAK;
}

static uint32_t string_desc(uint8_t idx, uint8_t *b) {
	if (idx == 0) {
		b[0] = 4, b[1] = 3, b[2] = 0x07, b[3] = 0x04; // Englisch (USA)
		return 4;
	}
	if (idx == 0xEE) { // MS-OS-Kennung „MSFT100“ mit dem Herstellercode
		static const char m[] = "MSFT100";
		b[0] = 18, b[1] = 3;
		for (int i = 0; i < 7; i++) b[2 + 2 * i] = (uint8_t)m[i], b[3 + 2 * i] = 0;
		b[16] = MS_VENDOR_CODE, b[17] = 0;
		return 18;
	}
	if (idx >= sizeof strings / sizeof strings[0]) return 0;
	const char *s = strings[idx];
	uint32_t n = 0;
	while (s[n] && n < 30) n++;
	b[0] = (uint8_t)(2 + 2 * n), b[1] = 3;
	for (uint32_t i = 0; i < n; i++) b[2 + 2 * i] = (uint8_t)s[i], b[3 + 2 * i] = 0;
	return 2 + 2 * n;
}

static void configure_eps(void) {
	DIEPCTL(EP_IN) = EP_USBACT | MPS | (2u << 18) | (1u << 22) | EP_SD0PID | EP_SNAK; // Bulk, TX-FIFO 1
	DOEPCTL(EP_OUT) = EP_USBACT | MPS | (2u << 18) | EP_SD0PID;
	ep_out_arm();
	configured = 1;
	stage = ST_CONFIG;
}

static void handle_setup(void) {
	const uint8_t *s = (const uint8_t *)setup_pkt;
	uint8_t type = s[0], req = s[1];
	uint16_t value = (uint16_t)(s[2] | s[3] << 8), index = (uint16_t)(s[4] | s[5] << 8);
	uint16_t len = (uint16_t)(s[6] | s[7] << 8);
	const uint8_t *data = NULL;
	uint32_t n = 0;

	if ((type & 0x60) == 0x00) { // Standard
		switch (req) {
		case 6: // GET_DESCRIPTOR
			switch (value >> 8) {
			case 1: data = dev_desc, n = sizeof dev_desc; break;
			case 2: data = cfg_desc, n = sizeof cfg_desc; break;
			case 3: n = string_desc((uint8_t)value, ep0_buf), data = ep0_buf; break;
			}
			if (!data || !n) {
				ep0_stall();
				return;
			}
			break;
		case 5: // SET_ADDRESS: gilt nach der Statusphase, der Kern erledigt das
			DCFG = (DCFG & ~(0x7Fu << 4)) | ((uint32_t)(value & 0x7F) << 4);
			break;
		case 9: // SET_CONFIGURATION
			if (value) configure_eps();
			break;
		case 8: // GET_CONFIGURATION
			ep0_buf[0] = (uint8_t)configured, data = ep0_buf, n = 1;
			break;
		case 0: // GET_STATUS
			ep0_buf[0] = 0, ep0_buf[1] = 0, data = ep0_buf, n = 2;
			break;
		case 10: // GET_INTERFACE
			ep0_buf[0] = 0, data = ep0_buf, n = 1;
			break;
		case 1: // CLEAR_FEATURE
		case 3: // SET_FEATURE
		case 11: // SET_INTERFACE
			break;
		default:
			ep0_stall();
			return;
		}
	} else if ((type & 0x60) == 0x40 && req == MS_VENDOR_CODE && index == 4) { // MS-OS: kompatible ID
		data = ms_compat, n = sizeof ms_compat;
	} else {
		ep0_stall();
		return;
	}
	if (n > len) n = len;
	if (type & 0x80) {
		ep0_send(data, n); // Datenphase; die Statusphase (OUT, 0 Byte) nimmt ep0_arm_out an
	} else {
		ep0_send(NULL, 0); // Statusphase
	}
}

static void usb_reset(void) {
	DCFG &= ~(0x7Fu << 4);
	configured = 0;
	flush_fifos();
	DIEPCTL(EP_IN) = 0;
	DOEPCTL(EP_OUT) = 0;
	ep0_arm_out();
}

// ───────────────────────────── Selbstdiagnose (ab 0.7) ─────────────────────────────
//
// 0.7 und 0.8 haben diese Bits zusätzlich über den Pull-up gemorst (ein Zeitschlitz je Bit, dmesg zeigt jede
// Anmeldung). Am GD-73 ging das nicht: Der Rechner hängt nach der ersten Anmeldung bis zu 90 s in Wiederholungen
// (-110, -62), übersieht dabei alle weiteren Signale und gibt den Port danach ganz auf ("unable to enumerate").
// Ab 0.9 misst die Sonde nur noch; die Bits liefert Befehl 5, sobald USB läuft.

enum {
	DB_CORE_ID = 1u << 0,	   // GSNPSID liest 0x4F54270A: AHB-Takt zum Kern läuft
	DB_ON_OSC = 1u << 1,	   // CLK_MGR CTRL Bits 3:2 = 11: Systemtakt vom Quarz, nicht vom PLL
	DB_LOCKED = 1u << 2,	   // CTRL Bit 31: PLL eingerastet
	DB_RESET_OK = 1u << 3,	   // Kern-Reset (GRSTCTL.CSftRst) wird fertig: PHY-Takt läuft
	DB_AHB_IDLE = 1u << 4,	   // GRSTCTL.AHBIdle vor dem Reset gesetzt
	DB_USB_DIV6 = 1u << 5,	   // CLK_MGR 0x028 Bits 4:0 = 6 (48 MHz bei 672-MHz-VCO)
	DB_PCG_SET = 1u << 6,	   // PCGCCTL beim Start nicht 0
	DB_GATE_USB = 1u << 7,	   // CLK_MGR 0x02C Bit 16 (48-MHz-PHY-Takt) beim Start an
};
static uint32_t diag_bits; // auch über Befehl 5 abrufbar
static uint32_t ggpio_boot; // GGPIO, wie der Bootloader es hinterließ (ab 0.9)

static void usb_diag(void) {
	uint32_t d = 0;
	if (GSNPSID == 0x4F54270Au) d |= DB_CORE_ID;
	if ((boot_ctrl & 0x0Cu) == 0x0Cu) d |= DB_ON_OSC;
	if (boot_ctrl & (1u << 31)) d |= DB_LOCKED;
	if ((boot_usb & 0x1Fu) == 6u) d |= DB_USB_DIV6;
	if (pcgcctl_boot) d |= DB_PCG_SET;
	if (boot_gates & (1u << 16)) d |= DB_GATE_USB;
	uint32_t i;
	for (i = 0; i < 1000000 && !(GRSTCTL & (1u << 31)); i++) {
	}
	if (GRSTCTL & (1u << 31)) d |= DB_AHB_IDLE;
	if (!(GRSTCTL & 1u)) d |= DB_RESET_OK; // Kern-Reset fertig geworden (PHY-Takt läuft)
	diag_bits = d;
}

// USB-Start wie die Originalfirmware (ab 0.12), in eigenen Worten (docs/hardware-gd73.md, Abschnitt "USB"):
//  1. Pad-Impuls: GGPIO Bits 29:21 setzen, etwa 10 ms warten, den vorgefundenen Wert zurückschreiben. Der Rechner
//     sieht dabei ein Ab- und Anstecken.
//  2. Kern-Reset (GRSTCTL Bit 0 und 1), RX- und alle TX-FIFOs leeren.
//  3. GAHBCFG: Interrupts aus, kein DMA, Bit 7 (TX-FIFO-Schwelle "ganz leer"). GUSBCFG: Timeout-Kalibrierung 0,
//     Bit 5 und 6 (Full-Speed-Seriell-PHY), Turnaround 9.
//  4. FIFOs: RX 51 Worte, EP0 16 ab 51, EP1 32 ab 67, EP2 23 ab 99 (zusammen 122), danach noch einmal leeren.
//  5. Alle Interrupts quittieren, DCFG: Full Speed (3), Frame-Intervall 1.
// DCTL (Soft-Disconnect) und PCGCCTL fasst die Originalfirmware nie an. Die Sonde löst Soft-Disconnect nur, falls er
// beim Start gesetzt war, und merkt sich das (dctl_boot).
// careful: nach einer CPU-Ausnahme kein Pad-Impuls und kein Kern-Reset, nur neu anmelden.
static void usb_init(int careful) {
	if (!faults) {
		dctl_boot = DCTL;
		pcgcctl_boot = PCGCCTL;
		ggpio_boot = GGPIO;
	}
	stage = ST_CLOCK;
	if (!careful) {
		uint32_t g = GGPIO;
		GGPIO = g | (0x1FFu << 21);
		stage = ST_PAD;
		delay(400000); // gut 10 ms bei 168 MHz
		GGPIO = g;
		wait_ahb_idle();
		GRSTCTL = 3u;
		for (uint32_t i = 0; i < 1000000 && (GRSTCTL & 1u); i++) {
		}
		wait_ahb_idle();
	}
	usb_diag();
	stage = ST_CORE_RESET;
	flush_fifos();
	GAHBCFG = 1u << 7; // Slave-Modus, Interrupts aus (die Sonde fragt ab)
	GUSBCFG = (GUSBCFG & ~((0xFu << 10) | 7u)) | (1u << 5) | (1u << 6) | (9u << 10);
	GRXFSIZ = 51;
	GNPTXFSIZ = (16u << 16) | 51u;
	DIEPTXF1 = (32u << 16) | 67u;
	REG(USB + 0x108) = (23u << 16) | 99u;
	flush_fifos();
	GINTSTS = 0xFFFFFFFFu;
	// ab 0.13 wie die Originalfirmware: Interrupt-Maske (RX-FIFO, Reset, Enumeration, IN, OUT) und globale Freigabe.
	// Die CPU nimmt keine Interrupts an (PSR.IE = 0), die Sonde fragt weiter ab.
	GINTMSK = (1u << 4) | (1u << 12) | (1u << 13) | (1u << 18) | (1u << 19);
	GAHBCFG |= 1u;
	DCFG = (DCFG & ~((0x7Fu << 4) | (3u << 11) | 3u)) | 3u | (1u << 11);
	if (DCTL & (1u << 1)) DCTL &= ~(1u << 1);
	stage = ST_CONNECT;
}

// ───────────────────────────── Befehle ─────────────────────────────
//
// Anfrage (Bulk OUT 0x02, höchstens 64 Byte): cmd, seq, Argumente (Little Endian).
// Antwort (Bulk IN 0x81): cmd, seq, status (0 = gut), 0, Daten.

// Kein Neustart-Befehl: Ein Watchdog-Reset behält Freigabe und Ladewert, mit kurzer Zeit setzt er den Chip bis zum
// Aus- und Einschalten immer wieder zurück (RadioFoundry, docs/spec/watchdog.md 3). Aus- und einschalten genügt.
enum { C_INFO = 1, C_READ32 = 2, C_WRITE32 = 3, C_READ8 = 4, C_CLOCKS = 5 };
enum { S_OK = 0, S_BAD = 1, S_LEN = 2 };

static uint32_t get32(const uint8_t *p) { return (uint32_t)p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }
static void put32(uint8_t *p, uint32_t v) {
	p[0] = (uint8_t)v, p[1] = (uint8_t)(v >> 8), p[2] = (uint8_t)(v >> 16), p[3] = (uint8_t)(v >> 24);
}

static void handle_cmd(void) {
	static uint8_t r[64];
	uint32_t n = 4;
	r[0] = cmd_buf[0], r[1] = cmd_buf[1], r[2] = S_OK, r[3] = 0;
	switch (cmd_buf[0]) {
	case C_INFO: {
		r[4] = SONDE_VERSION & 0xFF, r[5] = SONDE_VERSION >> 8, r[6] = 0, r[7] = 0;
		put32(r + 8, GSNPSID);
		put32(r + 12, DSTS);
		put32(r + 16, REG(CLK_MGR_GATES));
		put32(r + 20, GGPIO);
		// ab 0.3: Ausnahmen (Anzahl | Schritt jetzt << 16 | Schritt bei der letzten << 24), Nummer, Adresse
		put32(r + 24, (faults & 0xFFFFu) | (stage & 0xFFu) << 16 | (fault_stage & 0xFFu) << 24);
		put32(r + 28, fault_vec);
		put32(r + 32, fault_pc);
		put32(r + 36, pcgcctl_boot); // ab 0.4
		n = 40;
		for (const char *s = SONDE_TEXT; *s && n < 63; s++) r[n++] = (uint8_t)*s;
		r[n++] = 0;
		break;
	}
	case C_READ32: { // addr, count (1–14 Worte)
		uint32_t a = get32(cmd_buf + 4), c = cmd_buf[8];
		if (cmd_len < 9 || c == 0 || c > 14 || (a & 3)) {
			r[2] = S_LEN;
			break;
		}
		for (uint32_t i = 0; i < c; i++) put32(r + 4 + 4 * i, REG(a + 4 * i));
		n = 4 + 4 * c;
		break;
	}
	case C_WRITE32: { // addr, wert, maske: neu = (alt & ~maske) | (wert & maske); Antwort alt, neu
		uint32_t a = get32(cmd_buf + 4), v = get32(cmd_buf + 8), m = get32(cmd_buf + 12);
		if (cmd_len < 16 || (a & 3)) {
			r[2] = S_LEN;
			break;
		}
		uint32_t old = REG(a);
		REG(a) = m == 0xFFFFFFFFu ? v : (old & ~m) | (v & m);
		put32(r + 4, old);
		put32(r + 8, REG(a));
		n = 12;
		break;
	}
	case C_READ8: { // addr, count (1–60 Byte)
		uint32_t a = get32(cmd_buf + 4), c = cmd_buf[8];
		if (cmd_len < 9 || c == 0 || c > 60) {
			r[2] = S_LEN;
			break;
		}
		for (uint32_t i = 0; i < c; i++) r[4 + i] = *(volatile uint8_t *)(uintptr_t)(a + i);
		n = 4 + c;
		break;
	}
	case C_CLOCKS: // ab 0.5: Takt, wie der Bootloader ihn hinterließ, und was die Sonde tat
		put32(r + 4, clock_action);
		put32(r + 8, boot_ctrl);
		put32(r + 12, boot_pll);
		put32(r + 16, boot_div);
		put32(r + 20, boot_usb);
		put32(r + 24, boot_gates);
		put32(r + 28, CLK_CTRL);
		put32(r + 32, CLK_PLL);
		put32(r + 36, CLK_USB);
		put32(r + 40, dctl_boot); // ab 0.6
		put32(r + 44, nak_clears);
		put32(r + 48, setups);
		put32(r + 52, diag_bits); // ab 0.7
		put32(r + 56, ggpio_boot); // ab 0.9
		r[60] = 0, r[61] = 0, r[62] = (uint8_t)good_setups, r[63] = 12; // ab 0.10; ab 0.12 Byte 63 = 12, keine Takt-Suche mehr
		n = 64;
		break;
	default:
		r[2] = S_BAD;
	}
	ep_in_send(r, n);
}

static void usb_poll(void) {
	uint32_t st = GINTSTS;
	if (st & GINT_USBRST) {
		GINTSTS = GINT_USBRST;
		usb_resets++;
		PCGCCTL = 0;
		usb_reset();
	}
	if (st & GINT_ENUMDNE) {
		GINTSTS = GINT_ENUMDNE;
		enum_dones++;
		if (stage < ST_ENUM) stage = ST_ENUM;
		DIEPCTL(0) &= ~3u; // EP0: 64 Byte
		ep0_arm_out();
	}
	if (st & GINT_USBSUSP) GINTSTS = GINT_USBSUSP;
	if (st & ((1u << 6) | (1u << 7))) { // GINNakEff / GOUTNakEff: globales NAK wirkt, wieder löschen
		DCTL |= (1u << 8) | (1u << 10);
		nak_clears++;
	}
	if (st & (1u << 31)) { // Wakeup: Takt wieder an
		GINTSTS = 1u << 31;
		PCGCCTL = 0;
	}
	while (GINTSTS & GINT_RXFLVL) {
		uint32_t rx = GRXSTSP;
		rx_events++;
		uint32_t ep = rx & 0xF, cnt = (rx >> 4) & 0x7FF, sts = (rx >> 17) & 0xF;
		switch (sts) {
		case 6: // SETUP-Daten
			read_fifo((uint8_t *)setup_pkt, cnt, 8);
			break;
		case 4: // SETUP fertig
			setups++;
			if (((const uint8_t *)setup_pkt)[0] == 0x80 && ((const uint8_t *)setup_pkt)[1] == 6) good_setups++;
			DOEPINT(0) = 0xFF;
			handle_setup();
			ep0_arm_out();
			break;
		case 2: // OUT-Daten
			if (ep == EP_OUT) {
				read_fifo(out_buf, cnt, sizeof out_buf);
				out_len = cnt < sizeof out_buf ? cnt : sizeof out_buf;
			} else {
				read_fifo(ep0_buf, cnt, 0); // EP0: Statusphase, nichts zu tun
			}
			break;
		case 3: // OUT fertig
			if (ep == EP_OUT) {
				for (uint32_t i = 0; i < out_len; i++) cmd_buf[i] = out_buf[i];
				cmd_len = out_len;
				cmd_ready = 1;
				DOEPINT(EP_OUT) = 0xFF;
				ep_out_arm();
			} else {
				DOEPINT(0) = 0xFF;
				ep0_arm_out();
			}
			break;
		default:
			break;
		}
	}
	DIEPINT(0) = 0xFF;
	DIEPINT(EP_IN) = 0xFF;
}

// Statusseite (ab 0.13): 8 Zeilen zu 21 Zeichen
static void lcd_status(uint32_t ticks) {
	if (!lcd_ok) return;
	line_clear();
	put_str(0, "N8 SONDE 0.13");
	line_show(0);
	line_clear();
	uint32_t x = put_str(0, "SCHRITT ");
	x = put_hex(x, stage, 1);
	x = put_str(x, "  AUSN ");
	put_hex(x, faults, 2);
	line_show(1);
	line_clear();
	x = put_str(0, "V ");
	x = put_hex(x, fault_vec, 2);
	x = put_str(x, " PC ");
	put_hex(x, fault_pc, 8);
	line_show(2);
	line_clear();
	x = put_str(0, "TAKT ");
	x = put_hex(x, clock_action, 3);
	x = put_str(x, " C ");
	put_hex(x, CLK_CTRL, 8);
	line_show(3);
	line_clear();
	x = put_str(0, "GI ");
	x = put_hex(x, GINTSTS, 8);
	x = put_str(x, " RS ");
	put_hex(x, usb_resets, 2);
	line_show(4);
	line_clear();
	x = put_str(0, "DS ");
	x = put_hex(x, DSTS, 8);
	x = put_str(x, " EN ");
	put_hex(x, enum_dones, 2);
	line_show(5);
	line_clear();
	x = put_str(0, "RX ");
	x = put_hex(x, rx_events, 4);
	x = put_str(x, " SU ");
	x = put_hex(x, setups, 3);
	x = put_str(x, " G");
	put_hex(x, good_setups, 2);
	line_show(6);
	line_clear();
	x = put_str(0, "DC ");
	x = put_hex(x, DCTL, 4);
	x = put_str(x, " GG ");
	x = put_hex(x, GGPIO >> 16, 4);
	x = put_str(x, " ");
	put_hex(x, ticks, 2);
	line_show(7);
}

int main(void) {
	stage = ST_ENTRY;
	cmd_ready = 0;
	if (!faults) {
		clock_record();
		clock_setup();
	}
	// Display: nur, wenn es nicht selbst eine Ausnahme ausgelöst hat
	if (fault_stage != ST_LCD || !faults) {
		lcd_ok = 0;
		stage = ST_LCD;
		lcd_init();
		lcd_ok = 1;
		lcd_status(0);
	}
	usb_init(faults != 0);
	lcd_status(0);
	uint32_t tick = 0, shown = 0;
	for (;;) {
		usb_poll();
		if (cmd_ready) {
			cmd_ready = 0;
			if (cmd_len >= 2) handle_cmd();
		}
		if (++tick >= 20000) {
			tick = 0;
			wdt_feed();
			if ((++shown & 0x1F) == 0) lcd_status(shown >> 5);
		}
	}
}
