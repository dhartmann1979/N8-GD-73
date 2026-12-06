<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Betriebsart AFU / Freifunk – Spezifikation für Firmware und CPS

Diese Regeln gelten gleich im CPS (`packages/n8_gd73/lib/src/freifunk.dart`, getestet in `test/freifunk_test.dart`) und
in der N8-Firmware. Weichen beide voneinander ab, ist das ein Fehler.

Das GD-73 ist ein UHF-Gerät. Anmeldefrei sendet es deshalb nur auf PMR446.

## Betriebsarten

| Betriebsart | Statuszeile | Senden | Empfangen |
|---|---|---|---|
| Amateurfunk | `AFU` | alle Frequenzen im Sendebereich des Geräts, alle Leistungsstufen – auf den PMR446-Kanälen mit deren Grenzen | überall |
| Freifunk | `FREI` | nur auf den 16 PMR446-Kanälen, mit deren Grenzen | überall |

Auch im Amateurfunk gelten auf den PMR446-Kanälen deren Grenzen: Die Amateurfunk-Zulassung deckt diese Frequenzen
nicht ab.

## PMR446

| Kanäle | Kanalbreite | Modulation | höchstens | Quelle |
|---|---|---|---|---|
| 16: 446,00625 + n × 0,0125 MHz (n = 0…15) | 12,5 kHz | FM und DMR (DMR446, Tier I) | 500 mW ERP | BNetzA Vfg. 53/2020 |

Nur Handfunkgeräte, keine Relais, Links oder Gateways, kein Dauersenden (180 s).
Die 6,25-kHz-Kanäle von dPMR446 passen nicht zu DMR (12,5 kHz); die Firmware sendet dort nicht.

## Entscheidung beim Senden

Für jede Aussendung (PTT, Antworten, Baken, Kennung) prüft die Firmware in dieser Reihenfolge:

1. Frequenz im Sendebereich des Geräts? Sonst gesperrt.
2. Liegt die Frequenz in 446,0–446,2 MHz?
   - **Nein:** in AFU erlaubt mit der gewählten Stufe; in Freifunk gesperrt („Freifunk: nur PMR446“).
   - **Ja:** nur genau auf einem der 16 Kanäle, nur mit 12,5 kHz, FM oder DMR. Leistung: die höchste Stufe des Geräts,
     die nicht über 500 mW liegt; ist die gewählte Stufe kleiner, bleibt sie.
3. Sendezeitbegrenzung: auf PMR446 höchstens 180 s, auch wenn in den Grundeinstellungen mehr oder „aus“ steht.

Die Leistungstaste bietet auf einem PMR446-Kanal nur die erlaubten Stufen an.

## Menü am Funkgerät

| Eintrag | Wirkung |
|---|---|
| Menü › Betriebsart › Amateurfunk / Freifunk | schaltet sofort um, speichert in den Einstellungen (Bit 0 von `flags`, siehe [einstellungsblock.md](einstellungsblock.md)) |
| Statuszeile | `AFU` in N8-Blau, `FREI` in Grün |
| PTT gesperrt | Meldung mit dem Grund, kurzer Fehlerton |

## Geräte

| Gerät | Sendebereich | Leistungsstufen | PMR446 |
|---|---|---|---|
| GD-73A | 406,1–470 MHz | 0,5 W, 2 W | 0,5 W |
| GD-73E | PMR446 | 0,5 W | 0,5 W |

Die Leistungsstufen sind die des Herstellers. Feinere Stufen (z. B. 100 mW, 250 mW, 1 W) kommen mit der Kalibrierung
in der N8-Firmware; die Regeln oben bleiben gleich.

## Verhältnis zu N8-GD-88

Das N8-GD-88 (VHF/UHF) kennt zusätzlich Freenet und den Grenzstreifen. Beim GD-73 entfallen beide; Menüpunkt,
Codeplug-Schlüssel und Einstellungsbit dafür gibt es hier nicht.
