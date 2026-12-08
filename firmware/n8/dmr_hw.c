// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Basisband im HR_C7000: Empfang einschalten und abfragen. Werte und Reihenfolge wie in der Originalfirmware
// (eigene Worte in docs/dmr.md, Abschnitt „Basisband“). Alles, was die Originalfirmware abhängig von unbekannten
// Kanaleinstellungen macht, nimmt hier die Variante „normaler Kanal, MS- und BS-Synchronwort, jeder Farbcode“.
#include "dmr_hw.h"
#include "hw.h"

#define D(o) REG(SYS + (o))
#define RXBUF ((volatile uint8_t *)(uintptr_t)0x160004B0u)

// Register, die dmr_hw_start ändert; dmr_hw_stop schreibt die alten Werte zurück.
static const uint16_t saved_regs[] = {
	0x000, 0x070, 0x074, 0x084, 0x100, 0x104, 0x10C, 0x110, 0x120, 0x12C, 0x130, 0x134, 0x138, 0x13C, 0x140,
	0x144, 0x148, 0x14C, 0x150, 0x154, 0x158, 0x15C, 0x160, 0x168, 0x1B0, 0x1B4, 0x350, 0x354, 0x358, 0x35C,
	0x360, 0x364, 0x368, 0x36C, 0x370, 0x374, 0x378, 0x37C, 0x380, 0x384, 0x388, 0x38C, 0x39C, 0x400, 0x404,
	0x408, 0x424,
};
#define N_SAVED (int)(sizeof saved_regs / sizeof saved_regs[0])
static uint32_t saved[N_SAVED];
static int active;
static uint8_t last_lc[12];

// Synchronwörter (48 Bit, je zwei 24-Bit-Hälften) nach ETSI TS 102 361-1, Tabelle 9.2; Platz wie im Original.
static const uint32_t sync_words[14] = {
	0xD5D7F7, 0x7FD757, // 12C: MS Daten (wird im Direktbetrieb umgestellt)
	0x77D55F, 0x7DFD77, // 134: MS RC
	0xD5D7F7, 0x7FD757, // 13C: MS Daten
	0xDFF57D, 0x75DF5D, // 144: BS Daten
	0xF7FDD5, 0xDDFD55, // 14C: Direkt Zeitschlitz 1 Daten
	0xD7557F, 0x5FF7F5, // 154: Direkt Zeitschlitz 2 Daten
	0x77D55F, 0x7DFD77, // 15C: MS RC
};

void dmr_hw_start(int cc) {
	if (active) dmr_hw_stop();
	for (int i = 0; i < N_SAVED; i++) saved[i] = D(saved_regs[i]);
	D(0x000) = 0x190;
	D(0x070) |= 1u << 31;
	D(0x070) &= ~(1u << 5);
	D(0x070) &= ~(1u << 2);
	D(0x074) |= 0x41C3;
	D(0x084) = 3;
	for (int i = 0; i < 14; i++) D(0x12C + 4 * i) = sync_words[i];
	D(0x144) |= 1u << 31; // BS-Datensync an
	D(0x13C) |= 1u << 31; // MS-Datensync an
	D(0x120) = 0x0978786F;
	static const uint32_t blk[] = {0x6969, 0x969696, 0, 0x999999, 0, 0xA5A5, 0xAAAA, 0xCCCC, 0xF0, 0x1FF, 0x10F, 0, 0};
	for (int i = 0; i < 13; i++) D(0x350 + 4 * i) = blk[i];
	D(0x388) = 0;
	D(0x38C) = 0;
	D(0x39C) = 0x1187F;
	D(0x424) = 0x551010;
	// Takt- und Filterteil (Ablauf wie im Original für Kanäle ohne Direktbetrieb)
	uint32_t v = D(0x104);
	v &= ~(1u << 7);
	v |= (1u << 25) | (1u << 24) | (0x98u << 15);
	D(0x104) = v;
	D(0x168) = 20;
	D(0x1B4) = 14000;
	D(0x104) = (D(0x104) & ~0x6000u) | 0x60u | (1u << 15);
	D(0x110) |= 0x1A00u | 1u;
	D(0x104) &= ~(1u << 11);
	D(0x1B0) = 0xBB800;
	D(0x10C) = 0xBB800;
	// Betriebsart und Farbcode (Bit 8: jeden Farbcode annehmen, Vermutung)
	D(0x100) = 0x6E;
	D(0x384) = ((uint32_t)cc & 15u) | 0x100u;
	D(0x39C) = 0x1007F;
	D(0x404) = 0;
	// Zeitschlitz schließen und Empfang starten
	D(0x404) &= 2u;
	D(0x408) |= (1u << 23) | (1u << 22);
	D(0x400) = (D(0x400) & 0x10u) | 0xC4u;
	D(0x404) |= 0x11u;
	D(0x408) = 0x40;
	for (int i = 0; i < 12; i++) last_lc[i] = 0;
	active = 1;
}

void dmr_hw_stop(void) {
	if (!active) return;
	D(0x408) = 0;
	D(0x400) = 0;
	for (int i = N_SAVED - 1; i >= 0; i--) D(saved_regs[i]) = saved[i];
	active = 0;
}

int dmr_hw_active(void) { return active; }

int dmr_hw_poll(struct dmr_hw_raw *r) {
	if (!active) return 0;
	r->st390 = D(0x390);
	r->irq3b0 = D(0x3B0);
	r->r41c = D(0x41C);
	r->r400 = D(0x400);
	r->r404 = D(0x404);
	r->r408 = D(0x408);
	r->cc = (uint8_t)((r->st390 >> 4) & 15u);
	uint32_t pend = r->irq3b0 & 15u;
	if (!pend) return 0;
	for (int b = 0; b < 4; b++)
		if (pend & (1u << b)) r->n_irq[b]++;
	D(0x3B0) = r->irq3b0 & ~(1u << 5); // quittieren wie im Original (Bit setzen); Bit 5 gehört der Wiedergabe
	uint8_t lc[12];
	int same = 1;
	for (int i = 0; i < 12; i++) {
		lc[i] = RXBUF[i];
		if (lc[i] != last_lc[i]) same = 0;
	}
	if (same) return 0;
	for (int i = 0; i < 12; i++) last_lc[i] = r->lc[i] = lc[i];
	if (r->st390 & (1u << 25)) {
		r->n_err++;
		return 0;
	}
	r->n_lc++;
	return 1;
}
