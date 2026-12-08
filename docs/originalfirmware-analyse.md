<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Analyse der Originalfirmware v1.06

Stand: 08.12.2026. Seit diesem Tag dürfen wir in die Originalfirmware hineinsehen (Entscheidung Daniel), um zu
verstehen, wie sie die Hardware ansteuert. Die Regeln dafür:

- **Nur nachsehen, alles neu bauen.** Kein Code, keine Tabellen und keine Bytes aus der Originalfirmware landen im
  Repo oder in unserer Firmware. Hier stehen nur Erkenntnisse in eigenen Worten: welche Register, welche Werte, in
  welcher Reihenfolge.
- **Herstellerdateien werden nie committet** (`stock/` ist ignoriert). Die Analyse läuft nur lokal.
- Quelle: `GD-73_v1.06.bin` aus dem offiziellen Radioddity-Paket vom 27.01.2021, SHA-256
  `382ffc7484b427d5a63bb899ef9a773208522fd13593b8439d440fc576031894`.

## Werkzeug

Unser eigener C-SKY-Compiler (`/opt/csky-elf`, siehe [sonde.md](sonde.md), Abschnitt „Bauen“) bringt `objdump` mit.
Ein rohes Abbild dekodiert `objdump -b binary` nur 16-Bit-Befehle. Deshalb das Abbild in eine ELF-Datei mit
CK803-Kennung packen und an die Ladeadresse legen:

```sh
T=/opt/csky-elf/bin/csky-elf-
echo .text > stub.S && ${T}gcc -mcpu=ck803s -mlittle-endian -c stub.S -o stub.o
${T}objcopy --add-section .fw=GD-73_v1.06.bin --set-section-flags .fw=alloc,code,load,contents stub.o fw.o
printf 'SECTIONS { . = 0x0301A000; .fw : { fw.o(.fw) } }\n' > l.ld && ${T}ld -T l.ld fw.o -o fw.elf
${T}objdump -d fw.elf > fw.dis
```

Ein Teil des Programms läuft aus dem RAM (siehe Startcode). Diesen Teil genauso mit Ladeadresse 0x00010000 aus dem
Abbild schneiden (Datei-Offset 0x47B00, Länge 0x2170C) und getrennt disassemblieren.

## Schritt 2: Startcode

Was die Firmware direkt nach dem Sprung aus dem Bootloader tut:

1. PSR setzen (Supervisor, Ausnahmen an), Stapel auf 0x00050000, **Ausnahmetabelle ins RAM bei 0x00010000**.
2. **Befehls-Cache für den Flash einschalten.** Der Cache-Controller des CK803 liegt bei 0xE000F000; die Firmware
   legt einen Bereich ab 0x03000000 fest und schaltet den Cache ein.
3. Drei Kopier- bzw. Löschschleifen:
   - ein Datenblock aus dem Flash in einen zweiten RAM bei **0x18000800 … 0x18004C93** (dort liegen unter anderem
     die USB-Beschreibungen),
   - **Programmcode und Daten ins SRAM ab 0x00010000** bis 0x0003170B (zeitkritische Teile laufen aus dem RAM, auch
     die Takt-Einstellung),
   - bss bis 0x000552CF löschen.
4. Sprung in die Hauptfunktion im RAM. Diese stellt zuerst den Flash-Controller und dann den Takt ein und startet
   danach das Betriebssystem (uC/OS) mit der Hauptaufgabe.

## Schritt 4: Takt (CLK_MGR, 0x11000000)

- Der **Systemquarz hat 24 MHz**. Die Firmware speichert die Frequenzen als Zahlen: Quarz 24.000.000 Hz,
  CPU 168.000.000 Hz, Peripherie 42.000.000 Hz. Die „29.00AN“ aus der Radioddity-Ankündigung und der „25/26.00AN“
  auf dem Foto gehören also nicht zum Systemtakt (vermutlich die RF-Referenz am AT1846S).
- Vor dem Takt stellt sie den SPI-Flash-Controller (DesignWare SSI bei 0x04000000) auf einen langsameren Teiler und
  schaltet den Flash in den schnelleren Lesemodus. Der Code dafür läuft aus dem RAM.
- Ablauf der Takt-Einstellung, ebenfalls aus dem RAM:
  1. Register 0x030 auf 4.
  2. PLL-Register 0x010: die oberen 8 Bit behalten, darunter Referenzteiler 1, Rückkopplung 28, Nachteiler 2 und 2.
     Das ergibt VCO 672 MHz und CPU 168 MHz.
  3. Register 0x028 (USB- und Hilfsteiler) auf 0x00030006. USB = 672 / 2 / 7 = **48 MHz**.
  4. Register 0x024: die unteren 4 Bit auf 4 (Peripherie 42 MHz).
  5. CTRL 0x004: Bits 0 und 1 setzen (PLL an) und warten, bis Bit 31 meldet, dass der PLL eingerastet ist.
  6. Bit 2 löschen, kurz warten, Bit 3 löschen (Taktquelle vom Quarz auf den PLL), warten, bis Bit 30 die
     Umschaltung bestätigt.
  7. **Alle Taktfreigaben einschalten: 0x02C = 0xFFFFFFFF.**
- Für den Stromsparbetrieb gibt es eine zweite Fassung, die vorher in den Quarzbetrieb zurückgeht und weniger
  Freigaben setzt.

## Schritt 3: USB nach dem Sprung

- Der USB-Kern (DWC2 bei 0x13000000) wird spät gestartet, erst wenn das Betriebssystem läuft und die übrige
  Hardware eingestellt ist.
- Die Firmware meldet sich danach wieder als **1206:0227** an, mit denselben Kennungen wie der Bootloader
  (Hersteller „HMicroChip“, Produkt „walkie-talkie-C7000“), eine Schnittstelle mit vier Bulk-Endpunkten
  (0x81 IN, 0x02 OUT, 0x83 IN, 0x04 OUT, je 64 Byte). Daran hängt das Programmieren mit der CPS. **Im dmesg sieht ein
  Normalstart darum aus wie der Bootloader.**
- Reihenfolge beim Start:
  1. **Pad-Impuls:** GGPIO (0x038) lesen, die Bits 29:21 zusätzlich setzen, etwa 10 ms warten (ein Betriebssystem-Takt),
     den alten Wert zurückschreiben. Für den Rechner ist das ein Ab- und Anstecken.
  2. Zeiger auf den Kern setzen und den **Kern zurücksetzen**: GRSTCTL Bit 0 und 1, dazu RX-FIFO und alle TX-FIFOs
     leeren.
  3. GAHBCFG: globale Interrupts aus, Burst 0, kein DMA, Bit 7 an. GUSBCFG: Timeout-Kalibrierung 0, **Bit 5 und 6
     an** (Full-Speed-Seriell-PHY), **Turnaround-Zeit 9**.
  4. FIFOs (Worte): RX 51; EP0-TX 16 ab 51; EP1-TX 32 ab 67; EP2-TX 23 ab 99. Zusammen 122, das ganze FIFO-RAM.
     Danach noch einmal leeren.
  5. Globale Interrupts an, alle Interrupts quittieren, Maske: RX-FIFO, USB-Reset, Enumeration fertig, IN- und
     OUT-Endpunkte. Masken für IN 0x11, OUT 0x09, Endpunkte 0–4 in beide Richtungen.
  6. DCFG: **Geschwindigkeit Full Speed (3)**, Frame-Intervall 1. EP0 vorbereiten.
- **DCTL (Soft-Disconnect) und PCGCCTL schreibt die Firmware nirgends.** Sie verlässt sich darauf, wie der
  Bootloader beide hinterlässt.

### Was die Sonde bis 0.11 anders machte

| | Originalfirmware | Sonde 0.2–0.11 |
|---|---|---|
| Takt | stellt PLL, Teiler und USB-Takt selbst ein | übernommen (0.5: selbst, aber Peripherieteiler 2 und USB-Register 0x70006) |
| Taktfreigaben 0x02C | **alle an** | nur Bit 16 und 17 |
| Pad (GGPIO) | 10-ms-Impuls auf Bits 29:21, dann alter Wert | 0.2: eigener Wert; 0.9: Bits 18:17 gelöscht; 0.11: unverändert |
| GUSBCFG | Bits 5, 6 und Turnaround 9 | unverändert |
| FIFOs | 51 / 16 / 32 / 23 | 64 / 16 / 16 |
| DCTL | nie angefasst | Soft-Disconnect gesetzt und gelöscht, NAKs gelöscht |

**Sonde 0.12** folgt dem Ablauf der Originalfirmware Schritt für Schritt, in eigenem Code (`firmware/sonde/sonde.c`).

## Schritt 5: Display

**Ergebnis:** ein **monochromes Grafik-LCD mit 128 × 64 Punkten** (8 Seiten zu je 8 Zeilen) und einem Controller
mit dem Befehlssatz der ST7565/UC1701-Familie, angeschlossen über **SPI**.

| | |
|---|---|
| Bus | Hardware-SPI-Controller Nr. 2 der Firmware (DesignWare SSI bei **0x140E0000**), nur Senden, ein Byte je Übertragung, Chip-Select über das SSI-Register „Slave Enable“ Bit 0 |
| Befehl/Daten (A0, RS) | **GPIO C6 (Pin 70)**: low = Befehl, high = Bilddaten |
| Reset | **GPIO C2 (Pin 66)**: 10 ms low, dann high, 20 ms warten |
| Licht | GPIO B17 (Pin 49) wird bei der Display-Einrichtung als Ausgang auf low gesetzt und später in den Funktionen für das Hintergrundlicht geschaltet (**Vermutung: Hintergrundlicht**) |

Einschaltfolge (Befehlsbytes, in dieser Reihenfolge; Bedeutung nach dem öffentlichen ST7565-Datenblatt):

| Byte | Bedeutung |
|---|---|
| 0xE3 | NOP (nach dem Reset) |
| 0xA2 | Bias 1/9 |
| 0xA0 | Spaltenrichtung normal |
| 0xC8 | Zeilenrichtung umgekehrt |
| 0x2C, 0x2E, 0x2F | Spannungsversorgung schrittweise ein (Booster, Regler, Folger) |
| 0x25 | Widerstandsverhältnis des Reglers 5 |
| 0x81, 0x1C | Kontrast 28 (zweistufiger Befehl) |
| 0xAF | Anzeige ein |
| 0x40 | Startzeile 0 |

Schreiben ins Bild: Seite wählen (0xB0 + Seite 0–7), Spalte wählen (0x10 + oberes Halbbyte, dann unteres Halbbyte),
danach 128 Datenbytes; jedes Byte sind 8 senkrecht übereinanderliegende Punkte, Bit 0 oben.

Startbilder liegen nicht im Programm, sondern im **externen SPI-Datenflash** als 1-Bit-BMP (62 Byte Kopf + 1.024
Byte Bild, 128 × 64, Zeilen von unten nach oben). Die Firmware dreht sie beim Laden in das Seitenformat des Displays und
invertiert sie.

## Schritt 6: Verdrahtung

Pin-Nummern wie in der Sonde: 0–31 = GPIO A (0x14020000), 32–63 = B (0x14100000), 64–95 = C (0x14110000).
Die Firmware hat eigene Hilfsfunktionen „Pin als Ausgang mit Startwert“, „Pin als Eingang mit Interrupt-Art“,
„Pin high/low“ und „Pin lesen“; die Liste unten stammt aus allen Aufrufen dieser Funktionen. **Gesichert** heißt:
aus dem Zusammenhang eindeutig. **Vermutung** heißt: am Gerät mit der Sonde (Pins beobachten) zu bestätigen.

### Busse

| Bus | Anschluss | Gerät | Stand |
|---|---|---|---|
| SPI (SSI 0x140E0000) | Takt/Daten über SSI-Pins, A0 = C6, Reset = C2 | Display | gesichert |
| SPI (SSI 0x140A0000) | Chip-Select zusätzlich über **GPIO A18 (Pin 18)** | **externer SPI-Datenflash** (Befehl 0x03 „Lesen“ mit 24-Bit-Adresse; Startbilder, Daten). Passt zum zweiten SOIC-8 (GigaDevice) | gesichert |
| Software-I2C | Takt **A7 (Pin 7)**, Daten **A8 (Pin 8)** | **AT1846S**, Adresse 0x71 (Schreibbyte 0xE2), 16-Bit-Register | gesichert |
| Software-I2C | Takt **A5 (Pin 5)**, Daten **A6 (Pin 6)** | zweiter Baustein am I2C, noch nicht zugeordnet | offen |
| Hardware-I2C (DesignWare, 0x14080000, 400 kHz) | Pins über die Pin-Funktion (noch offen) | Baustein an Adresse **0x70**, 8-Bit-Register 0–4 und 12–23 | offen |
| QSPI (0x04000000) | fest | Programmflash M25PE16 (XIP) | gesichert |

### Ausgänge

| Pin | Funktion | Stand |
|---|---|---|
| A5, A6, A7, A8 (5–8) | I2C-Leitungen (Ruhe: high) | gesichert |
| A18 (18) | Chip-Select des Datenflash | gesichert |
| B0, B1 (32, 33) | von zwei Zeitzählern geschaltet: läuft Zähler 1, ist B0 high, sonst low; ebenso Zähler 2 für B1. Beim Start beide Ausgang, dann B0 = 0 und B1 = 1. Die Hilfsfunktion „Pin setzen“ ruft für 0 bzw. 1 dieselben zwei Unterfunktionen auf wie diese Stellen, die Pegel sind damit gesichert. **Vermutung: zweifarbige LED** (grün/rot; ob zwei Anoden oder gegensinnig zwischen B0 und B1, klärt Menü › LED-Test ab 0.12) | Vermutung |
| B2, B3, B4 (34, 35, 36) | zusammen nach einem Betriebszustand geschaltet (Zustand 1: B2 und B4 an; Zustand 3: B2 und B3 an). **Vermutung: Umschaltung Sende-/Empfangsweg im RF-Teil** | Vermutung |
| B17 (49) | **Hintergrundlicht**, zusammen mit B27: an = 1, bei der Display-Einrichtung 0, die Licht-Zeitschaltung legt beide gemeinsam auf 1 bzw. 0 (und schickt beim Abschalten 0xAE ans Display) | gesichert (Originalfirmware) |
| B18 (50) | ein/aus nach Zustand 1. **Vermutung: Audioverstärker** | Vermutung |
| B20 (52) | **Selbsthaltung der Versorgung**: gleich nach dem Start als Ausgang auf 1 | gesichert (Firmware 0.1: ohne B20 bleibt das Gerät nur an, solange Ein/Aus gedrückt ist) |
| B21, B22 (53, 54) | immer gegensinnig geschaltet, bei belegtem Kanal B21 = 1, 60 ms, B22 = 0. **Vermutung (neu): Audioschalter und Stummschaltung**, siehe „NF-Weg“ | Vermutung |
| B27 (59) | **Hintergrundlicht** (zweiter Zweig, vermutlich Tasten), immer gemeinsam mit B17, an = 1 | gesichert (Originalfirmware) |
| B13, B24 (45, 56) | **Spalten der Tastenmatrix** (am Gerät gemessen, siehe Tastenbelegung unten) | gemessen |
| B7, B27 (39, 59) | in der Tastenabfrage ebenfalls als Ausgänge gesetzt, am GD-73 aber ohne Taste (vermutlich Rest einer größeren Tastatur aus derselben Codebasis; B27 evtl. Tastenbeleuchtung) | offen |
| C2 (66) | Display-Reset | gesichert |
| C6 (70) | Display A0 (Befehl/Daten) | gesichert |

### Eingänge

| Pin | Funktion | Stand |
|---|---|---|
| B14, B15, B16 (46, 47, 48) | **Zeilen der Tastenmatrix**, Pull-up | gemessen |
| B9 (41) | **Lauter**, direkt, gedrückt = 0 | gemessen |
| B10 (42) | **Leiser**, direkt, gedrückt = 0 | gemessen |
| B8 (40) | **Seitentaste unter der PTT**, direkt, gedrückt = 0 | gemessen |
| A29 (29) | in der Tastenabfrage gelesen | offen |
| B5–B8 (37–40) | mit wechselnder Interrupt-Flanke abgefragt. **Vermutung: Drehgeber bzw. Seitentasten** | Vermutung |
| B11 (43) | **PTT**, direkt, gedrückt = 0; beim Start gelesen (Update-Modus) | gemessen |
| B12 (44) | **Ein/Aus-Taste**, direkt, gedrückt = 0; beim Einschalten bis zu 2 s abgefragt, bevor Display und Selbsthaltung angehen | gemessen |
| A30, A31 (30, 31) | einzeln gelesen | offen |
| C15, C18 (79, 82) | Eingänge mit Interrupt, beim Einschalten geprüft. **Vermutung: Ladegerät bzw. Kopfhörer erkannt** | Vermutung |

### Tastenbelegung (gemessen am 08.12.2026 mit Sonde 0.13 und dem Tasten-Assistenten)

| Bedienelement | Anschluss |
|---|---|
| PTT | B11 (43) direkt, gedrückt = 0 |
| Lauter | B9 (41) direkt, gedrückt = 0 |
| Leiser | B10 (42) direkt, gedrückt = 0 |
| Ein/Aus | B12 (44) direkt, gedrückt = 0 |
| Seitentaste unter der PTT | B8 (40) direkt, gedrückt = 0 |
| MENU | Matrix: Spalte B13 (45) × Zeile B15 (47) |
| Pfeil auf | Matrix: Spalte B13 (45) × Zeile B16 (48) |
| ESC | Matrix: Spalte B13 (45) × Zeile B14 (46) |
| P1 | Matrix: Spalte B24 (56) × Zeile B15 (47) |
| Pfeil ab | Matrix: Spalte B24 (56) × Zeile B16 (48) |
| P2 | Matrix: Spalte B24 (56) × Zeile B14 (46) |
| Kopfhörer/Headset-Buchse | **keine Steckererkennung.** Beim Stecken zucken nur kurz B11 (PTT, die Buchse führt die PTT-Leitung eines Headsets parallel zur eingebauten PTT) und C16 (80, Impuls von etwa 50 ms, vermutlich Kontaktberührung an der Mikrofon-/Tonleitung). Ein dauerhafter Pegel „gesteckt“ existiert nicht |

Die Matrix hat also 2 Spalten × 3 Zeilen. So fragt die eigene Firmware sie ab: Zeilen B14–B16 als Eingänge mit
Pull-up, eine Spalte nach der anderen als Ausgang auf 0 legen, die übrigen Spalten als Eingang lassen. Eine Zeile,
die dabei auf 0 fällt, gehört zur gedrückten Taste. Ohne getriebene Spalte liest eine Spalte bei gedrückter Taste
den Pegel der Zeile (1). Deshalb wechselte B13 im ersten Pin-Protokoll so oft.

## Einschalten (nachgesehen am 08.12.2026, nach dem ersten Test der eigenen Firmware)

Der erste Test der eigenen Firmware 0.1 zeigte: Das Gerät bleibt nur an, solange Ein/Aus gedrückt ist. In der
Originalfirmware läuft das Einschalten so (eigene Worte):

1. Ein/Aus (B12) wird als Eingang eingerichtet, **sofort danach B20 als Ausgang auf 1**: Das ist die Selbsthaltung der
   Versorgung (damit gesichert). Gleich darauf setzt sie in CLK_MGR 0x038 die Bits 19 und 20 und in 0x03C die Bits 19
   und 22 und richtet C15 und C18 als Eingänge ein.
2. B27 als Ausgang auf 0, dann bis zu 2 s (200 × 10 ms) warten, solange Ein/Aus gedrückt ist; dabei wird C18 geprüft.
3. Display einrichten: Reset (C2) als Ausgang auf 1, A0 (C6) auf 0, **B17 auf 0**; Reset 10 ms low, 20 ms high,
   100 ms warten, dann die Befehlsfolge E3 A2 A0 C8 2C 2E 2F 25 81 1C AF 40 ohne weitere Pausen, Bildspeicher löschen.
4. B20 noch einmal auf 1.

B17 und B27 schaltet die Originalfirmware später immer gemeinsam ein und aus (an = 1): Hintergrundlicht. Den
Kontrast stellt sie nur beim Start ein (0x81, 0x1C); invertiert (0xA7) wird nie. Der SPI-Treiber für das Display ist ein einfacher DesignWare-SSI-Ablauf (SSIENR 0, CTRLR0 = 7, SSIENR 1,
SER Bit 0, je Byte: warten bis Sendepuffer frei, schreiben, warten bis leer und nicht beschäftigt, lesen); die
Tabelle der SPI-Controller ist 0x140A0000, 0x140B0000, 0x140E0000 (Display), 0x14150000, 0x04000000.

## NF-Weg (nachgesehen am 08.12.2026)

In eigenen Worten, nur Abläufe und Registerwerte:

- **Codec im HR_C7000** (Byte-Register ab 0x16000900), einmal beim Start: 0xD2 Bits 0/1 setzen (Analogteil aus),
  SYS 0x000 Bit 4 löschen, 2 ms; 0xD2 Bit 0 löschen, 100 ms; 0xD2 Bit 1 löschen; 0xD3 = 0x40, 0xCB = 0x00, 0xCC Bit 6
  setzen, 0xC9 = 0xC0, 0xCF Bit 4 löschen, 100 ms; 0xCF Bit 7 löschen; 0xC8 = 0xC0, 0xCD Bit 4 löschen; warten, bis
  SYS 0x088 Bit 31 = 0 (Abfrage alle 10 ms); 0xCD Bit 7 löschen, 100 ms; 0xDF = 0xAB, 0xE5 = 0x8B, SYS 0x088 = 1, dann
  Lautstärke setzen. Andere Stellen setzen beim Schlafen Bits in 0xC8/0xC9/0xCD/0xCF/0xD2 wieder (Strom sparen).
- **Lautstärke** (Stufe 0–8): SYS 0x080 Bit 7 setzen; SYS 0x088 = 0 bei Stufe 0, sonst 1; Codec 0xDF = Tabellenwert |
  0x80 (0x8E, 0x88, 0x82, 0xBC, 0xB7, 0xB4, 0xB0, 0xAE, 0xAA); AT1846S 0x44 = 0x0700 | (0x00 … 0xEE, siehe
  [at1846s.md](at1846s.md)); SYS 0x080 Bit 7 wieder löschen. In der digitalen Betriebsart nur der Codec-Pegel.
- **Lautsprecher bei belegtem Kanal:** B21 = 1, 60 ms warten, B22 = 0; zum Stummschalten B22 = 1, B21 = 0. Beim Start
  B22 = 1, B21 = 0. B21/B22 sind Audioschalter und Stummschaltung (die 60 ms Pause dazwischen passt zu einem Schutz
  gegen Knacken).
- **B18 ist die Tonquelle, kein Verstärker-Ein (korrigiert 08.12.2026 spät):** Die Funktion, die B18 schaltet, legt
  bei Argument 0 B18 = 1 und bei Argument 1 B18 = 0. Beim Start und bei jedem **FM-Kanal** ruft das Original sie mit
  0 auf (**B18 = 1, Ton analog vom AT1846S**), bei **DMR-Kanälen** und für die Dauer eines **Pieptons** mit 1
  (**B18 = 0, Ton aus dem HR_C7000**). Bis 1.3.0 legte die N8-Firmware B18 bei FM auf 0 – damit hing der Lautsprecher
  am (stummen) Prozessorausgang, deshalb kam kein FM-Ton.
- **Piepton / Ton aus dem Prozessor:** B18 = 0, Lautsprecher an (B21/B22 wie oben), SYS 0x3B0 Bit 5 und **SYS 0x080
  Bit 5** setzen (Wiedergabe). Dann je 32 Samples (16 Bit, 8 kHz) in den Tonpuffer 0x16000980–0x160009BF, jeweils
  erst wenn SYS 0x080 Bit 31 frei ist. Danach Bit 5 löschen und B18 zurück. **Bit 4** von SYS 0x080 ist der
  Aufnahmeweg (Mikrofon), nicht die Wiedergabe – die N8-Firmware hatte bis 1.3.0 Bit 4 für den Testton benutzt.
  Daniels Audio-Test passt dazu: nur der Schalter mit Bit 5 machte Krach (Puffer ohne Daten).

## Rauschsperre (nachgesehen am 08.12.2026 spät)

- Das Original schreibt die Schwellen in **AT1846S 0x49**: Bits 13:7 Öffnen, Bits 6:0 Schließen, beide in der
  Einheit von 0x1B (Rohwert = 137 + dBm, wie im Datenblatt). Schließen liegt 1 dB unter Öffnen.
- Die Öffnungsschwelle in -dBm steht im **Abgleich** (154 Byte aus dem Datenflash) ab **Byte 0x7A**: je
  Frequenzbereich zwei Bytes (12,5 / 25 kHz), Bereiche bis 405,025 / 415,025 / … / 475,025 MHz (erste Stützstelle,
  die nicht unter der Frequenz liegt; darüber die letzte). Davon zieht das Original die Squelch-Stufe des Kanals ab.
- Bei offenem Squelch 0x30 = 0x40A6 (NF frei), sonst 0x4026; bei 25-kHz-Kanälen 0x70A6/0x7026.
- **N8-Firmware ab 1.3.1:** Schwelle aus dem Abgleich (ohne Abgleich -120 dBm), jede Stufe über 1 hebt sie um 2 dB;
  0x49 wird wie im Original geschrieben, der Vergleich läuft zusätzlich in der Firmware über den gemittelten
  RSSI (offen ab Schwelle, zu nach 150 ms unter Schwelle − 2). INFO zeigt sie als „Q“ hinter den Rohwerten.

## AT1846S-Einschaltfolge (nachgeprüft am 08.12.2026 spät)

- Register für Register mit der eigenen Folge verglichen: **0x57 muss 0x1C00 sein** (die N8-Firmware hatte bis 1.3.0
  0x00E0), nach 0x40 = 0x0031 folgt noch 0x33 = 0x45F5. Der Rest stimmt, auch die Bandtabelle (Zeile 0 = 12,5 kHz;
  Zeile 1 für 25 kHz hat u. a. 0x48 = 0x1F3C).
- **Frequenz:** gleiche Formel wie die N8-Firmware (Hz / 62,5, 30 Bit in 0x29/0x2A), kein Abgleich-Versatz. Der
  Quarz-DAC (Kanal +0x10) bleibt beim Original fest auf 1950; die Funktion zum Ändern wird nirgends aufgerufen.
- **0x05** je Frequenz: 0x8543 an Vielfachen von 11,375 MHz (409,5 … 500,5 MHz sowie 136,5 / 147,875 / 159,25 MHz),
  0x8643 bei 455 / 511,875 / 170,625 MHz, sonst 0x8763. 1.3.1 korrigiert 511,875 MHz.

## Senden (nachgesehen am 08.12.2026)

- **Antennenweg:** Beim Start setzt die Originalfirmware SYS 0x038 Bits 27–29 (GPIO-Funktion für B2–B4), legt B2/B3
  auf 0 und B4 auf 1 (Empfang).
- **DAC 0x140F0000:** beim Start SYS 0x03C Bits 28/29 löschen, +4 = 1, Kanäle +8/+0x0C/+0x10 = 0, +0 = 1, dann
  +0x10 = 1950. Kanal 2 (+0x0C) ist die Sendeleistung.
- **Sender an:** B4 = 0, kurz warten, AT1846S auf Senden (siehe [at1846s.md](at1846s.md#senden)), B3 = 1, warten,
  B2 = 1, dann die Leistung in 180 Schritten weich auf den Zielwert (Rampe in Kosinusform). **Aus:** umgekehrt.
- **Leistung:** Beim Start liest die Originalfirmware 154 Byte ab Adresse 0 aus dem Datenflash (SPI-Controller 0 bei
  0x140A0000, Chip-Select A18 von Hand; erst Status 0x05 abfragen, bis nicht mehr beschäftigt, dann 0x03 mit 24-Bit-
  Adresse). Darin stehen zwei Leistungstabellen mit je 7 Stützstellen (16 Bit, Low-Byte zuerst) für 405,025 …
  465,025 MHz im Abstand von 10 MHz: ab Byte 0x46 und ab Byte 0x57. Der DAC-Wert wird zwischen den beiden
  benachbarten Stützstellen linear eingeteilt (gerundet). **Auswahl (nachgesehen 08.12. abends):** Ein Byte der
  Kanaldaten wählt die Tabelle: Wert 1 nimmt die Tabelle ab 0x46, jeder andere Wert die ab 0x57. Mehr als diese
  zwei Stufen kennt das Original nicht. Die eigene Firmware nimmt je Frequenz den kleineren der beiden Werte als
  0,5 W und den größeren als 2 W und legt drei Zwischenstufen (0,8 / 1 / 1,5 W) dazwischen, unter der Annahme,
  dass die Ausgangsspannung linear mit dem DAC wächst (Anteil = (√P − √0,5) / (√2 − √0,5)). Im Freifunk immer
  die kleine Tabelle.
- **Pinfunktionen der SPI-Controller:** Display und Datenflash teilen sich die Einstellung SYS 0x038 Bits 3–8 = 0
  und 0x03C Bits 3, 5, 11 (siehe Schritt 5).

## Grundeinstellung vor dem Codec und S-Meter (nachgesehen am 08.12.2026 abends)

- Beim Start setzt das Original **vor** der Codec-Einschaltfolge, unabhängig von FM oder DMR: SYS 0x000 = 0x190,
  0x070 Bit 31 an und Bits 5, 2 aus, 0x074 |= 0x41C3, 0x084 = 3, dazu die DMR-Synchronwörter. Die eigene Firmware
  hat das bis 1.1.3 nur beim Wechsel auf einen DMR-Kanal getan; seit 1.2.0 im Audio-Start wie das Original.
- **FM-Kanal:** 0x30 = 0x4006, 2 ms, 0x4026, Bandtabelle, 0x58 = 0x8405, 0x33 = 0x44A5, **0x44 = 0x0AD1**,
  **0x3A = 0x40C3**. **DMR-Kanal:** zusätzlich **0x4E = 0x20C2**. Bei offenem Squelch setzt das Original die
  Lautstärke neu (Codec 0xDF und AT1846S 0x44 = 0x0700 | Pegel), dann B18 = 0, B21 = 1, 60 ms, B22 = 0.
- **S-Meter:** zwei Messungen von 0x1B Bits 15:8 im Abstand von 35 ms, gemittelt, dann fünf Balken ab den Rohwerten
  21 / 31 / 45 / 55 / 64. „Kanal belegt“ ab 45 (Mittel aus acht Messungen). Die eigene Firmware rechnet seit 1.2.0
  dBm = Rohwert − 157, damit der oberste Balken des Originals (64) bei S9 liegt.

## Zeitgeber (nachgesehen am 08.12.2026)

- Den CK803-Kerntimer (CORET, 0xE000E010) benutzt die Originalfirmware nicht; am Gerät zählt er auch nicht (Firmware
  bis 1.0.1 hat das gezeigt: Zeit nur geschätzt).
- Zeitgeber sind **DesignWare-APB-Timer bei 0x14000000**, je Zeitgeber 0x14 Byte: +0 Ladewert, +4 aktueller Wert,
  +8 Steuerung, +0x0C Interrupt quittieren. Zeitgeber 1 liefert den Takt des Betriebssystems: Steuerung = 2
  (periodisch), Ladewert = APB-Takt / Rate, dann Bit 0 an. Die Zeitgeber 2–6 bekommen dieselbe Steuerung mit eigenen
  Ladewerten (u. a. APB/100, APB/1000, APB/8).
- Der **APB-Takt** steht beim Original als Variable fest auf **42 000 000 Hz** (168 MHz / 4).
- Bei 0x14030000 sitzt ein **UART** (16550-Aufbau: Teiler über LCR Bit 7, FIFO, 8N1). Für einen späteren Debug-Kanal
  merken; die Pins sind noch nicht zugeordnet.

## Akku und Laden (nachgesehen am 08.12.2026)

- **ADC bei 0x140D0000.** Einrichtung: SYS 0x03C Bits 20 und 21 löschen (Pinfunktion), +0 = 0, +0 = 8, Status über
  +0x20 = 2 löschen, bis +0x18 Bit 0 und Bits 1–5 null sind, dann +0 = 0, +0x28 = 0xA20, +0x2C = 0, +0x08 = 0,
  +0x24 = 0. Messen: wieder warten bis frei, +0x24 = Kanalmaske (1 << Kanal), +0x14 = 1. Ergebnisse 10 Bit paarweise:
  Kanal 0/1 in +0x30 (Bits 9:0 / 25:16), 2/3 in +0x34, 4/5 in +0x38, 6 in +0x3C.
- **Akku = Kanal 2.** Stufen: über 450 → 3, 411–444 → 2, 381–404 → 1, 361–374 → 0, bis 354 → leer (Warnung, Symbol
  blinkt). Werte dazwischen ändern die Stufe nicht.
- **Ladegerät = C18** (Pin 82): 1 = steckt. Beim Laden läuft die Anzeige durch; ab Messwert **481** gilt der Akku als
  voll. Die N8-Firmware schätzt daraus die Spannung (481 ≈ 4,2 V, also etwa 8,7 mV je Schritt).

## Lautstärke und Tasten (nachgesehen am 08.12.2026)

- Die Tasten + / − (B9 / B10) ändern im Original eine Stufe 0–8 (Vorgabe nach dem Rücksetzen: 8) um genau 1 je Druck,
  zeigen kurz einen Balken und rufen dieselbe Pegelfunktion wie oben unter „NF-Weg“ auf. Die Funktion liest dabei
  den aktuellen Kanal: Bei DMR setzt sie nur den Codec, bei FM zusätzlich AT1846S 0x44.
- Die Tastenabfrage läuft im Original über Interrupts an B5–B8 und die Matrix; jede Taste liefert einen Code
  (B8 = 8, B9 = 9, B10 = 10, Matrix 1–3 usw.).

## DMR-Codec (nachgesehen am 08.12.2026 abends)

Lage des Sprachcodecs in v1.06, seine Schnittstellen nach außen, der Sicherheitschip an I2C 0x7A (Software-I2C
A5/A6) und wie die N8-Firmware ihn aus der Datei des Nutzers lädt: eigenes Dokument [codec.md](codec.md).

## Noch offen

- Pin-Funktion (Multiplexer) für SPI und Hardware-I2C, Zuordnung der beiden unbekannten I2C-Bausteine.
- Initialisierungsfolge des AT1846S (Registerwerte) für FM-Empfang und -Senden.
- Tonausgabe (Signaltöne).
