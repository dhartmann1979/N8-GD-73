// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Tests der DMR-Protokollschicht am PC: make -C firmware/n8 test
#include <stdio.h>
#include <string.h>
#include "../contacts.h"
#include "../dmr.h"

static int fails;
#define CHECK(c) do { if (!(c)) { printf("FEHLER %s:%d: %s\n", __FILE__, __LINE__, #c); fails++; } } while (0)

int main(void) {
	struct dmr_call c;
	memset(&c, 0, sizeof c);
	uint8_t lc[9], f[4][4], back[9];

	// Sprach-LC: Gruppenruf TG 262 von 2621234
	dmr_lc_voice(lc, 1, 262, 2621234);
	dmr_lc(&c, lc, 1000);
	CHECK(c.active && c.group && c.dst == 262 && c.src == 2621234);

	// Embedded LC: hin und zurück, Bitfehler wird erkannt
	dmr_emb_lc_build(lc, f);
	CHECK(dmr_emb_lc(f, back) && memcmp(lc, back, 9) == 0);
	f[1][2] ^= 0x10;
	CHECK(!dmr_emb_lc(f, back));

	// Talker Alias, 7-Bit-Format, über alle vier Blöcke
	uint8_t ta[4][9];
	int n = dmr_lc_ta(ta, "DL1ABC Daniel JO41or");
	CHECK(n == 3);
	for (int i = n - 1; i >= 0; i--) dmr_lc(&c, ta[i], 1100); // Reihenfolge egal
	CHECK(strcmp(c.alias, "DL1ABC Daniel JO41or") == 0);
	n = dmr_lc_ta(ta, "DO1XYZ");
	CHECK(n == 1);
	dmr_lc(&c, ta[0], 1200);
	CHECK(strcmp(c.alias, "DO1XYZ") == 0);
	// nur der Kopf eines langen Alias: Anfang lesbar
	n = dmr_lc_ta(ta, "DB0ABC Relais Hoexter");
	dmr_lc(&c, ta[0], 1300);
	CHECK(strcmp(c.alias, "DB0ABC") == 0); // Kopf trägt 7 Zeichen, Leerzeichen am Ende entfällt

	// GPS-Info: 51,729 N, 9,208 E
	dmr_lc_gps(lc, 51729000, 9208000, 1);
	dmr_lc(&c, lc, 2000);
	CHECK(c.has_pos && c.pos_err == 1);
	CHECK(c.lat_e6 > 51728980 && c.lat_e6 < 51729020 && c.lon_e6 > 9207980 && c.lon_e6 < 9208030);
	char loc[7];
	dmr_locator(c.lat_e6, c.lon_e6, loc);
	CHECK(strcmp(loc, "JO41or") == 0);
	printf("Locator %s, Position %ld %ld\n", loc, (long)c.lat_e6, (long)c.lon_e6);
	// 10 s später 140 m weiter nach Westen: etwa 50 km/h, Richtung W
	dmr_lc_gps(lc, 51729000, 9208000 - 2010, 1);
	dmr_lc(&c, lc, 12000);
	CHECK(c.has_motion);
	printf("Bewegung %u km/h, %u Grad %s\n", c.speed_kmh, c.course_deg, dmr_compass(c.course_deg));
	CHECK(c.speed_kmh >= 45 && c.speed_kmh <= 56);
	CHECK(c.course_deg >= 265 && c.course_deg <= 275);
	CHECK(strcmp(dmr_compass(c.course_deg), "W") == 0);
	uint16_t b;
	uint32_t d = dmr_distance_m(51729000, 9208000, 51829000, 9208000, &b);
	CHECK(d > 11000 && d < 11250 && (b < 2 || b > 358));

	// neuer Ruf eines anderen Rufers: Alias und Position weg
	dmr_lc_voice(lc, 0, 2621234, 2629999);
	dmr_lc(&c, lc, 20000);
	CHECK(!c.group && c.src == 2629999 && c.alias[0] == 0 && !c.has_pos);

	// Kontakte und Sprechgruppen
	static const struct contact cs[] = {{1234567, "DN9AAA", "Muster"}, {2621001, "DN9BBB", "Beispiel"}};
	static const struct talkgroup ts[] = {{9, "Lokal"}, {262, "Deutschland"}};
	static uint8_t blk[256];
	uint32_t len = contacts_build(blk, sizeof blk, cs, 2, ts, 2);
	CHECK(len == 12 + 48 + 40 + 2);
	CHECK(contacts_load(blk, len));
	CHECK(contacts_count() == 2 && talkgroups_count() == 2);
	CHECK(contact_find(2621001) && strcmp(contact_find(2621001)->call, "DN9BBB") == 0);
	CHECK(!contact_find(2621002));
	CHECK(talkgroup_find(262) && strcmp(talkgroup_find(262)->name, "Deutschland") == 0);
	blk[20] ^= 1;
	CHECK(!contacts_load(blk, len)); // CRC falsch
	contacts_defaults();
	CHECK(contacts_count() == 0 && talkgroup_find(9990));

	printf(fails ? "%d Fehler\n" : "alle DMR-Tests gut\n", fails);
	return fails != 0;
}
