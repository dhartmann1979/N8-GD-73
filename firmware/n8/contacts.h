// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// DMR-Kontakte (ID -> Rufzeichen, Name) und Sprechgruppen (TG -> Name). Format des Blocks "N8K1", wie ihn das CPS
// später ins Gerät schreibt: docs/spec/kontakte.md. Ohne Hardware, läuft auch im Simulator.
#pragma once
#include <stdint.h>

#define CT_CALL 8
#define CT_NAME 12
#define TG_NAME 16

struct contact {
	uint32_t id;
	char call[CT_CALL + 1];
	char name[CT_NAME + 1];
};
struct talkgroup {
	uint32_t id;
	char name[TG_NAME + 1];
};

// Block laden (prüft Kennung, Version, Längen, CRC). Liefert 1 bei Erfolg; sonst bleiben die Listen leer bzw. die
// eingebauten Sprechgruppen.
int contacts_load(const uint8_t *blk, uint32_t len);
int contacts_check(const uint8_t *blk, uint32_t len); // nur prüfen, 1 = in Ordnung
void contacts_defaults(void); // eingebaute Sprechgruppen, keine Kontakte

int contacts_count(void);
int talkgroups_count(void);
const struct contact *contact_at(int i);
const struct talkgroup *talkgroup_at(int i);
const struct contact *contact_find(uint32_t id);	 // binäre Suche, NULL wenn unbekannt
const struct talkgroup *talkgroup_find(uint32_t id);

// Für CPS-Tests und den Simulator: Block bauen. Liefert die Länge.
uint32_t contacts_build(uint8_t *out, uint32_t max, const struct contact *c, int nc, const struct talkgroup *t, int nt);
uint16_t crc16_ccitt(const uint8_t *p, uint32_t n);
