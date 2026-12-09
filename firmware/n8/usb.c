// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// USB-Diagnose der Firmware: derselbe eigene DWC2-Treiber und dieselben Befehle wie die Sonde (firmware/sonde,
// docs/sonde.md), damit die App weiter Register lesen und Pins beobachten kann. Die Firmware meldet sich als
// 1209:0001 mit dem Namen "N8-GD-73 Firmware x.y". Abfrage ohne Interrupts aus der Hauptschleife.
#include <stddef.h>
#include <stdint.h>
#include "board.h"
#include "hw.h"
#include "keys.h"
#include "usb.h"
#include "cp.h"
#include "version.h"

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
	FW_USB_VERSION & 0xFF, FW_USB_VERSION >> 8, 1, 2, 3, 1,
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

static const char *const strings[] = {"", "Die N8schicht", FW_TEXT, "GD73-N8"};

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

// USB-Start wie die Originalfirmware (in Sonde 0.13 am Gerät erprobt): Pad-Impuls, Kern-Reset, FIFOs, Full Speed.
void usb_init(void) {
	uint32_t g = GGPIO;
	GGPIO = g | (0x1FFu << 21);
	delay(400000);
	GGPIO = g;
	wait_ahb_idle();
	GRSTCTL = 3u;
	for (uint32_t i = 0; i < 1000000 && (GRSTCTL & 1u); i++) {
	}
	wait_ahb_idle();
	flush_fifos();
	GAHBCFG = 1u << 7;
	GUSBCFG = (GUSBCFG & ~((0xFu << 10) | 7u)) | (1u << 5) | (1u << 6) | (9u << 10);
	GRXFSIZ = 51;
	GNPTXFSIZ = (16u << 16) | 51u;
	DIEPTXF1 = (32u << 16) | 67u;
	REG(USB + 0x108) = (23u << 16) | 99u;
	flush_fifos();
	GINTSTS = 0xFFFFFFFFu;
	GINTMSK = (1u << 4) | (1u << 12) | (1u << 13) | (1u << 18) | (1u << 19);
	GAHBCFG |= 1u;
	DCFG = (DCFG & ~((0x7Fu << 4) | (3u << 11) | 3u)) | 3u | (1u << 11);
	if (DCTL & (1u << 1)) DCTL &= ~(1u << 1);
}

int usb_configured(void) { return configured; }

// ───────────── Befehle (wie die Sonde, docs/sonde.md "Protokoll") ─────────────
// 1 INFO, 2 READ32, 3 WRITE32, 4 READ8; neu in der Firmware: 6 KEYS (roh, entprellt, Zeit in ms).
enum { C_INFO = 1, C_READ32 = 2, C_WRITE32 = 3, C_READ8 = 4, C_KEYS = 6 };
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
	case C_INFO: // Aufbau wie Sonde ab 0.4, damit die App ihn lesen kann
		r[4] = FW_USB_VERSION & 0xFF, r[5] = FW_USB_VERSION >> 8, r[6] = 0, r[7] = 0;
		put32(r + 8, GSNPSID);
		put32(r + 12, DSTS);
		put32(r + 16, CLK_GATES);
		put32(r + 20, GGPIO);
		put32(r + 24, (fw_faults & 0xFFFFu) | 7u << 16 | (fw_fault_stage & 0xFFu) << 24);
		put32(r + 28, fw_fault_vec);
		put32(r + 32, fw_fault_pc);
		put32(r + 36, 0);
		n = 40;
		for (const char *s = FW_TEXT; *s && n < 63; s++) r[n++] = (uint8_t)*s;
		r[n++] = 0;
		break;
	case C_READ32: {
		uint32_t a = get32(cmd_buf + 4), c = cmd_buf[8];
		if (cmd_len < 9 || c == 0 || c > 14 || (a & 3)) {
			r[2] = S_LEN;
			break;
		}
		for (uint32_t i = 0; i < c; i++) put32(r + 4 + 4 * i, REG(a + 4 * i));
		n = 4 + 4 * c;
		break;
	}
	case C_WRITE32: {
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
	case C_READ8: {
		uint32_t a = get32(cmd_buf + 4), c = cmd_buf[8];
		if (cmd_len < 9 || c == 0 || c > 60) {
			r[2] = S_LEN;
			break;
		}
		for (uint32_t i = 0; i < c; i++) r[4 + i] = *(volatile uint8_t *)(uintptr_t)(a + i);
		n = 4 + c;
		break;
	}
	case C_KEYS:
		put32(r + 4, keys_hw_scan());
		put32(r + 8, keys_state());
		put32(r + 12, millis());
		n = 16;
		break;
	default: // 7-11: Codeplug und Datenflash (cp_store.c)
		r[2] = (uint8_t)cp_usb(cmd_buf, cmd_len, r, &n);
		if (r[2]) n = 4;
	}
	ep_in_send(r, n);
}

void usb_task(void) {
	usb_poll();
	if (cmd_ready) {
		cmd_ready = 0;
		if (cmd_len >= 2) handle_cmd();
	}
}

void usb_poll(void) {
	uint32_t st = GINTSTS;
	if (st & GINT_USBRST) {
		GINTSTS = GINT_USBRST;
		PCGCCTL = 0;
		usb_reset();
	}
	if (st & GINT_ENUMDNE) {
		GINTSTS = GINT_ENUMDNE;
		DIEPCTL(0) &= ~3u; // EP0: 64 Byte
		ep0_arm_out();
	}
	if (st & GINT_USBSUSP) GINTSTS = GINT_USBSUSP;
	if (st & ((1u << 6) | (1u << 7))) { // GINNakEff / GOUTNakEff: globales NAK wirkt, wieder löschen
		DCTL |= (1u << 8) | (1u << 10);
	}
	if (st & (1u << 31)) { // Wakeup: Takt wieder an
		GINTSTS = 1u << 31;
		PCGCCTL = 0;
	}
	while (GINTSTS & GINT_RXFLVL) {
		uint32_t rx = GRXSTSP;
		uint32_t ep = rx & 0xF, cnt = (rx >> 4) & 0x7FF, sts = (rx >> 17) & 0xF;
		switch (sts) {
		case 6: // SETUP-Daten
			read_fifo((uint8_t *)setup_pkt, cnt, 8);
			break;
		case 4: // SETUP fertig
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
