<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Copyright (c) 2026 Die N8schicht -->
# DMR in der N8-GD-73-Firmware

Wunsch von Daniel (08.12.2026): DMR-Teil mit **ID-Kontakten**, **Sprechgruppenliste**, Anzeige des **Talker Alias**,
wenn ihn der Rufer mitsendet, und **Position, Geschwindigkeit und Richtung**, wenn inband GPS (DMR-APRS) mitkommt.

> [!IMPORTANT]
> **Stand Firmware 0.9: erster Empfangstest.** Die Anzeige und die Protokollschicht sind fertig und am PC getestet
> (`make -C firmware/n8 test`). Neu in 0.9: Auf DMR-Kanälen stellt die Firmware den AT1846S und das DMR-Basisband
> des HR_C7000 so ein wie die Originalfirmware und liest die empfangene Link Control. Ob das am Gerät schon
> klappt, zeigt **Menü › DMR-Test** (Rohwerte, siehe unten). Sprache gibt es noch nicht (Vocoder fehlt),
> der Lautsprecher bleibt auf DMR-Kanälen zu. Gesendet wird auf DMR-Kanälen nicht.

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

## Basisband im HR_C7000 (nachgesehen am 08.12.2026)

In der Originalfirmware v1.06 nachgesehen, nur gelesen, alles selbst neu geschrieben (`firmware/n8/dmr_hw.c`).

**Lage:** Anders als beim HR_C6000 (GD-77, eigener Chip am SPI) liegt das DMR-Basisband im HR_C7000 als 32-Bit-
Register im Systembereich ab **0x11000100**, die Empfangsdaten in einem Byte-Puffer ab **0x160004B0**, die Sendedaten
ab **0x16000000**. Der Codec (Byte-Register ab 0x16000900) und der Tonpuffer (0x16000980, 64 Byte) gehören zum
selben Block.

| Adresse (SYS +) | Was die Originalfirmware dort macht | Unsere Deutung |
|---|---|---|
| 0x000, 0x070, 0x074, 0x084 | 0x000 = 0x190; 0x070 Bit 31 an, Bits 5 und 2 aus; 0x074 |= 0x41C3; 0x084 = 3 | Takt/Freigabe des Blocks (die Firmware merkt sich die alten Werte und schreibt sie beim Verlassen des DMR-Kanals zurück) |
| 0x100 | 0x6E bzw. 0x6A (Direktbetrieb), in Sonderfällen 0x22 | Betriebsart (wie Register 0x10 beim HR_C6000: DMR, Tier 2, Zeitschlitze) |
| 0x104, 0x10C, 0x110, 0x168, 0x1B0, 0x1B4 | Bitfolge beim Einschalten, 0x1B0 = 0x10C = 0xBB800, 0x1B4 = 14000 | Takt/Filter des Demodulators |
| 0x120 | 0x0978786F | unbekannt, fester Wert |
| 0x12C … 0x160 | 14 Worte: die 48-Bit-Synchronwörter in 24-Bit-Hälften (MS-Daten, MS-RC, BS-Daten, Direkt TS1/TS2), Bit 31 schaltet ein Wort scharf | Synchronwort-Erkennung |
| 0x350 … 0x380 | feste Muster (0x6969, 0x969696, 0x999999, 0xA5A5, 0xAAAA, 0xCCCC, 0xF0, 0x1FF, 0x10F) | unbekannt |
| 0x384 | Farbcode in Bits 3:0, Bit 8 je nach Kanaleinstellung | eigener Farbcode, Bit 8 vermutlich „jeden Farbcode annehmen“ |
| 0x390 | wird nach jedem Burst gelesen: Bits 7:4 Farbcode, Bit 25 bricht die Auswertung ab | Empfangsstatus |
| 0x39C | 0x1187F, später 0x1007F | Unterbrechungen freigeben |
| 0x3B0 | Bits 0–3 werden in den Unterbrechungen 62–65 gesetzt (quittiert) | Unterbrechungsstatus |
| 0x400, 0x404, 0x408 | 0x400 = 0xC4 (Bit 4 bleibt), 0x404 |= 0x11, 0x408 = 0x40; beim Schließen 0x408 Bit 22/23 | Zeitschlitz-Steuerung, „im nächsten Schlitz empfangen“ |
| 0x418 | (Folgenummer << 4) | 8 beim Senden | Datentyp des nächsten Sendebursts |
| 0x41C | wird bei Zeitschlitzwechseln gelesen | Zeitschlitz-/Zeitbasis-Status |

**Empfangspuffer (0x160004B0 + Versatz):** 0 = Link Control (9 Byte + 3 Byte Prüfteil), 43 = 5 Byte (später
Einstieg/Embedded LC), 48 = 36 Byte Daten, 54/57 und 102/105 = je 27 Byte Sprache (drei AMBE-Rahmen à 9 Byte).

**AT1846S auf DMR-Kanälen:** 41 = 470F, 44 = 0AD1, 58 = BCFD (alle NF-Filter aus), 33 = 45F5, 3A = 00C9, 0x30 bleibt
auf 0x4026 (NF aus). Zurück auf FM: 58 = 8405, 33 = 44A5.

**Menü › DMR-Test** zeigt die Rohwerte: 0x390, 0x41C, 0x404/0x408, die Zahl der Unterbrechungen je Bit 0–3, gelesene
LCs und Fehler, den Farbcode aus 0x390 und die ersten 9 Byte des LC-Puffers. Bitte auf einem DMR-Kanal mit einem
bekannten Signal (Relais oder Hotspot) fotografieren.

**Test mit Firmware 0.9 (bitte in dieser Reihenfolge):**

1. Firmware 0.9 schreiben, normal einschalten, auf Kanal 4 „DMR DIREKT“ (433,450 MHz, dazu ein zweites DMR-Gerät
   mit Farbcode 1 auf dieser Frequenz) oder Kanal 6 „RELAIS DMR“ (439,100 MHz) schalten. Läuft das Gerät weiter (Tasten, Display, USB)? Falls es hängt oder USB verschwindet:
   aus, mit PTT einschalten, zurück auf 0.8.
2. Menü › DMR-Test öffnen, während das Relais/der Hotspot sendet. Zählen die IRQ-Werte hoch? Ändert sich 0x390?
   Foto machen.
3. Wieder auf die Hauptanzeige: erscheint bei einem Ruf ein Rufzeichen bzw. eine ID?
4. Auf einen FM-Kanal zurückschalten: ist FM-Empfang wie vorher?

![DMR-Test](screenshots/firmware/19-dmr-test.png)

## Empfang ab 1.6.0: Schicht-2-Modem nach RadioFoundry

Ab Firmware 1.6.0 steuert `firmware/n8/dmr_hw.c` das Basisband so, wie es
[RadioFoundry](https://github.com/RadioFoundry/RadioFoundry) (MIT) auf seinen HR_C7000-Geräten tut. Dort ist der
Ablauf an mehreren Funkgeräten gemessen (`docs/spec/modem-hrc7000.md` 2, 4, 5). Übernommen und für unsere
Hauptschleife ohne Unterbrechungen angepasst (Lizenzhinweis in `firmware/n8/THIRD_PARTY.md`):

- **Grundeinstellung einmal:** Synchronwörter, Schwellen, CRC/RS-Masken, Systemunterbrechungen 0x39C = 0x1187F,
  RF_MODE 0x104 = 0x03269860, RF_CONTROL 0x110 = 0x00041F1A, Empfangsverzögerung 0x1B4 = 0x36B0, die
  Freigabebits (Bit 31) auch für die **TDMA-Direktsynchronwörter** 1 und 2 (ohne sie erkennt der Chip Direktbetrieb
  mit TDMA-Sync nie).
- **Jeder Farbcode:** LOCAL_CC 0x384 Bit 8 und RF_MODE Bit 12 aus (feste Sync-Schwelle).
- **Empfang starten/neu starten:** WORK_MODE 0x80 → 0x6E, VOICE_EMB_CTRL 0x388 = 2, LAYER2_CONTROL 0x400 = 0xC0,
  SLOTON 0x404 = 0, TXRX 0x408 = 0xC00000 dann 0x40, SLOTON = 5. Neustart, wenn nach Empfang 390 ms nichts
  Brauchbares kommt oder 600 ms lang nur Schlitztakt ohne Burst.
- **Je Empfangszeitschlitz** (0x3B0 Bit 0/1, quittiert durch Schreiben): LAYER2_STATUS 0x41C Bit 30 nennt den
  kommenden Schlitz; läuft dort ein Ruf, **TXRX = 0x8040** (Sprachzugriff), sonst 0x40. Ohne dieses Bit schreibt der
  Chip den Sprachspeicher nicht neu (bis 1.5.x fehlte das, daher keine Sprache).
- **Systemliste 0x398** (quittiert über 0x3A0): Bit 3 = Burst entschlüsselt → RX_TYPE_INFO 0x390 lesen
  (Bits 14:12 Sprachburst A–F, 11:8 Datentyp, 19 Chip-Schlitz, 25/29 Fehler bei LC); Sprache = 27 Byte aus
  0x16000960, LC-Kopf/Ende = 12 Byte aus 0x160004B0. Bit 2 = eingebettete LC (Late Entry) → 9 Byte aus 0x160004B0
  (Talker Alias, GPS).
- **DMR-TEST** zeigt jetzt RX_TYPE_INFO, LAYER2_STATUS, SPRACHE (Bursts/Rahmen/Fehler), IRQ (TX-Schlitz,
  RX-Schlitz, Systemliste, Neustarts) und LC/Fehler mit Farbcode.

## Was noch fehlt

1. **DMR-Basisband am Gerät bestätigen** (Menü › DMR-Test), dann Zeitschlitz-Auswahl, Embedded LC (Talker
   Alias, GPS) aus dem Puffer ab Versatz 43 und die Sprachrahmen.
2. **Sprache:** ab 1.4.0 dekodiert die Firmware die Sprache mit dem Codec aus der Spenderfirmware v1.06 und spielt
   sie während eines Rufs ab ([codec.md](codec.md#dekodieren-in-der-n8-firmware-ab-140-nachgesehen-am-08122026-spät)).
   Am Gerät noch zu bestätigen.
3. ~~Kontaktliste per CPS~~ – erledigt in 1.8.0 (Block N8K1 im Codeplug).
4. **DMR senden:** ab 1.9.0 eingebaut (siehe unten), am Gerät ungetestet. Talker Alias und Position mitsenden
   fehlen noch.

## Senden ab 1.9.0 (nach RadioFoundry, docs/spec/modem-hrc7000.md 6.1–6.3)

Freigabe: *Menü › Senden* und *Menü › DMR-Senden* (beide nach dem Einschalten AUS), AFU-Simplexkanal, eigene
DMR-ID aus dem CPS, Codec-Slot vorhanden, Abgleich vorhanden. Freifunk-DMR bleibt nur Empfang.

Ablauf:

1. **Codec vorbereiten:** Echtheitsprüfung über den Sicherheitschip (wie beim Empfang), dann Decoder und Encoder
   initialisieren. Der Encoder ist der Teil des v1.06-Codecs, der in der Spenderdatei ohnehin mitkommt:
   Analyse (2 × 80 Abtastwerte = 20 ms) → 49 Bit, Schlüssel-XOR (Privacy, bei uns 0) → FEC → 72 Bit = 9 Byte.
2. **Mikrofon:** Codec-Eingang SYS_080 Bit 4, je 10 ms 80 Abtastwerte aus 0x18000000. Taktquelle ist das
   Ereignis 0x3B0 Bit 4, bei Ausbleiben der eigene 10-ms-Takt (Annahme, am Gerät zu prüfen).
3. **HF:** AT1846S wie das Original für DMR-TX (0x30 = 4006 → 4026, 0x58 = 8405, 0x33 = 44A5, 0x44 = 0AD1,
   0x3A = 40C3, Frequenz, 0x30 = 4046, 0x4E = 20C2), B18 = 0 (Modulation kommt vom HR_C7000). Der Träger bleibt
   für die ganze Sendung an (das Original tastet je Burst – am Gerät prüfen).
4. **Basisband:** LAYER2_CONTROL = 0xC3, Gruppenruf-LC {FLCO 0, FID 0, Optionen 0, TG (3 Byte), eigene ID (3 Byte)}
   in den TX-Speicher 0x16000000. Bei jedem zweiten TX-Zeitschlitz-Takt (0x3B0 Bit 0) TXRX = 0x80 und SEND_TYPE
   (0x418): 3 × Sprachkopf 0x10, dann Sprache 0x08 + (Burst A–F << 4) mit 27 Byte in 0x16000960, nach
   PTT-Loslassen der Rest des Superrahmens und ein Abschluss 0x20.
5. **Ende:** LAYER2_CONTROL = 0xC0, TXRX = 0x40, Farbcode wieder auf Empfang, AT1846S aus, Mikrofon aus.
   Bleibt der Zeitschlitztakt 200 ms aus, bricht die Firmware ab.

Leere Warteschlange (Encoder zu langsam) füllt die Firmware mit dem AMBE-Stillerahmen auf.

## Vocoder und Lizenz

Daniel hat am 08.12.2026 entschieden: **`firmware/n8` steht ab 0.8 unter GPL-3.0-or-later**, damit der Vocoder der
N8schicht in die Firmware darf. App, CPS und Werkzeuge bleiben MIT.

**Stand Firmware 0.10:** Der Decoder des N8schicht-Vocoders (aus N8Crosslink, Version 2.0.0) ist in der Firmware
(`firmware/n8/vocoder`, Einzelheiten dort im README). Er läuft ohne C++-Bibliothek mit kleinen Ersatz-Headern und
festem Speicher (6,6 KB Zustand). Am PC ist die Ausgabe bitgleich zum Original.

Offen ist, ob der CK803S ohne Gleitkomma-Einheit schnell genug ist (ein 20-ms-Rahmen muss in deutlich unter 20 ms
fertig sein). Das misst **Menü › Vocoder-Test**: 250 Rahmen (5 s Sprache) dekodieren, Zeit anzeigen, Prüfwert mit
dem PC vergleichen, danach 1 s Ton (1 kHz) über den Tonpuffer des HR_C7000 spielen – das ist derselbe Weg, über den
später die DMR-Sprache kommt (SYS + 0x084 Bit 0, SYS + 0x080 Bit 4, 32 Samples je Block nach 0x16000980, vorher auf
SYS + 0x080 Bit 31 warten; so macht es die Originalfirmware für ihre Töne).

**Ergebnis am Gerät (1.0.2):** 226,8 ms je Rahmen, also elfmal zu langsam. Daniel hat deshalb entschieden, den
DMR-Codec beim Flashen aus der Spenderfirmware v1.06 zu holen ([codec.md](codec.md)). Ab 1.3.0 ist der
N8schicht-Vocoder nicht mehr in die Firmware gelinkt; der Quelltext bleibt in `firmware/n8/vocoder` (GPL), der
Vergleichstest am PC (`make test`) läuft weiter.
