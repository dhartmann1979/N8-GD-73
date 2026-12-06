<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Betriebsart AFU / Freifunk – Spezifikation für Firmware und CPS

Diese Regeln gelten gleich im CPS (`packages/n8_gd73/lib/src/freifunk.dart`, getestet in `test/freifunk_test.dart`) und
in der N8-Firmware. Weichen beide voneinander ab, ist das ein Fehler.

## Betriebsarten

| Betriebsart | Statuszeile | Senden | Empfangen |
|---|---|---|---|
| Amateurfunk | `AFU` | alle Frequenzen im Sendebereich des Geräts, alle Leistungsstufen – auf PMR446/Freenet-Kanälen mit deren Grenzen | überall |
| Freifunk | `FREI` | nur auf PMR446- und Freenet-Kanälen, mit deren Grenzen | überall |

Auch im Amateurfunk gelten auf den anmeldefreien Kanälen deren Grenzen: Die Amateurfunk-Zulassung deckt diese
Frequenzen nicht ab.

## Anmeldefreie Bänder

| Band | Kanäle | Kanalbreite | Modulation | höchstens | Quelle |
|---|---|---|---|---|---|
| PMR446 | 16: 446,00625 + n × 0,0125 MHz (n = 0…15) | 12,5 kHz | FM und DMR (DMR446, Tier I) | 500 mW ERP | BNetzA Vfg. 53/2020 |
| Freenet | 6: 149,0250 · 149,0375 · 149,0500 · 149,0875 · 149,1000 · 149,1125 MHz | 12,5 kHz | FM und DMR | 1 W ERP, im 10-km-Grenzstreifen zu Belgien/Polen 0,5 W | BNetzA Vfg. 45/2025 (01.10.2025–30.09.2035) |

Für beide gilt: nur Handfunkgeräte, keine Relais, Links oder Gateways, kein Dauersenden. Die Bundesnetzagentur sieht
180 s als Dauersenden an (Vfg. 45/2025 mit Verweis auf ETSI EN 303 405).

Die 6,25-kHz-Kanäle von Freenet und dPMR446 sind nur digital nutzbar und passen nicht zu DMR (12,5 kHz); die Firmware
sendet dort nicht.

## Entscheidung beim Senden

Für jede Aussendung (PTT, Antworten, Baken, Kennung) prüft die Firmware in dieser Reihenfolge:

1. Frequenz im Sendebereich des Geräts? Sonst gesperrt.
2. Liegt die Frequenz in einem anmeldefreien Band (Bandgrenzen siehe oben)?
   - **Nein:** in AFU erlaubt mit der gewählten Stufe; in Freifunk gesperrt („Freifunk: nur PMR446/Freenet“).
   - **Ja:** nur genau auf einem Kanal, nur mit 12,5 kHz, nur mit erlaubter Modulation. Leistung: die höchste Stufe des
     Geräts, die nicht über der Grenze liegt; ist die gewählte Stufe kleiner, bleibt sie. Gibt es keine solche Stufe,
     ist gesperrt.
3. Sendezeitbegrenzung: auf anmeldefreien Kanälen höchstens 180 s, auch wenn in den Grundeinstellungen mehr oder „aus“
   steht.

Die Leistungstaste bietet auf einem anmeldefreien Kanal nur die erlaubten Stufen an.

## Menü am Funkgerät

| Eintrag | Wirkung |
|---|---|
| Menü › Betriebsart › Amateurfunk / Freifunk | schaltet sofort um, speichert in den Einstellungen (Bit 0 von `flags`, siehe [einstellungsblock.md](einstellungsblock.md)) |
| Menü › Betriebsart › Grenzstreifen BE/PL | Freenet 0,5 W statt 1 W (Bit 1) |
| Statuszeile | `AFU` in N8-Blau, `FREI` in Grün |
| PTT gesperrt | Meldung mit dem Grund, kurzer Fehlerton |

## Geräte

| Gerät | Sendebereich | Leistungsstufen | PMR446 | Freenet |
|---|---|---|---|---|
| GD-73A | 406,1–470 MHz | 0,5 W, 2 W | 0,5 W | nicht möglich (UHF-Gerät) |
| GD-73E | PMR446 | 0,5 W | 0,5 W | nicht möglich |

Die Leistungsstufen sind die des Herstellers. Feinere Stufen (z. B. 100 mW, 250 mW, 1 W) kommen mit der Kalibrierung
in der N8-Firmware; die Regeln oben bleiben gleich.

## Gleichstand mit N8-GD-88

Seit N8-GD-88 v26.12b13 entscheidet die Freifunk-Sperre dort genauso: Freenet FM und DMR, Grenzstreifen mit 500 mW
(Menü *Einstellungen › Sprechen & Hören › Grenzstreifen BE/PL*, Codeplug-Schlüssel 0x000B), Umschalten AFU/Freifunk am
Gerät und im CPS. Die N8-GD-73-Firmware übernimmt diese Umsetzung (`core/radio/freifunk.c`), wenn sie auf der
N8-GD-88-Codebasis aufsetzt.
