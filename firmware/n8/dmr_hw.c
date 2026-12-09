// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
// Portions adapted from RadioFoundry (MIT, Copyright (c) 2026 The RadioFoundry Authors):
// drivers/modem/hrc7000/hrc7000.c (power-on DMR set-up) and hrc7000_dmr.c (receive restart, per-slot voice flag,
// deframe handling), see docs/spec/modem-hrc7000.md there. The MIT notice is in THIRD_PARTY.md.
//
// DMR-Basisband im HR_C7000 als Schicht-2-Modem, ohne Unterbrechungen: die Hauptschleife fragt die
// Unterbrechungsquellen ab (Zeitschlitz in 0x3B0 Bits 0/1, Systemliste 0x398) und reagiert wie die Handler von
// RadioFoundry. Wichtig für die Sprache: in jedem Empfangszeitschlitz, auf dem ein Ruf läuft, TXRX_CTRL = 0x8040
// (Sprachzugriff), sonst lässt der Chip den Sprachspeicher 0x16000960 unverändert.
#include "dmr_hw.h"
#include "hw.h"

#define D(o) REG(SYS + (o))
#define BUF8(o) (*(volatile uint8_t *)(uintptr_t)(0x16000000u + (o)))

#define RF_MODE 0x104u
#define RF_CONTROL 0x110u
#define DEV_LIMITER 0x118u
#define WORK_MODE 0x100u
#define LOCAL_CC 0x384u
#define VOICE_EMB_CTRL 0x388u
#define RX_TYPE_INFO 0x390u
#define SYS_LIST 0x398u
#define SYS_MASK 0x39Cu
#define SYS_CLEAR 0x3A0u
#define INT_CLEAR 0x3B0u
#define L2_CONTROL 0x400u
#define L2_SLOTON 0x404u
#define L2_TXRX 0x408u
#define L2_STATUS 0x41Cu
#define RX_RAM 0x4B0u
#define VOICE_RAM 0x960u

#define WM_FM 0x80u
#define WM_DMR 0x6Eu
#define RF_MODE_VALUE 0x03269860u // AF-Empfang mit Mittelung, IQ invertiert, Zweipunkt-TX (RadioFoundry, gemessen)
#define RF_MODE_SYNC_AUTO (1u << 12) // dynamische Sync-Schwelle: muss bei "jeder Farbcode" aus sein
#define LOCAL_CC_ANY (1u << 8)
#define INT_TS 3u // 0x3B0 Bit 0/1: TX-/RX-Zeitschlitz (Bit 5 gehört der Wiedergabe, nicht anfassen)
#define SYS_LATE_LC (1u << 2)
#define SYS_DEFRAME (1u << 3)
#define TXRX_RX 0x40u
#define TXRX_RX_VOICE 0x8040u
#define TXRX_RELEASE 0xC00000u // Empfangs- und Sende-Slotsync freigeben
#define L2_PASSIVE 0xC0u
#define SLOTON_RXTX 0x05u
#define RTI_CS (1u << 27)

#define VOICE_LOST_MS 390u // ohne Sprachburst auf dem Schlitz: Ruf dort vorbei
#define RX_LOST_MS 390u	   // nach Empfang nichts Brauchbares mehr: Empfänger neu starten
#define RX_STALE_MS 600u   // Zeitschlitze ohne brauchbaren Burst: Takt veraltet, neu starten

static int active, cc_cur;
// Senden
enum { TX_OFF, TX_HDR, TX_VOICE, TX_TERM, TX_DONE };
static int tx_state, tx_turn, tx_hdr, tx_burst, tx_end_req;
static uint8_t tx_lc[9];
static uint32_t tx_tick_ms;
#define TQ 4u
static uint8_t tq[TQ][27];
static uint32_t tq_w, tq_r;
static const uint8_t ambe_silence[9] = {0xB9, 0xE8, 0x81, 0x52, 0x61, 0x73, 0x00, 0x2A, 0x6B};
static uint8_t voice_slots;	       // Bit je Chip-Schlitz: dort läuft ein Ruf
static uint32_t voice_ms[2], last_rx_ms, resync_ms;
static int rx_any, resync_pending;

// Sprachbursts für voice.c (27 Byte = drei AMBE-Rahmen), kleiner Ring
#define VQ 8u
static uint8_t vq[VQ][27];
static uint32_t vq_w, vq_r;

static void dmr_init_once(void) {
	static int done;
	if (done) return;
	done = 1;
	// Grundeinstellung wie RadioFoundry hrc7000_power_on_init (DMR-Teil). Synchronwörter nach ETSI TS 102 361-1.
	static const uint32_t sync[14] = {0xD5D7F7, 0x7FD757, 0x77D55F, 0x7DFD77, 0xD5D7F7, 0x7FD757, 0xDFF57D,
					  0x75DF5D, 0xF7FDD5, 0xDDFD55, 0xD7557F, 0x5FF7F5, 0x77D55F, 0x7DFD77};
	for (int i = 0; i < 14; i++) D(0x12C + 4 * i) = sync[i];
	D(0x120) = 0x0978786F; // Sync-Schwellen
	static const uint32_t masks[8] = {0x6969, 0x969696, 0, 0x999999, 0, 0xA5A5, 0xAAAA, 0xCCCC};
	for (int i = 0; i < 8; i++) D(0x350 + 4 * i) = masks[i];
	D(0x370) = 0xF0, D(0x374) = 0x1FF, D(0x378) = 0x10F, D(0x37C) = 0;
	D(0x380) = 0, D(VOICE_EMB_CTRL) = 0, D(0x38C) = 0;
	D(SYS_MASK) = 0x1187F;
	D(0x424) = 0x551010;
	D(0x428) = 0x900; // BS-Betrieb aus (Rücksetzwert)
	D(0x438) = 0;
	D(0x168) = 0x14;
	D(0x1B4) = 0x36B0; // Empfangsverzögerung 1,4 ms
	D(0x1B0) = 0x0BB800, D(0x10C) = 0x0BB800;
	D(0x13C) |= 1u << 31, D(0x144) |= 1u << 31; // MS- und BS-Sync erkennen
	D(0x14C) |= 1u << 31, D(0x154) |= 1u << 31; // TDMA-Direktsync 1/2 (ohne das nie erkannt)
	D(RF_MODE) = RF_MODE_VALUE;
	D(DEV_LIMITER) = 0xFF00;
	D(RF_CONTROL) = 0x00041F1A;
}

static void clear_requests(void) {
	D(INT_CLEAR) = INT_TS | (1u << 2);
	D(SYS_CLEAR) = D(SYS_LIST);
}

static void set_cc_any(int cc) {
	D(RF_MODE) &= ~RF_MODE_SYNC_AUTO; // erst die feste Schwelle, dann cc_opt = 1
	D(LOCAL_CC) = ((uint32_t)cc & 15u) | LOCAL_CC_ANY;
}

static void rx_restart(uint32_t now) {
	clear_requests();
	set_cc_any(cc_cur);
	D(WORK_MODE) = WM_FM; // über FM: setzt die DMR-Ablaufsteuerung zurück
	D(WORK_MODE) = WM_DMR;
	D(VOICE_EMB_CTRL) = 0x02;
	D(L2_CONTROL) = L2_PASSIVE;
	D(L2_SLOTON) = 0;
	D(L2_TXRX) = TXRX_RELEASE;
	D(L2_TXRX) = TXRX_RX;
	D(L2_SLOTON) = SLOTON_RXTX;
	voice_slots = 0;
	rx_any = 0, resync_pending = 0, resync_ms = now;
}

void dmr_hw_start(int cc) {
	dmr_init_once();
	cc_cur = cc;
	D(0x000) = 0x190;
	D(0x070) |= 1u << 31;
	D(0x070) &= ~((1u << 5) | (1u << 2));
	D(0x074) |= 0x41C3;
	D(0x084) = 3;
	D(0x080) &= ~(1u << 6); // FM-Wiedergabe aus
	D(0x560) = 0;		// FM_PTT aus
	vq_w = vq_r = 0;
	rx_restart(0);
	active = 1;
}

void dmr_hw_stop(void) {
	if (!active) return;
	D(L2_TXRX) = 0;
	D(L2_SLOTON) = 0;
	D(L2_CONTROL) = 0;
	clear_requests();
	D(WORK_MODE) = WM_FM;
	active = 0;
	voice_slots = 0;
}

int dmr_hw_active(void) { return active; }

int dmr_hw_voice_pop(uint8_t out[27]) {
	if (vq_r == vq_w) return 0;
	for (int i = 0; i < 27; i++) out[i] = vq[vq_r % VQ][i];
	vq_r++;
	return 1;
}

int dmr_hw_in_call(void) { return active && voice_slots != 0; }

// Ein Burst wurde entschlüsselt (Systemliste Bit 3): Art aus RX_TYPE_INFO, Sprache aus dem Sprachspeicher,
// Kopf/Ende aus dem Empfangsspeicher
static int rx_burst(struct dmr_hw_raw *r, uint32_t now) {
	uint32_t rti = D(RX_TYPE_INFO);
	r->st390 = rti;
	r->cc = (uint8_t)((rti >> 4) & 15u);
	unsigned vb = (rti >> 12) & 7u, dt = (rti >> 8) & 15u, sync = rti & 3u, cs = (rti >> 19) & 1u;
	if (vb >= 1 && vb <= 6) { // Sprachburst A..F
		uint8_t *q = vq[vq_w % VQ];
		for (int i = 0; i < 27; i++) q[i] = BUF8(VOICE_RAM + i);
		if (vq_w - vq_r < VQ) vq_w++;
		voice_slots |= (uint8_t)(1u << cs);
		voice_ms[cs] = now;
		rx_any = 1, last_rx_ms = now;
		r->n_voice++;
		return 0;
	}
	if (sync != 2 || dt > 10) return 0; // RC, unbekannt
	rx_any = 1, last_rx_ms = now;
	int ok;
	if (dt == 1 || dt == 2) // LC-Kopf / Ende: RS(12,9) und Golay
		ok = (rti & ((1u << 25) | (1u << 29))) == 0;
	else
		ok = 0;
	if (dt == 1 && ok) { // Sprach-LC-Kopf: Ruf beginnt, Sprache folgt auf diesem Schlitz
		for (int i = 0; i < 12; i++) r->lc[i] = BUF8(RX_RAM + i);
		voice_slots |= (uint8_t)(1u << cs);
		voice_ms[cs] = now;
		r->n_lc++;
		return DMR_HW_LC;
	}
	if (dt == 2 && ok) { // Ende
		for (int i = 0; i < 12; i++) r->lc[i] = BUF8(RX_RAM + i);
		voice_slots &= (uint8_t)~(1u << cs);
		r->n_lc++;
		return DMR_HW_LC | DMR_HW_END;
	}
	if ((dt == 1 || dt == 2) && !ok) r->n_err++;
	return 0;
}

#define TX_RAM 0x000u
#define L2_SEND_TYPE 0x418u
#define L2_ACTIVE 0xC3u
#define TXRX_TX 0x80u
#define ST_HDR 0x10u
#define ST_TERM 0x20u

void dmr_hw_tx_start(const uint8_t lc[9], int cc, uint32_t now) {
	if (!active) return;
	for (int i = 0; i < 9; i++) tx_lc[i] = lc[i];
	for (int i = 0; i < 9; i++) BUF8(TX_RAM + i) = lc[i];
	for (int i = 9; i < 12; i++) BUF8(TX_RAM + i) = 0;
	D(LOCAL_CC) = (uint32_t)cc & 15u; // Sende-Farbcode, ohne "jeder Farbcode"
	clear_requests();
	D(L2_CONTROL) = L2_ACTIVE; // wir geben den Schlitztakt vor
	D(L2_TXRX) = 0;
	tq_w = tq_r = 0;
	tx_state = TX_HDR, tx_turn = 1, tx_hdr = 0, tx_burst = 0, tx_end_req = 0;
	tx_tick_ms = now;
	voice_slots = 0;
}

int dmr_hw_tx_space(void) { return (int)(TQ - (tq_w - tq_r)); }

int dmr_hw_tx_voice(const uint8_t v[27]) {
	if (tq_w - tq_r >= TQ) return 0;
	for (int i = 0; i < 27; i++) tq[tq_w % TQ][i] = v[i];
	tq_w++;
	return 1;
}

void dmr_hw_tx_end(void) {
	if (tx_state == TX_HDR || tx_state == TX_VOICE) tx_end_req = 1;
}

int dmr_hw_tx_active(void) { return tx_state != TX_OFF; }

// Ein Sende-Zeitschlitz: jeder zweite gehört uns (Direktbetrieb, eigener Takt)
static void tx_tick(uint32_t now) {
	tx_tick_ms = now;
	if (tx_state == TX_DONE) { // Ende wie RadioFoundry 5.2a: passiver Takt, Empfang im nächsten Schlitz
		D(L2_CONTROL) = L2_PASSIVE;
		D(L2_TXRX) = TXRX_RX;
		D(LOCAL_CC) = ((uint32_t)cc_cur & 15u) | LOCAL_CC_ANY;
		tx_state = TX_OFF;
		rx_any = 0, resync_pending = 1, resync_ms = now;
		return;
	}
	tx_turn ^= 1;
	if (!tx_turn) {
		D(L2_TXRX) = 0;
		return;
	}
	if (tx_state == TX_HDR) {
		D(L2_SEND_TYPE) = ST_HDR;
		if (++tx_hdr >= 3) tx_state = tx_end_req ? TX_TERM : TX_VOICE;
	} else if (tx_state == TX_VOICE) {
		if (tx_burst == 0)
			for (int i = 0; i < 9; i++) BUF8(TX_RAM + i) = tx_lc[i]; // eingebettete LC ab Burst A
		if (tq_r != tq_w) {
			for (int i = 0; i < 27; i++) BUF8(VOICE_RAM + i) = tq[tq_r % TQ][i];
			tq_r++;
		} else {
			for (int i = 0; i < 27; i++) BUF8(VOICE_RAM + i) = ambe_silence[i % 9];
		}
		D(L2_SEND_TYPE) = 0x08u + ((uint32_t)tx_burst << 4);
		tx_burst = (tx_burst + 1) % 6;
		if (tx_end_req && tx_burst == 0) tx_state = TX_TERM; // Überrahmen fertig, dann Ende
	} else if (tx_state == TX_TERM) {
		for (int i = 0; i < 27; i++) BUF8(VOICE_RAM + i) = ambe_silence[i % 9];
		for (int i = 0; i < 9; i++) BUF8(TX_RAM + i) = tx_lc[i];
		for (int i = 9; i < 12; i++) BUF8(TX_RAM + i) = 0;
		D(L2_SEND_TYPE) = ST_TERM;
		tx_state = TX_DONE;
	}
	D(L2_TXRX) = TXRX_TX;
}

int dmr_hw_poll(struct dmr_hw_raw *r, uint32_t now) {
	if (!active) return 0;
	int ret = 0;
	if (tx_state != TX_OFF) { // Senden: nur der Sende-Zeitschlitz zählt
		uint32_t ts = D(INT_CLEAR) & INT_TS;
		if (ts) {
			D(INT_CLEAR) = ts;
			for (int b = 0; b < 2; b++)
				if (ts & (1u << b)) r->n_irq[b]++;
			if (ts & 1u) tx_tick(now);
		}
		uint32_t list = D(SYS_LIST);
		if (list) D(SYS_CLEAR) = list;
		if (tx_state != TX_OFF && now - tx_tick_ms > 200u) { // Takt steht: abbrechen wie RadioFoundry 3.3
			tx_state = TX_OFF;
			rx_restart(now);
			r->n_restart++;
		}
		r->r400 = D(L2_CONTROL), r->r404 = D(L2_SLOTON), r->r408 = D(L2_TXRX);
		return 0;
	}
	// Zeitschlitz-Unterbrechung: für den kommenden Schlitz entscheiden (Empfang, mit Sprachzugriff wo ein Ruf läuft)
	uint32_t ts = D(INT_CLEAR) & INT_TS;
	r->irq3b0 = ts;
	if (ts) {
		D(INT_CLEAR) = ts;
		for (int b = 0; b < 2; b++)
			if (ts & (1u << b)) r->n_irq[b]++;
		for (int s = 0; s < 2; s++)
			if ((voice_slots & (1u << s)) && now - voice_ms[s] > VOICE_LOST_MS) voice_slots &= (uint8_t)~(1u << s);
		if (!resync_pending) resync_pending = 1, resync_ms = now;
		uint32_t st = D(L2_STATUS);
		r->r41c = st;
		unsigned next = (st >> 30) & 1u;
		D(L2_TXRX) = (voice_slots & (1u << next)) ? TXRX_RX_VOICE : TXRX_RX;
	}
	// Systemliste: entschlüsselte Bursts, Late Entry (eingebettete LC), Schlitzfehler
	for (int n = 0; n < 4; n++) {
		uint32_t list = D(SYS_LIST);
		if (!list) break;
		D(SYS_CLEAR) = list;
		r->n_irq[2]++;
		if (list & ((1u << 3) | (1u << 5) | (1u << 6) | (1u << 16))) {
			if (!resync_pending) resync_pending = 1, resync_ms = now;
		}
		if (list & SYS_LATE_LC) {
			uint32_t info = D(RX_TYPE_INFO);
			if (!(info & RTI_CS)) {
				for (int i = 0; i < 9; i++) r->lc[i] = BUF8(RX_RAM + i);
				for (int i = 9; i < 12; i++) r->lc[i] = 0;
				r->n_late++;
				ret |= DMR_HW_LC;
			}
		}
		if (list & SYS_DEFRAME) ret |= rx_burst(r, now);
	}
	// Empfänger neu starten, wenn nach Empfang nichts mehr kommt oder der Schlitztakt veraltet ist
	if (resync_pending) {
		uint32_t quiet = now - (rx_any ? last_rx_ms : resync_ms);
		if (quiet > (rx_any ? RX_LOST_MS : RX_STALE_MS)) {
			if (voice_slots) ret |= DMR_HW_END;
			rx_restart(now);
			r->n_restart++;
		}
	}
	r->r400 = D(L2_CONTROL), r->r404 = D(L2_SLOTON), r->r408 = D(L2_TXRX);
	return ret;
}
