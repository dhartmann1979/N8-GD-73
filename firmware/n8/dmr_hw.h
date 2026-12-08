// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Basisband im HR_C7000 (Register ab SYS + 0x100, Empfangspuffer ab 0x160004B0). Aufbau und Reihenfolge so, wie
// die Originalfirmware den Empfang einschaltet (nachgesehen am 08.12.2026, nur gelesen, eigene Umsetzung;
// docs/dmr.md). Stand: Test. Die Bedeutung vieler Bits ist geraten; dmr_hw_poll liefert deshalb auch die rohen
// Registerwerte für den Testbildschirm.
#pragma once
#include <stdint.h>

struct dmr_hw_raw {
	uint32_t st390;	 // Empfangsstatus: Bits 7:4 Farbcode, Bit 25 Fehler (Vermutung)
	uint32_t irq3b0; // Unterbrechungen Bits 0..3 (IRQ 62..65 der Originalfirmware)
	uint32_t r41c, r400, r404, r408;
	uint32_t n_irq[4]; // gezählte Unterbrechungen je Bit
	uint32_t n_lc, n_err;
	uint32_t v_bursts, v_frames, v_err; // Sprache: geholte Bursts, dekodierte Rahmen, davon mit Fehlern (main.c)
	uint8_t lc[12]; // zuletzt gelesene LC (9 Byte + 3 Byte Prüfteil)
	uint8_t cc;	// Farbcode aus st390
};

// Empfang einschalten: cc Farbcode (0..15). Merkt sich die alten Registerwerte für dmr_hw_stop.
void dmr_hw_start(int cc);
void dmr_hw_stop(void);
int dmr_hw_active(void);
// Status abfragen. Liefert 1, wenn eine neue LC ohne Fehlerbit gelesen wurde (lc in r->lc).
int dmr_hw_poll(struct dmr_hw_raw *r);
