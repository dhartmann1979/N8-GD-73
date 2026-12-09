// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Basisband im HR_C7000 als Schicht-2-Modem (Register ab SYS + 0x100, Empfangsspeicher 0x160004B0,
// Sprachspeicher 0x16000960). Ablauf nach RadioFoundry (MIT), ohne Unterbrechungen abgefragt: docs/dmr.md.
#pragma once
#include <stdint.h>

struct dmr_hw_raw {
	uint32_t st390;	 // RX_TYPE_INFO des letzten Bursts (Bits 7:4 Farbcode, 14:12 Sprachburst, 11:8 Datentyp)
	uint32_t irq3b0; // zuletzt gesehene Zeitschlitz-Bits (0x3B0 Bits 0/1)
	uint32_t r41c, r400, r404, r408;
	uint32_t n_irq[4]; // gezählt: [0] TX-Schlitz, [1] RX-Schlitz, [2] Systemliste, [3] frei
	uint32_t n_lc, n_err, n_voice, n_late, n_restart;
	uint32_t v_bursts, v_frames, v_err; // Sprache: geholte Bursts, dekodierte Rahmen, davon mit Fehlern (main.c)
	uint8_t lc[12]; // zuletzt gelesene LC (9 Byte + 3 Byte Prüfteil)
	uint8_t cc;	// Farbcode des letzten Bursts
};

#define DMR_HW_LC 1  // neue LC in raw->lc (Kopf, Ende oder eingebettet)
#define DMR_HW_END 2 // Ruf zu Ende (Endburst oder Empfang abgerissen)

// Empfang einschalten: cc Farbcode (0..15; angenommen wird jeder Farbcode, cc ist der eigene).
void dmr_hw_start(int cc);
void dmr_hw_stop(void);
int dmr_hw_active(void);
// Oft aufrufen (mindestens alle paar ms): reagiert auf Zeitschlitz und entschlüsselte Bursts. Liefert DMR_HW_*-Bits.
int dmr_hw_poll(struct dmr_hw_raw *r, uint32_t now);
// Nächster empfangener Sprachburst (27 Byte), 0 wenn keiner wartet.
int dmr_hw_voice_pop(uint8_t out[27]);
// 1, solange auf einem Schlitz ein Ruf mit Sprache läuft.
int dmr_hw_in_call(void);

// ───── Senden (ab 1.9.0, nach RadioFoundry modem-hrc7000.md 6.1-6.3, ungetestet) ─────
// Start: LC (9 Byte: FLCO, FID, Dienste, Ziel 3, Quelle 3) und Sende-Farbcode. Danach je Sprachburst 27 Byte über
// dmr_hw_tx_voice nachliefern (sonst Stille). dmr_hw_tx_end sendet den Endburst; dmr_hw_tx_done meldet das Ende.
void dmr_hw_tx_start(const uint8_t lc[9], int cc, uint32_t now);
int dmr_hw_tx_voice(const uint8_t v[27]); // 1 = angenommen, 0 = Puffer voll
int dmr_hw_tx_space(void);		  // freie Plätze für Sprachbursts
void dmr_hw_tx_end(void);
int dmr_hw_tx_active(void); // 1 vom Start bis nach dem Endburst
