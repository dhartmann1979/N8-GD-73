<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Codeplug N8CP (ab Firmware 1.7.0)

Das CPS liest und schreibt den Codeplug der N8-Firmware per USB (gleiche Verbindung wie die Sonde, 1209:0001).
Umsetzung: Firmware `firmware/n8/cp.c` (Abbild) und `cp_store.c` (Datenflash, USB), CPS
`packages/n8_gd73/lib/src/codeplug.dart`. Alle Zahlen Little Endian, Texte ASCII mit 0 aufgefüllt.

## Abbild (höchstens 24 576 Byte)

| Offset | Länge | Feld |
|---|---|---|
| 0 | 4 | Kennung `N8CP` |
| 4 | 1 | Version 1 |
| 6 | 2 | Kopflänge 32 |
| 8 | 4 | Gesamtlänge |
| 12 / 14 | 2 / 2 | Offset / Länge Grundeinstellungen (Block N8S1, [einstellungsblock.md](einstellungsblock.md)) |
| 16 / 18 | 2 / 2 | Offset / Länge Kanalliste (N8C1) |
| 20 / 22 | 2 / 2 | Offset / Länge Kontakte (N8K1, [kontakte.md](kontakte.md)) |
| 28 | 2 | CRC-16/CCITT-FALSE über das ganze Abbild, dieses Feld als 0 gerechnet |

Offset und Länge 0 heißt: Abschnitt fehlt. Fehlt N8K1, nimmt die Firmware ihre eingebauten Sprechgruppen.

## Kanalliste N8C1

Kopf: `N8C1`, Version 1 (Byte 4), Anzahl (Byte 6–7, höchstens 200), dann je Kanal 36 Byte, am Ende CRC-16 über alles davor.

| Offset | Länge | Feld |
|---|---|---|
| 0 | 4 | Empfang in Hz |
| 4 | 4 | Senden in Hz, 0 = nur hören |
| 8 | 16 | Name |
| 24 | 1 | Bit 0: DMR |
| 25 | 1 | Farbcode 0–15 |
| 26 | 1 | Zeitschlitz 1, 2 (0 = beide) |
| 28 | 2 | Leistung in mW |
| 30 | 2 | CTCSS in 0,1 Hz, 0 = keiner |
| 32 | 4 | Sprechgruppe |

Die Firmware sendet nur auf Simplex-Kanälen (Senden = Empfang) im 70-cm-Band; Relaiskanäle sind dort nur zum Hören.
Ab 1.8.0 sendet die Firmware den CTCSS-Ton des Kanals (AT1846S wie das Original: 0x59 = 0x0992, 0x4A = Ton in
0,01 Hz, 0x4D = 0x5500, 0x4E = 0x2602) und begrenzt die Menüleistung auf die Leistung des Kanals (0 = keine Grenze).

## USB-Befehle (Anfrage cmd, seq, 0, 0, Argumente)

| Nr. | Name | Argumente | Antwort |
|---|---|---|---|
| 7 | CP_INFO | – | JEDEC-Kennung (4), Flashgröße (4), Basisadresse (4), Abbildlänge (4), Quelle (1: 0 eingebaut, 1 gespeichert), Bereich (1: 0 eigen, 1 frei, 2 fremd, 3 unbekannt), CP_MAX (2), letzter Fehler (1) |
| 8 | CP_READ | Offset (4), Anzahl (1, ≤ 56) | Bytes des aktuellen Abbilds |
| 9 | CP_WRITE | Offset (4), Anzahl (1, ≤ 48), 3 Füllbytes, Daten | – (in einen Zwischenspeicher) |
| 10 | CP_COMMIT | Länge (4) | Fehlercode (1): prüfen, löschen, schreiben, zurücklesen, übernehmen |
| 11 | DF_READ | Adresse (4), Anzahl (1, ≤ 56) | Datenflash roh (nur lesen) |

Fehlercodes: 1 Kennung, 2 Länge, 3 Prüfsumme, 4 N8S1, 5 N8C1, 6 N8K1, 7 Datenflash, 8 fremde Daten im Bereich,
9 Zurücklesen falsch.

## Ablage im Datenflash

Die Größe kommt aus der JEDEC-Kennung (Befehl 0x9F). Der Codeplug liegt in den **obersten 64 KB** (bei 2 MB ab
0x1F0000), im letzten 4-KB-Sektor davon steht die Besitzmarke `N8-GD-73 CP-AREA`. Beim ersten Schreiben muss der ganze
Bereich leer (0xFF) sein, sonst verweigert die Firmware (Fehler 8) und löscht nichts. Löschen und Schreiben unter
1 MB verweigert der Treiber grundsätzlich: der Abgleich ab Adresse 0 bleibt immer unberührt. Die Originalfirmware liest
nach unserer Analyse nur Adressen bis etwa 0x138000.

Beim Einschalten lädt die Firmware den gespeicherten Codeplug; ohne einen baut sie ihn aus ihren eingebauten Werten, so
dass „Vom Gerät laden“ immer etwas liefert. Ab 1.8.0 speichert das Gerät Änderungen aus dem Menü selbst in den
Einstellungsblock (siehe [einstellungsblock.md](einstellungsblock.md)).
