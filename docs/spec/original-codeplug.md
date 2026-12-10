<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Codeplug der Originalfirmware v1.06

Stand 2.1.0 (10.12.2026). Erschlossen aus der Originalfirmware v1.06 (nur nachgesehen, in eigenen Worten
beschrieben; kein Code und keine Bytes übernommen). Umsetzung: `packages/n8_gd73/lib/src/stock_codeplug.dart`,
CLI `n8gd73 original …`, App › Grundeinstellungen › *Codeplug der Originalfirmware v1.06*.

## USB-Verbindung

- Die Originalfirmware meldet sich im **Normalbetrieb** (ohne PTT eingeschaltet) wie der Bootloader als
  **1206:0227**, Interface 0 (Herstellerklasse), vier Bulk-Endpunkte. Benutzt werden **0x02 (Rechner → Gerät)** und
  **0x81 (Gerät → Rechner)**, je Rahmen ein Paket mit höchstens 64 Byte.
- Unterscheidung zum Bootloader (gleiche Kennung): Der Bootloader spricht das STX-Protokoll
  (`docs/update-protokoll.md`) und antwortet auf die Rahmen unten nicht.

## Rahmen

| Byte | Inhalt |
|---|---|
| 0 | 0x68 |
| 1 | Art: 0x0F Codeplug (0x21 eine zweite, hier nicht benutzte Art) |
| 2 | 0 |
| 3 | Befehl (Rechner) bzw. Antwortcode (Gerät) |
| 4–5 | Prüfsumme, höheres Byte zuerst |
| 6–7 | Länge der Nutzdaten *n*, niedriges Byte zuerst |
| 8 … 7+*n* | Nutzdaten |
| 8+*n* | 0x10 |

**Prüfsumme:** Einerkomplement-Summe über 16-Bit-Worte (jeweils Byte *i* oben, Byte *i*+1 unten), ein ungerades
letztes Byte zählt als oberes Byte, Überträge zurückfalten, Ergebnis invertieren. Gerechnet wird über den ganzen
Rahmen mit Prüfsumme 0; über einen gültigen Rahmen samt Prüfsumme ergibt dieselbe Rechnung 0.

## Ablauf

Das Gerät hat einen Zustand (Ruhe, Lesen, Schreiben, Kennung, …). Während einer Übertragung sperrt es die Tasten.

| Befehl (Byte 3) | im Ruhezustand | Antwort |
|---|---|---|
| 4 | Kennung abfragen; setzt Schreibpuffer und Blockzähler zurück | Code 2, 33 Byte (16 Byte Text aus den Grundeinstellungen, dann Typbyte 6) |
| 2 | Lesen beginnen | Code 0, Block 0 |
| 0 | Schreiben beginnen, der Rahmen trägt schon Block 0 | Code 1 (Bestätigung) |
| 0x55, 0x91, 0x92, 0x90 | Sondermodi 1–4 (Startbild, Schriften u. a. mit eigener Blockzahl) | Code 1 |

**Lesen** (Zustand Lesen): Das Gerät schickt Block *k* als Code 0 mit Nutzdaten `k (2 Byte, niedriges zuerst)` +
53 Byte. Der Rechner fordert mit Befehl **1** und Nutzdaten `k` den Block *k*+1 an, mit **0xFF** (oder erneut 2)
denselben Block nochmal. Nach Block 2627 kehrt das Gerät in den Ruhezustand zurück.

**Schreiben** (Zustand Schreiben): Jeder Rahmen trägt `k (2 Byte)` + 53 Byte. Das Gerät bestätigt mit Code 1 und
`k`. Kommt derselbe Block zweimal (verlorene Bestätigung), bestätigt es nur und schreibt nicht doppelt – deshalb
vorher Befehl 4, damit der Zähler nicht zufällig auf 0 steht. Die Daten laufen als Strom in einen 4-KB-Puffer und
werden sektorweise ab Datenflash 0x52C geschrieben. Nach Block 2627 schreibt das Gerät den Rest und **startet neu**.

Fehlercodes vom Gerät: **0xF0** (Rahmen kaputt, Abbruch), **0xFF** (zu viele Wiederholungen, Abbruch).

## Abbild

Der Codeplug ist **2628 × 53 = 139 284 Byte**, ein zusammenhängender Ausschnitt des Datenflash ab **0x52C**. Bei
der ersten Inbetriebnahme prüft die Firmware fünf Kennbytes bei Datenflash 0x522 (`59 5A AA FE 54`); fehlen sie,
löscht sie den Bereich 0x52C…0x2252C auf 0 und schreibt die Kennung.

Bekannte Abschnitte (Adresse im Datenflash; im Abbild minus 0x52C):

| Datenflash | Größe | Inhalt (soweit bekannt) |
|---|---|---|
| 0x52C | 97 | Kopf / Geräteangaben |
| 0x58D | 132 | Grundeinstellungen: +0x24 Menüsprache (0 Chinesisch, 1 Englisch), +0x2C 16 Byte Text (Kennung), +0x43 Einschaltanzeige (0 nichts, 1 Text, 2 Bild, 3 …) |
| 0x611 | 4 | ? |
| 0x615 | 9 | ? |
| 0x61E + 5·i | 5 | Liste (bis 0x637) |
| 0x637 | 1 | Anzahl Zonen |
| 0x638 + 49·i | 49 | Zonen (64 Stück): Name und Kanalnummern |
| 0x1278 | 2 | Anzahl Kanäle |
| 0x127A + 70·i | 70 | Kanäle (1024 Stück); Spalten wie in der Hersteller-Vorlage *Channel Information*: Betriebsart, Name, RX/TX-Frequenz, Raster, Leistung, Suchliste, Zugangsregel, PTT-Vorlage, Talkaround, nur Empfang, Suchlauf, CTCSS/CDCSS, Kontakt, Zeitschlitz, Farbcode, Empfangsgruppe, Notruf, Verschlüsselung |
| 0x12A7A | 1 | Anzahl |
| 0x12A7B + 22·i | 22 | Liste (100 Stück) |
| 0x1332D + 37·i | 37 | Kontakte? (Name, Rufart, ID) |
| 0x2183C | 17 | ? |
| 0x2184D + 95·i | 95 | ? |
| 0x21E3D | 13 | ? |
| 0x21E4A / 0x21E4B + 5·i | 1 / 5 | Anzahl / Liste |
| 0x21E9B / 0x21E9C + 81·i | 1 / 81 | Anzahl / Liste |
| 0x223AC + 5·i, 0x223C0 + 9·i, 0x22450 + 5·i | | weitere Listen |

Außerhalb des Codeplugs: Datenflash 0x12C (17 Byte, zuletzt gewählte Zone/Kanal u. a.), 0x13739E Startbild,
0x1377DC Gerätedaten, Schriften für Chinesisch.

## Zonen und Kanäle (ab 2.1.0)

Erschlossen im Simulator (`tools/emu`): Testdaten in den Datenflash geschrieben und nachgesehen, welche Bytes die
Originalfirmware liest und was sie anzeigt. Umsetzung: `packages/n8_gd73/lib/src/stock_codeplug_model.dart`, App ›
Grundeinstellungen (nach dem Lesen), CLI `n8gd73 original inhalt <datei>` (JSON).

**Namen** sind 16 Byte **UTF-16** (niedriges Byte zuerst), also höchstens 8 Zeichen, Rest 0.

**Zone** (49 Byte, Anzahl in Byte 0x637):

| Byte | Inhalt |
|---|---|
| 0–15 | Name |
| 16 | Anzahl Kanäle (bis 16) |
| 17–48 | 16 Kanalnummern zu je 2 Byte (niedriges Byte zuerst, ab 1; frei = 0xFFFF) |

**Kanal** (70 Byte, Anzahl als 2 Byte bei 0x1278):

| Byte | Inhalt |
|---|---|
| 0–15 | Name |
| 0x22 | Art; größer als 1 = Kanal leer (die Firmware löscht ihn dann in der Anzeige) |
| 0x27–0x2A | Empfangsfrequenz in Hz (4 Byte, niedriges Byte zuerst) |
| 0x2B–0x2E | Sendefrequenz in Hz |
| 0x40 | vermutlich Kontaktnummer (die Firmware liest danach einen 37-Byte-Kontakt) |
| übrige | noch nicht zugeordnet (Leistung, Töne, Zeitschlitz, Farbcode …; Reihenfolge laut Hersteller-Vorlage oben) |

Die Hauptanzeige zeigt den **Zonennamen** und die **Empfangsfrequenz** des Kanals (`%f` von Hz / 10⁶). Der gewählte
Kanal liegt zur Laufzeit unverändert als 70-Byte-Datensatz im RAM (0x32570).

Beim Bearbeiten ändert das CPS nur die bestätigten Felder; alle anderen Bytes bleiben wie gelesen, neue Kanäle
übernehmen sie vom letzten Kanal. Die übrigen Felder folgen, sobald ein echter Codeplug zum Vergleichen da ist (CLI:
`n8gd73 original lesen codeplug.bin`).
