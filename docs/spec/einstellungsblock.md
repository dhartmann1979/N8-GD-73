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
| 5 | 1 | flags | Bit 0 Freifunk · Bit 1 reserviert (0) · Bit 2 Tastenton · Bit 3 Tastensperre automatisch · Bit 4 Akku sparen |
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
| 78 | 1 | Lautstärke (Gerätezustand) | 0 … 16 |
| 79 | 1 | Mikrofonstufe | 1 … 10 |
| 80 | 1 | FM-Ton | 0 C7000, 1 analog |
| 81 | 1 | Kontrast | 10 … 50 |
| 82 | 2 | zuletzt gewählter Kanal | ab 0 |
| 84 | 1 | Freifunk-Art | 0 FM, 1 DMR |
| 85 | 1 | Marke Gerätezustand | 0xA5 = Bytes 78–84 gültig (vom CPS: 0, das Gerät behält dann seinen Zustand) |
| 86 | 40 | reserviert | 0 |
| 126 | 2 | Prüfsumme | CRC-16/CCITT-FALSE (Polynom 0x1021, Start 0xFFFF) über Byte 0 … 125 |

Ein Block mit falscher Kennung, Version oder Prüfsumme wird verworfen; die Firmware nimmt dann ihre Standardwerte.
Neue Felder kommen in den reservierten Bereich, eine neue Version nur bei inkompatiblen Änderungen.

Ab Firmware 1.8.0 trägt das Gerät Änderungen aus Menü und Tasten (Betriebsart, Squelch, Licht, Leistung und den
Gerätezustand ab Byte 78) selbst in diesen Block ein und speichert ihn 5 s nach der letzten Änderung bzw. beim
Ausschalten im Datenflash (nur der erste 4-KB-Sektor des Codeplugs).
