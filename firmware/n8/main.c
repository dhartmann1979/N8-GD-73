// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// N8-GD-73-Firmware: Hauptschleife. Stand 0.1: Display, Tasten, Oberfläche, USB-Diagnose. Kein Funk: Der RF-Chip
// (AT1846S) und die Sende-/Empfangsumschaltung werden nicht angefasst.
#include <stdint.h>
#include "board.h"
#include "gfx.h"
#include "hw.h"
#include "keys.h"
#include "lcd.h"
#include "rf.h"
#include "ui.h"
#include "usb.h"

enum { ST_START = 1, ST_TIMER = 2, ST_LCD = 3, ST_USB = 4, ST_RF = 6, ST_RUN = 5 };

volatile uint32_t fw_faults, fw_fault_vec, fw_fault_pc, fw_fault_stage;
static volatile uint32_t stage;
static uint32_t clock_action;

int main(void);

// Aus fault_entry (entry.S). Merkt sich die Ausnahme und startet main neu; der Schritt, in dem sie passierte,
// wird beim nächsten Mal übersprungen (z. B. ein fehlender Kerntimer).
void n8_fault(uint32_t vec, uint32_t pc) {
	fw_faults++;
	fw_fault_vec = vec;
	fw_fault_pc = pc;
	fw_fault_stage = stage;
	wdt_feed();
	if (fw_faults > 32)
		for (;;) delay(100000);
	main();
	for (;;) {
	}
}

static int skip(uint32_t st) { return fw_faults && fw_fault_stage == st; }

int main(void) {
	stage = ST_START;
	if (!fw_faults) clock_action = clock_setup();
	stage = ST_TIMER;
	if (!skip(ST_TIMER)) time_init();
	stage = ST_LCD;
	int lcd = !skip(ST_LCD);
	if (lcd) lcd_init(ui_contrast());
	keys_hw_init();
	ui_init(millis());
	ui_rssi(-999); // bis der RF-Teil misst: S-Meter leer
	stage = ST_USB;
	if (!skip(ST_USB)) usb_init();
	stage = ST_RF;
	int rf = !skip(ST_RF) && rf_init();
	uint32_t rx_hz = 0;
	stage = ST_RUN;

	uint32_t next_keys = 0, next_draw = 0, next_rssi = 0, power_off_at = 0;
	struct ui_status st = {0};
	for (;;) {
		time_poll();
		uint32_t now = millis();
		usb_task();
		if ((int32_t)(now - next_keys) >= 0) {
			next_keys = now + 5;
			keys_feed(keys_hw_scan(), now);
			enum key k;
			enum key_event e;
			while (keys_next(&k, &e)) ui_event(k, e, now);
			ui_tick(now);
			switch (ui_take_request()) {
			case UI_REQ_CONTRAST:
				if (lcd) lcd_contrast(ui_contrast());
				break;
			case UI_REQ_LIGHT:
				if (lcd) lcd_light(ui_light());
				break;
			case UI_REQ_SPEAKER:
				if (rf) rf_speaker(ui_speaker());
				break;
			case UI_REQ_INVERT:
				if (lcd) lcd_invert(ui_inverted());
				break;
			case UI_REQ_POWER_OFF:
				power_off_at = now + 300; // erst "AUS" zeigen
				break;
			default:
				break;
			}
			if (power_off_at && (int32_t)(now - power_off_at) >= 0) {
				power_off_at = 0;
				power_off();
			}
		}
		if (rf && ui_freq_hz() != rx_hz) {
			rx_hz = ui_freq_hz();
			rf_rx(rx_hz); // nur Empfang
		}
		if (rf && (int32_t)(now - next_rssi) >= 0) {
			next_rssi = now + 50; // S-Meter 20-mal je Sekunde
			st.rssi_raw = rf_rssi_raw();
			ui_rssi(st.rssi_raw < 0 ? -999 : st.rssi_raw - 135);
		}
		if (lcd && (int32_t)(now - next_draw) >= 0) {
			next_draw = now + 25; // bis 40 Bilder je Sekunde, gesendet werden nur geänderte Seiten
			st.clock_action = clock_action;
			st.timer = time_from_timer();
			st.usb = usb_configured();
			st.faults = fw_faults;
			st.rf = rf;
			st.rf_id = rf_id();
			ui_draw(&st, now);
			lcd_flush();
		}
		wdt_feed();
	}
}
