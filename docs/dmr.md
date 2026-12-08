<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Copyright (c) 2026 Die N8schicht -->
# DMR in der N8-GD-73-Firmware

Wunsch von Daniel (08.12.2026): DMR-Teil mit **ID-Kontakten**, **Sprechgruppenliste**, Anzeige des **Talker Alias**,
wenn ihn der Rufer mitsendet, und **Position, Geschwindigkeit und Richtung**, wenn inband GPS (DMR-APRS) mitkommt.

> [!IMPORTANT]
> **Stand Firmware 0.8: Anzeige und Protokollschicht fertig, Funkteil fehlt noch.** Alles, was aus empfangenen
> DMR-Daten eine Anzeige macht, ist gebaut und am PC getestet (`make -C firmware/n8 test`). Noch nicht gebaut sind
> der DMR-Basisband-Teil des HR_C7000 (Bursts empfangen, Sync, FEC) und der Vocoder auf dem Gerät. Am Gerät zeigt
> 0.8 deshalb auf DMR-Kanälen nur die Ruhe-Anzeige mit Sprechgruppe, Zeitschlitz und Farbcode. Gesendet wird auf
> DMR-Kanälen nicht.

## Bildschirme (Simulator)

| | |
|---|---|
| ![DMR Ruhe](screenshots/firmware/14-dmr-ruhe.png) | ![DMR Ruf](screenshots/firmware/15-dmr-ruf.png) |
| Ruhe auf einem DMR-Kanal: Ziel-TG, Chips TS / CC / Leistung | Ruf von einem bekannten Kontakt: Rufzeichen groß, Name, Ziel-TG, ID und Rufdauer |
| ![Talker Alias](screenshots/firmware/16-dmr-alias.png) | ![Position](screenshots/firmware/17-dmr-position.png) |
| Unbekannte ID, aber Talker Alias gesendet: erstes Wort als Rufzeichen, Rest als Name | Mit GPS-Info: Locator, Geschwindigkeit und Richtung in der Fußzeile |
| ![Zuletzt](screenshots/firmware/18-dmr-zuletzt.png) | ![Kontakte](screenshots/firmware/12-kontakte.png) |
| Nach dem Ruf: „Zul.“ mit Rufzeichen und Sekunden seitdem | Menü › Kontakte: Rufzeichen, Name, ID |
| ![Sprechgruppen](screenshots/firmware/13-sprechgruppen.png) | ![Menü](screenshots/firmware/06-menue.png) |
| Menü › Sprechgruppen | Menü mit den neuen Einträgen |

**Wer ruft?** Die Anzeige nimmt zuerst den Kontakt aus der Liste (Rufzeichen + Name), sonst den Talker Alias (erstes
Wort = Rufzeichen, Rest = Name), sonst nur die ID. Das Ziel erscheint als „→TG 262 Deutschland“ (Name aus der
Sprechgruppenliste) oder bei Einzelrufen als „→“ mit Rufzeichen bzw. ID.

## Protokollschicht (`firmware/n8/dmr.c`)

Eigene Umsetzung nach ETSI TS 102 361-1/-2, ohne Hardwarezugriff, läuft auch im Simulator und in den Tests.

| Teil | Was die Firmware macht |
|---|---|
| Full LC, FLCO 0 / 3 | Gruppen- bzw. Einzelruf: Ziel (24 Bit), Quelle (24 Bit). Neuer Rufer setzt Alias und Position zurück. |
| Talker Alias, FLCO 4–7 | Kopf (Format, Länge) und drei Blöcke; die Reihenfolge ist egal. Formate 7 Bit, ISO 8 Bit (ä ö ü), UTF-8 und UTF-16 (nur ASCII und Umlaute). Leerzeichen am Ende werden abgeschnitten. |
| GPS-Info, FLCO 8 | Fehlerklasse (3 Bit), Länge (25 Bit) und Breite (24 Bit) in Mikrograd, daraus der Maidenhead-Locator (6 Stellen). |
| Bewegung | Aus zwei Positionen mit mindestens 5 s Abstand: Strecke und Richtung (Näherung für kurze Strecken), daraus km/h und Himmelsrichtung (N, NO, O … NW). |
| Embedded LC | Vier 32-Bit-Fragmente aus den Bursts B–E zu 72 Bit LC zusammensetzen, Prüfsumme (Summe der Bytes mod 31) und Spaltenparität prüfen. Die Hamming-Bits werden noch nicht ausgewertet. |

**Noch am echten Signal zu prüfen:** die Bitlage der Embedded-LC-Matrix und des Talker Alias im Format 7 Bit. Beides
ist nach der Norm gebaut und mit eigenen Testdaten geprüft, aber noch nicht mit einer Aufnahme von einem echten
Gerät.

## Kontakte und Sprechgruppen (`firmware/n8/contacts.c`)

Ein Datenblock „N8K1“ mit bis zu 600 Kontakten und 64 Sprechgruppen, nach ID sortiert, gesucht wird binär. Das Format
steht in [spec/kontakte.md](spec/kontakte.md). Das CPS schreibt den Block später ins Gerät. Bis dahin bringt die
Firmware fünf Sprechgruppen mit: 9 Lokal, 91 Weltweit, 92 Europa, 262 Deutschland, 9990 Echo.

## Was noch fehlt

1. **DMR-Basisband des HR_C7000:** in der Originalfirmware nachsehen, wie Empfang (Sync, Zeitschlitz, Farbcode,
   Bursts) eingerichtet wird, und am Gerät messen. Erst dann kommen echte Daten in `dmr_lc()` und `ui_dmr()`.
2. **Vocoder:** der N8schicht-Vocoder (siehe unten) muss für den Mikrocontroller umgebaut werden.
3. **Kontaktliste per CPS** schreiben (USB-Befehl und Ablage im Datenflash).
4. **DMR senden** (eigene ID, Talker Alias und Position mitsenden), erst nach Freigabe und nur in eine Dummy-Last.

## Vocoder und Lizenz

Daniel hat am 08.12.2026 entschieden: **`firmware/n8` steht ab 0.8 unter GPL-3.0-or-later**, damit der Vocoder der
N8schicht in die Firmware darf. App, CPS und Werkzeuge bleiben MIT.

- Quelle: Repo **N8Crosslink**, Ordner `third_party/n8schicht-vocoder` (GPL-3.0-or-later, C++17, Ableger von
  DroidStar/mbelib). C-Schnittstelle in `ambe2.h` (`ambe2_decoder_new`, `ambe2_decode_packed` …).
- Für das Gerät nötig: ohne `std::vector` und `new` (feste Puffer im SRAM), ohne Gleitkomma-Bibliothek oder mit
  Festkomma, Laufzeit je 20-ms-Rahmen auf dem CK803S messen.
- Ausgabe dann über den Codec des HR_C7000, der für FM schon eingerichtet ist (siehe [firmware.md](firmware.md)).
