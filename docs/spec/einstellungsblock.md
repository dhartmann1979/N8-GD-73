<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Einstellungsblock N8S1 (128 Byte)

Die Grundeinstellungen, wie das CPS sie an die N8-Firmware übergibt und wie die Firmware sie im Flash ablegt.
Umsetzung im CPS: `Grundeinstellungen.toBlock()` / `fromBlock()` in `packages/n8_gd73/lib/src/settings.dart`.
Alle Zahlen Little Endian, Texte ASCII, mit 0 aufgefüllt.

| Offset | Länge | Feld | Werte |
|---|---|---|---|
| 0 | 4 | Kennung | `N8S1` |
| 4 | 1 | Version | 1 |
| 5 | 1 | flags | Bit 0 Freifunk · Bit 1 Grenzstreifen BE/PL · Bit 2 Tastenton · Bit 3 Tastensperre automatisch · Bit 4 Akku sparen |
| 6 | 1 | Gerät | 0 GD-73A, 1 GD-73E |
| 7 | 1 | Sprache | 0 Deutsch, 1 Englisch |
| 8 | 4 | DMR-ID | 0 … 16 777 215 |
| 12 | 8 | Rufzeichen | A–Z, 0–9, / |
| 20 | 16 | Gerätename | |
| 36 | 16 | Startzeile 1 | |
| 52 | 16 | Startzeile 2 | |
| 68 | 2 | Leistung | mW, eine Stufe des Geräts |
| 70 | 1 | Squelch | 0 … 9 |
| 71 | 1 | VOX | 0 aus, 1 … 10 |
| 72 | 2 | Sendezeitbegrenzung | Sekunden, 0 aus (auf anmeldefreien Kanälen trotzdem höchstens 180) |
| 74 | 2 | Beleuchtung | Sekunden, 0 immer an |
| 76 | 1 | DMR-Farbcode | 0 … 15 |
| 77 | 1 | Zeitschlitz | 1, 2 |
| 78 | 48 | reserviert | 0 |
| 126 | 2 | Prüfsumme | CRC-16/CCITT-FALSE (Polynom 0x1021, Start 0xFFFF) über Byte 0 … 125 |

Ein Block mit falscher Kennung, Version oder Prüfsumme wird verworfen; die Firmware nimmt dann ihre Standardwerte.
Neue Felder kommen in den reservierten Bereich, eine neue Version nur bei inkompatiblen Änderungen.
