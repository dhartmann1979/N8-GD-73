<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# DMR-Codec aus der Spenderfirmware

Stand 1.3.0 (08.12.2026). Daniel hat am 08.12.2026 entschieden: Der N8schicht-Vocoder ist auf dem GD-73 zu langsam
(227 ms je 20-ms-Rahmen, gemessen mit Firmware 1.0.2). Deshalb holt die App den DMR-Sprachcodec beim Flashen aus
der Originalfirmware **v1.06**, die der Nutzer selbst bei Radioddity lädt. **Im Repository und in den Releases steht
kein Byte davon.** Hier steht nur, wo der Codec liegt, wie er angeschlossen wird und was wir dafür nachgesehen haben
(in eigenen Worten, wie in [originalfirmware-analyse.md](originalfirmware-analyse.md)).

## Ablauf

1. In der App *Firmware › Flashen*: N8-Firmware wählen und unter „2. Codec-Spender“ die **Originalfirmware v1.06**
   laden (einmalig, sie bleibt im Datenordner). Die Displayzeile CODEC zeigt dann „aus v1.06 · wird
   mitgeschrieben“.
2. Beim Schreiben prüft die App die Datei (SHA-256 `382ffc74…`, Größe 436 748 Byte) und die beiden ausgeschnittenen
   Teile (CRC-32), baut daraus den **Codec-Slot** und hängt ihn hinter das N8-Abbild.
   Kommandozeile: `n8gd73 write n8-gd73.bin --codec GD-73_v1.06.bin`.
3. Die Firmware findet den Slot beim Start, prüft ihn, kopiert ihn in den RAM und schließt ihn an.
4. **Menü › CODEC-TEST** zeigt, ob der Slot da ist und ob der Codec mit dem Sicherheitschip des Geräts spricht.

Ohne Spender schreibt die App die Firmware wie bisher; FM geht, DMR bleibt ohne Sprache.

## Wo der Codec in v1.06 liegt

Die Originalfirmware kopiert beim Start drei Bereiche aus dem Flash:

| Was | Flash (Datei-Versatz) | Ziel | Größe |
|---|---|---|---|
| Daten mit Anfangswert | 0x3055730 (0x3B730) | Modem-SRAM 0x18000800 | 17 556 Byte |
| Code für den RAM | 0x3061B00 (0x47B00) | SRAM 0x10000 | 136 972 Byte |
| .bss (genullt) | – | SRAM 0x3170C–0x552CF | – |

Darin ist der Codec ein geschlossener Block, mit anderen Übersetzer-Einstellungen gebaut als der Rest (optimiert,
`push`/`pop` statt Rahmenzeiger):

| Teil | in v1.06 | Datei-Versatz | Länge | CRC-32 |
|---|---|---|---|---|
| Code | RAM 0x16EB0–0x2AB3F | 0x4E9B0 | 81 040 Byte | 0x8774E876 |
| Tabellen | Modem-SRAM 0x180011B0–0x18003E93 | 0x3C0E0 | 11 492 Byte | 0x9BBE3FD0 |

Abgegrenzt über den Aufrufgraphen: Alles, was die Sprach-Aufgaben der Originalfirmware im Codec aufrufen, und alles,
was von dort aus erreicht wird, liegt in diesem Bereich. Die Tabellen werden nur vom Codec benutzt (davor und danach
liegen Daten anderer Teile der Originalfirmware), sie enthalten keine Codezeiger.

## Was der Codec von außen braucht

Der Block ruft nur an **zehn Stellen** nach außen, alle in seiner ersten Funktion (Versatz 0, die Echtheitsprüfung):

| Dienst | in v1.06 | Aufrufe | bei uns |
|---|---|---|---|
| I2C lesen (Gerät, Register, Puffer, Länge) → 0 | 0x16010 | 4 | `hook_i2c_read` |
| I2C schreiben (Gerät, Register, Puffer, Länge) → 0 | 0x16070 | 3 | `hook_i2c_write` |
| Pause in ms | 0x15B84 | 1 | `hook_delay_ms` |
| Zufallszahl (32 Bit) | 0x15BB8 | 2 | `hook_rand` (xorshift) |

Absolute Adressen im Block:

- drei **Codezeiger** (Literale mit 0x1A644, 0x21FB8, 0x26510), die als Funktionszeiger weitergereicht werden;
- drei Verweise auf **zwei Merker** der Echtheitsprüfung (0x3248C, 0x32490 im .bss der v1.06);
- **Arbeitsspeicher** der Echtheitsprüfung 0x53DE0–0x53E07;
- die **Tabellen** im Modem-SRAM (0x180011B0 …).

Alle Sprünge und Aufrufe innerhalb des Blocks sind relativ zum Befehlszähler (`bsr`, `br`), der Block lässt sich
also verschieben, wenn die drei Codezeiger mitverschoben werden.

## Sicherheitschip

Die erste Funktion des Codecs (Versatz 0, ohne Argumente) prüft einen Baustein auf der Platine: Sie schreibt eine
Zufalls-Herausforderung an I2C-Adresse **0x7A** (8 Bit, Register 0x30/0x80), liest die Antwort (Register 0x76/0x80)
und vergleicht sie mit ihrer eigenen Rechnung. Das Ergebnis legt sie in den zwei Merkern ab, die der Codec später
benutzt. Der Baustein hängt an einem **Software-I2C an GPIO A5 (SCL) und A6 (SDA)** – in v1.06 „Bus 0“ des
Software-I2C, Bus 1 ist der AT1846S an A7/A8. Die Originalfirmware ruft die Prüfung beim Start der Sprach-Aufgaben
bis zu dreimal auf und macht nicht weiter, wenn sie 0 liefert.

**Wir umgehen diese Prüfung nicht.** Unsere Firmware stellt nur den I2C-Zugang zu dem Chip bereit, der im Gerät des
Nutzers verbaut ist; der Codec führt seine Prüfung selbst aus.

## Wie die N8-Firmware ihn lädt (firmware/n8/codec.c)

SRAM-Aufteilung ab 1.3.0 (firmware/n8/n8.ld):

| Bereich | Inhalt |
|---|---|
| 0x10000–0x23C8F | Codec-Code (verschoben um −0x6EB0) |
| 0x24000–0x4FFFF | N8-Firmware (Code, Daten, .bss, Ausnahmetabelle, Stapel von oben) |
| 0x50000–0x57FFF | Arbeitsspeicher des Codecs (Zustände und Puffer wie in v1.06 an festen Adressen, Merker ab 0x57F00) |
| Modem-SRAM 0x180011B0 | Codec-Tabellen, feste Adresse wie in v1.06 |

Der **Codec-Slot** liegt im Flash an der nächsten 4-KB-Grenze hinter dem N8-Abbild (`__image_end`):

| Versatz | Inhalt |
|---|---|
| 0 | „N8CODEC1“ |
| 8 | Länge Code (81 040) |
| 12 | Länge Tabellen (11 492) |
| 16 | CRC-32 Code |
| 20 | CRC-32 Tabellen |
| 24 | Lage des Codes in v1.06 (0x16EB0) |
| 28 | Lage der Tabellen (0x180011B0) |
| 32 | Code, auf 4 Byte aufgefüllt, dann Tabellen |

Beim Start (`codec_load`, Schritt ST_CODEC):

1. Kopf und beide CRC-32 prüfen (sonst CODEC-TEST „FEHLT“ oder „FALSCH“).
2. Code nach 0x10000, Tabellen nach 0x180011B0 kopieren.
3. Jede Anschlussstelle prüfen, bevor etwas geändert wird: die zehn Aufrufe müssen genau auf die erwarteten Ziele
   in v1.06 zeigen, die sechs Literale die erwarteten Werte haben (sonst „ANSCHLUSS?“).
4. Aufrufe auf unsere Dienste umbiegen (neuer `bsr`, 32 Bit: 0xE0000000 | Abstand/2, oberes Halbwort zuerst),
   Codezeiger um −0x6EB0 verschieben, Merker-Verweise nach 0x57F00 legen.

## Menü › CODEC-TEST

| Zeile | Bedeutung |
|---|---|
| SLOT V1.06 | FEHLT (ohne Spender geflasht), FALSCH (Prüfsumme), ANSCHLUSS? (Stelle anders als erwartet), BEREIT. Bei FALSCH ab 1.4.1: GRUND (KOPF / CRC CODE / CRC TABELLEN), im Gerät gerechnete CRC und erster schlechter 1-KB-Block („erster/alle X schlecht“) aus der Blockliste, die die App hinter den Slot hängt („N8BLK1“, Anzahl, CRC-32 je Block) |
| CHIP 0X7A | ANTWORTET, wenn der Sicherheitschip seine Adresse bestätigt, sonst STUMM |
| PRÜFUNG | Anzahl Durchläufe der Echtheitsprüfung und letzter Rückgabewert (hex) |
| MERKER | Merker des Codecs nach der Prüfung und die vier Byte, die er ablegt (hex) |
| ZEIT | Dauer aller Durchläufe |
| DEKODER | ab 1.4.0: Probe des Decoders mit einem DMR-Stille-Rahmen, zehnmal dekodiert (200 ms Sprache): Zeit in ms, Fehlerzahl der Fehlerkorrektur (E), größter Sample-Betrag (P). Unter 200 ms = schnell genug für Echtzeit |

| ![Codec-Test](screenshots/firmware/20-codec-test.png) | ![Codec fehlt](screenshots/firmware/20b-codec-fehlt.png) |
|---|---|
| Codec geladen (Beispielwerte aus dem Simulator) | ohne Spender geflasht |

## Sprachweg in v1.06 (Vorlage für die nächsten Schritte)

Die Originalfirmware betreibt den Codec mit zwei Aufgaben, die wir selbst nachbauen:

- **Dekodieren** (Aufgabe mit 3 KB Stapel): 27 Byte je DMR-Sprachblock (3 × 9 Byte AMBE+2 mit Fehlerschutz) kommen
  in einen Doppelpuffer. Je 9 Byte: 72 Bit entpacken → Fehlerkorrektur (Codec, liefert die Zahl der Fehler) →
  Parameter → Synthese von 2 × 80 Abtastwerten in einen Ring mit 160 Plätzen → Tonpuffer des HR_C7000.
- **Kodieren** (Aufgabe mit 5 KB Stapel): je 80 Abtastwerte Analyse → 49 Bit → Fehlerschutz → 72 Bit → 9 Byte, drei
  davon ergeben einen 27-Byte-Block zum Senden.
- Davor und danach gibt es in v1.06 je eine Aufgabe für eine optionale Sprachverschlüsselung (27 Byte rein, 27 Byte
  raus); die brauchen wir nicht.

## Dekodieren in der N8-Firmware (ab 1.4.0, nachgesehen am 08.12.2026 spät)

In eigenen Worten, was die Decoder-Aufgabe der v1.06 tut, und wie die N8-Firmware es nachbaut (codec.c, voice.c):

- **Arbeitsbereich:** Zustand ab 0x51C44, Fehlerkorrektur-Zustand 0x52C14, drei Parameterblöcke à 52 Byte ab
  0x52C5C, ausgepackte Bits (ein 16-Bit-Wort je Bit) ab 0x52F98, 49 Schlüsselbits ab 0x53028 (nur für die
  Sprachverschleierung, sonst 0), Ausgabering 160 Samples ab 0x52DB2. Die N8-Firmware lässt alles an diesen
  Adressen (0x50000–0x57FFF gehört dem Codec) und löscht den Bereich vor dem Start wie ein BSS.
- **Start:** Feld +0x1152 = 0, +0x116A = 128, +0x116C = −20; Zustand mit 1 vorbereiten, Fehlerkorrektur mit 1
  vorbereiten, eine Leer-Synthese (80 Samples, Merker 8), Pegel 128 / −20 setzen. Die Felder +0x1166 (Pegel der
  Synthese) und +0x1168 (Art der Fehlerkorrektur) bleiben 0 – die Funktionen, die sie in v1.06 ändern würden,
  ruft dort niemand auf.
- **Je Rahmen (9 Byte):** 72 Bit MSB zuerst auspacken; Fehlerkorrektur (gibt die Fehlerzahl zurück); Parameter
  in den Block des Rahmens (0, 1, 2 im Burst); Zustand fortschreiben; zwei Felder aus dem Block übernehmen;
  49 Bit mit dem Schlüssel verknüpfen (XOR, bei uns 0); dann zweimal 80 Samples Synthese (erste und zweite
  Hälfte des 20-ms-Rahmens), Merker = Fehlerzahl.
- **Woher die Sprache kommt:** Das DMR-Basisband legt die 27 Byte eines Sprachbursts im Normalbetrieb selbst bei
  **0x16000960** ab; die Decoder-Aufgabe liest sie dort zu Beginn jedes Bursts. (Andere Betriebsarten der v1.06
  kopieren sie aus dem Empfangspuffer 0x160004B0 ab Versatz 54/57 bzw. 102/105 – je nach Betriebsart und
  Zeitschlitz.)
- **Ausgabe in v1.06:** Unterbrechung 59 alle 10 ms: 80 Samples aus dem Ring in den Wiedergabepuffer
  **0x180000A0**, dann die Decoder-Aufgabe wecken (Unterbrechung 60 dasselbe für das Mikrofon mit 0x18000000).
  Freigabe über SYS 0x3B0 Bit 5 und SYS 0x080 Bit 5. Pieptöne laufen dagegen über den Tonpuffer 0x16000980.
- **N8-Firmware:** ohne Unterbrechungen. Während eines DMR-Rufs holt voice.c einen neuen Burst aus 0x16000960,
  sobald sich sein Inhalt ändert oder eine Basisband-Unterbrechung kam (mindestens 50 ms Abstand), dekodiert
  Rahmen für Rahmen in einen eigenen Ring (128 ms) und schreibt je 32 Samples in den Tonpuffer 0x16000980, sobald
  er frei ist (bis 1.4.1; ab 1.4.2 Wiedergabepuffer, siehe unten). Die Echtheitsprüfung läuft beim ersten Ruf (bzw. im CODEC-TEST), nicht beim Einschalten.
- **Ausgabeweg (am Gerät geklärt 09.12.):** Nur der Wiedergabepuffer 0x180000A0 klingt (TON PUFFER A0), der
  Tonpuffer 0x16000980 bleibt stumm. Ab 1.4.2 läuft die Sprache über 0x180000A0: nachfüllen, sobald sich SYS 0x3B0
  Bit 5 von selbst ändert (dann Bit 5 wieder setzen), sonst nach eigener Uhr alle 10 ms. AUDIO-TEST › TON TAKT A0
  prüft das mit 440 Hz und zeigt AN HW bzw. AN UHR.
- **Am Gerät bestätigt (1.4.1):** Slot BEREIT, Chip antwortet, Prüfung beim ersten Durchlauf bestanden, Decoder
  27 ms für 200 ms Sprache.

Noch offen: Kodieren und DMR-Senden (erst nach Freigabe und nur in eine Dummy-Last).
