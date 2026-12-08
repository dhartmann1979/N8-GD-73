<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Die N8-GD-73-Sonde

Die Sonde ist die erste eigene Firmware für das GD-73. Sie zeigt nichts auf dem Display und funkt nicht. Sie meldet
sich per USB, und der Rechner liest damit Register und Pins des laufenden Funkgeräts. So finden wir am Gerät heraus,
welche Taste, LED und welcher Baustein an welchem Pin hängt. Das ist die Grundlage für die eigentliche N8-Firmware.

Quellcode: [`firmware/sonde`](../firmware/sonde). Das fertige Abbild liegt in der App und in jedem Release
(`n8-gd73-sonde.bin`, etwa 3,6 KB).

![Seite Sonde in der App](screenshots/sonde.png)

## Sicherheit

| Punkt | Verhalten |
|---|---|
| Pins | Ab 0.13 stellt die Sonde nur die Display-Pins ein (A0 = C6, Reset = C2, Licht = B17). Alle anderen GPIO bleiben, wie der Bootloader sie hinterlässt. Schreiben tut sonst nur der Rechner, auf Befehl |
| Sender | Die Sonde schaltet keinen Sender. Pins, die Sender oder Endstufe schalten könnten, erst anfassen, wenn eine Dummy-Last dranhängt |
| Takt | ab 0.12 wie die Originalfirmware: 24-MHz-Quarz, CPU 168 MHz, USB 48 MHz, alle Taktfreigaben an ([Analyse](originalfirmware-analyse.md)) |
| Watchdog | Die Sonde füttert ihn ab dem ersten Befehl nach der Startsignatur, falls der Bootloader ihn scharf gelassen hat |
| Ausnahmen | Ab 0.3 eigene Ausnahmetabelle: Eine CPU-Ausnahme startet nur den USB-Teil neu und wird gemeldet (Nummer, Adresse, Startschritt) |
| Bootloader | bleibt unberührt. Zurück zur Originalfirmware geht es immer: PTT halten, einschalten, v1.06 schreiben |
| Schreiben | `schreiben` geht ohne `--force` nur in die Peripherie (0x11000000–0x1415FFFF), nie in Flash oder RAM |

## Ablauf

1. Funkgerät aus, **PTT halten und einschalten** (rote LED), USB anstecken.
2. App: *Firmware › Sonde: am Gerät messen › Sonde wählen › Schreiben*. Kommandozeile:
   `n8gd73 write n8-gd73-sonde.bin`. Das dauert wenige Sekunden.
3. Funkgerät aus- und **ohne PTT** wieder einschalten. Das Display bleibt dunkel, das ist richtig.
4. App: *Verbinden*. Die Sonde meldet sich als „N8-GD-73 Sonde 0.13“ (USB `1209:0001`, pid.codes-Test-ID).
5. *Pins beobachten › Starten*, dann nacheinander jede Taste drücken, den Regler drehen, Kopfhörer und Ladekabel
   stecken. Jede Änderung erscheint mit Pin, Index und Pegel, etwa `PTB13 (45): 1 → 0, Eingang`.
6. Die Messwerte kopieren und schicken.

Linux: Die udev-Regel aus [linux-udev.md](linux-udev.md) erlaubt den Zugriff ohne root; sie enthält auch `1209:0001`.
Windows bindet WinUSB von selbst (MS-OS-Beschreibung in der Sonde), ein Treiber ist nicht nötig.

## Fehlersuche: die Sonde meldet sich nicht

### Ergebnis 08.12.2026: Sonde 0.13 läuft am USB

**Sonde 0.13 meldet sich am Rechner, Register lesen und Pins beobachten funktionieren** (Daniel, 08.12.2026, 00:55).
GPIO B zeigt Ausgang B17 gesetzt, also läuft 0.13. Gegenüber 0.12 kamen die Interrupt-Maske und globale
Interrupt-Freigabe des USB-Kerns wie im Original sowie die Pin-Funktion für den SPI-Bus (CLK_MGR 0x038/0x03C) hinzu;
welches davon den Ausschlag gab, ist noch offen. Erste Messung: Tasten ziehen die Eingänge **B8–B13 (Pins 40–45)**
auf 0 (Pull-up, Taste gegen Masse). Die Zuordnung zu den einzelnen Tasten folgt.

### Sonde 0.13: Zustand auf dem Display (08.12.2026)

Auch mit 0.12 blieb das Bild am USB unverändert (`-110`). Statt weiter zu raten, zeigt die Sonde ab 0.13 ihren
Zustand **auf dem Display** (Ansteuerung aus der Analyse der Originalfirmware, eigener Treiber und eigene Schrift).
Die Seite wird etwa alle halbe Sekunde neu geschrieben:

| Zeile | Inhalt |
|---|---|
| 1 | `N8 SONDE 0.13` |
| 2 | `SCHRITT s  AUSN nn`: Startschritt (1 Einsprung, 2 Takt, 3 Pad, 4 Kern, 5 angemeldet, 6 aufgezählt, 7 konfiguriert, 8 Display) und Zahl der CPU-Ausnahmen |
| 3 | `V vv PC pppppppp`: Nummer und Adresse der letzten Ausnahme |
| 4 | `TAKT aaa C cccccccc`: Takt-Aktion (101 = wie Original eingestellt, 100 = lief schon so, +80 PLL rastete nicht ein, +40 Umschaltung nicht bestätigt) und CLK_MGR CTRL |
| 5 | `GI gggggggg RS rr`: GINTSTS und Zahl der USB-Resets vom Rechner |
| 6 | `DS dddddddd EN ee`: DSTS und Zahl der fertigen Enumerationen |
| 7 | `RX xxxx SU sss Gnn`: Ereignisse im RX-FIFO, SETUP-Pakete, gültige Gerätebeschreibungs-Anfragen |
| 8 | `DC dddd GG gggg tt`: DCTL (untere 16 Bit), GGPIO (obere 16 Bit), Lebenszeichen (zählt hoch) |

**Test:** Sonde 0.13 schreiben (5.388 Byte), ohne PTT einschalten, USB gesteckt lassen, `sudo dmesg -w` mitlaufen
lassen und nach etwa 30 s **ein Foto vom Display** machen. Bleibt das Display dunkel, auch das melden.

### Sonde 0.12: Start wie die Originalfirmware (08.12.2026)

Seit dem 08.12.2026 dürfen wir in der Originalfirmware nachsehen, wie sie Takt und USB nach dem Sprung einrichtet
([originalfirmware-analyse.md](originalfirmware-analyse.md)). Sie stellt den Takt vollständig selbst ein (24-MHz-Quarz,
168 MHz, USB 48 MHz) und schaltet dann **alle** Taktfreigaben ein. Die Sonde hatte nur die zwei USB-Freigaben
gesetzt, das passt genau zu „Gerät erscheint, antwortet aber nie“. Für USB macht sie einen kurzen Pad-Impuls, einen
Kern-Reset und stellt den Full-Speed-PHY, die FIFOs und die Geschwindigkeit ein, DCTL fasst sie nie an.

Sonde 0.12 (3.768 Byte) folgt diesem Ablauf in eigenem Code. Befehl 5 meldet, ob sie den Takt umgestellt hat, ob der
PLL einrastete, und wie viele gültige Anfragen kamen.

**Test:** Sonde 0.12 schreiben, ohne PTT einschalten, `sudo dmesg -w` 2 Minuten laufen lassen. Erscheint `1209:0001`
„N8-GD-73 Sonde 0.12“: in der App *Verbinden* und die Taktzeilen kopieren.

Nach dem Einschalten ohne PTT zeigt `lsusb`, wer am USB hängt. Die App und `n8gd73 sonde` sagen das unter Linux
selbst.

| `lsusb` zeigt | Bedeutung |
|---|---|
| `1209:0001` | Die Sonde läuft. Fehlt nur der Zugriff: `sudo packaging/linux/install-udev.sh`, Kabel neu stecken |
| `1206:0227` | Der Bootloader ist im Update-Modus geblieben, die Sonde lief nicht (oder PTT war gedrückt) |
| nichts | Der Bootloader hat die Sonde gestartet, aber USB kommt nicht hoch. `dmesg` zeigt, ob der Rechner etwas sieht |

Seit 0.2 schaltet die Sonde das USB-Pad ausdrücklich ein und überlässt die Pull-ups dem USB-Kern (GGPIO). Ein
Bootloader, der sich vor dem Sprung in die Anwendung abmeldet, kann sie fest abgeschaltet haben.

### Stand 07.12.2026: Sonde 0.2 meldet sich nicht

Test mit Sonde 0.2 (N8-GD-73 0.5.1): geschrieben, Funkgerät ohne PTT eingeschaltet. `lsusb` zeigte nur den
Bootloader `1206:0227` („HTMicroChip walkie-talkie-C7000“), keine Sonde. Pull-ups und udev sind es damit nicht.
Übrig bleiben drei Möglichkeiten, die sich am Gerät unterscheiden lassen:

| # | Vermutung | Was dafür spricht | Wie wir es unterscheiden |
|---|---|---|---|
| A | Der Bootloader startet die Sonde beim Einschalten gar nicht (er prüft mehr als die 4 Byte, oder er geht aus einem anderen Grund in den Update-Modus, etwa weil beim Einschalten USB steckt) | Der Bootloader meldet sich beim Einschalten ohne PTT | Einschalten **ohne** USB-Kabel, dann erst anstecken. Und: `n8gd73 start` (Befehl 0x33) |
| B | Der Bootloader springt, die Sonde stürzt früh ab, und die Ausnahme landet in den Behandlern des Bootloaders | Die Sonde 0.1/0.2 setzt keine eigene Ausnahmetabelle; jeder Fehler läuft in fremden Code | Sonde 0.3 fängt Ausnahmen selbst und meldet sie |
| C | Der Bootloader springt, aber die Sonde ist zu langsam: Er lässt den Flash-Controller im Einzelbit-Modus ohne Cache (beim DM-32 gemessen, RadioFoundry `hardware-dm32.md` 1.1). Die Sonde 0.2 läuft aus dem Flash und wartet am Anfang in einer Zählschleife, die dann viele Sekunden dauert. Ein scharfer Watchdog (4 s) setzt sie vorher zurück | Ein Watchdog-Reset kann den Bootloader in den Update-Modus schicken | Sonde 0.3 läuft ganz aus dem RAM und füttert den Watchdog sofort |

Was **nicht** in Frage kommt: eine Prüfsumme, Länge oder Endmarke im Abbild. Die Originaldateien v1.05A und v1.06
haben keinen Kopf, keine Prüfsumme und kein Längenfeld; sie enden einfach auf Nullbytes. Geprüft nur über
Metadaten (Größe, Anfang, Ende, Prüfsummen über die ganze Datei), ohne den Code zu zerlegen. Die ersten 6 Byte der
Sonde sind dieselben wie dort (`2C 11 01 C0 20 64`), an `+0xB0` steht derselbe PSR-Wert.

### Befund: Der Bootloader startet die Sonde (dmesg)

Zweite Messung mit `sudo dmesg -w`: Der Bootloader meldet sich beim Einschalten an, dann **ab** („USB disconnect“),
und gut 2 s später erscheint immer wieder ein neues Full-Speed-Gerät ohne Kennung:

```
usb 7-1.1.3.1.4: Product: walkie-talkie-C7000          ← Bootloader
usb 7-1.1.3.1.4: USB disconnect, device number 24      ← Bootloader meldet sich ab und springt
usb 7-1.1.3.1.4: new full-speed USB device number 25   ← Sonde: Pull-up an
usb 7-1.1.3.1.4: new full-speed USB device number 26
usb 7-1.1.3.1.4: device descriptor read/64, error -110 ← keine Antwort auf GET_DESCRIPTOR
usb 7-1.1.3.1.4: new full-speed USB device number 27
```

Vermutung A scheidet aus: Der Sprung findet statt, die Sonde läuft und schaltet den Pull-up. Ihr USB-Kern antwortet
aber nicht. `lsusb` zeigt so ein Gerät nicht, deshalb sah der erste Test nur den Bootloader. Wahrscheinlichste
Ursache: Der Bootloader legt beim Abmelden den Kern schlafen (PCGCCTL.StopPclk, PHY-Takt aus), und der Kern-Reset
löscht das nicht. **Sonde 0.4** setzt PCGCCTL beim Start, bei jedem USB-Reset und beim Aufwachen auf 0 und meldet
den vorgefundenen Wert.

Sonde 0.4 brachte am Gerät dasselbe Bild. **Sonde 0.5** stellt deshalb den 48-MHz-USB-Takt selbst her: Ein
USB-Kern ohne passenden PHY-Takt verhält sich genau so (Pull-up ja, Antwort nein), denn der Pull-up hängt am Pad,
nicht am Takt. Der USB-Takt ist BPLL-VCO / 2 / (n + 1) (CLK_MGR 0x028, Bits 4:0). Die Sonde prüft, wie der
Bootloader PLL und Teiler hinterlässt, und stellt 48 MHz her (PLL starten, nur Teiler setzen oder PLL neu auf
672 MHz VCO, wie RadioFoundry `platform/hrc7000/clock.c`). Befehl 5 meldet Ausgangslage und Aktion
(`n8gd73 sonde info`, App beim Verbinden). Annahme: 24-MHz-Systemquarz wie bei DM-32 und DB25-D.

**Ergebnis 0.5:** Am USB tat sich gar nichts mehr. Das Umstellen des Takts legt die Sonde lahm; der Bootloader
hinterlässt den Takt anders als angenommen. Mit 0.4 (Takt unverändert) kam dagegen die Anmeldung, und `-110` ist eine
Zeitüberschreitung, kein Protokollfehler (das wären `-71` oder `-62`). Der Kern nimmt also das SETUP an und sendet die
Daten nie.

**Sonde 0.6** geht auf 0.4 zurück, ändert keinen Takt mehr (Befehl 5 liest ihn nur ab) und löscht **globales IN- und
OUT-NAK** (DCTL Bits 8 und 10) beim Verbinden und immer, wenn der Kern es meldet (GINTSTS Bits 6 und 7). Hat der
Bootloader vor dem Sprung „global IN NAK“ gesetzt, beantwortet der Kern jedes IN mit NAK: SETUP angenommen, Daten
nie, also `-110`. Befehl 5 meldet zusätzlich DCTL beim Start, die Zahl der gelöschten NAKs und der verarbeiteten
SETUP-Pakete.

**Ergebnis 0.6:** dasselbe Bild, nach dem Port-Power-Cycle zusätzlich `device not accepting address, error -62`
und `Timeout while waiting for setup device command`. Der Kern antwortet auf gar nichts, auch nicht auf
SET_ADDRESS (das erledigt bei DWC2 die Hardware). Der globale NAK war es nicht. Ein fehlender PHY-Takt ist wieder der
wahrscheinlichste Grund.

### Sonde 0.7: Morse über den Pull-up

Solange die Sonde keine Anfrage beantwortet, sehen wir nicht in den Chip. dmesg sieht aber jede Anmeldung. 0.7
morst deshalb vor dem USB-Start 10 Bits über den D+-Pull-up (DCTL.SftDiscon und GGPIO Bits 29:28 zugleich):

| Schlitz | Bedeutung |
|---|---|
| 1, 2 | immer 1: Startmarke; der Abstand der beiden „new full-speed USB device“ ist die Schlitzlänge |
| 3 | USB-Kern erreichbar (GSNPSID = 0x4F54270A) |
| 4 | Systemtakt vom Quarz (CLK_MGR CTRL Bits 3:2 = 11) |
| 5 | PLL eingerastet (CTRL Bit 31) |
| 6 | Kern-Reset fertig: Der PHY-Takt läuft |
| 7 | AHB des Kerns frei |
| 8 | USB-Teiler = 6 |
| 9 | PCGCCTL vom Bootloader gesetzt |
| 10 | PHY-Takt-Freigabe (CLK_MGR 0x02C Bit 16) beim Start an |

Bei 1 ist der Pull-up das erste Achtel des Schlitzes an (dmesg: neues Gerät), bei 0 bleibt er aus. Ab 0.8 ist ein
Schlitz 80 Millionen Schleifendurchläufe lang, am GD-73 etwa 18 s (0.7 mit 20 Millionen: gemessen etwa 4,5 s, zu
kurz, weil der Rechner nach jeder Anmeldung bis zu 17 s in Wiederholungen hängt und weitere Anmeldungen übersieht).
Vor dem ersten Bit ein Viertel Schlitz Pause, nach dem letzten ein halber, dann der normale USB-Start. Auswerten: Zeitstempel aller „new full-speed USB device“ nach dem „USB
disconnect“ des Bootloaders; Bit n ist 1, wenn um Start + (n − 1) × Schlitzlänge eine Anmeldung kommt.

**Ergebnis 0.7/0.8 (Morsen):** Nicht lesbar. Nach der ersten Anmeldung hängt der Rechner bis zu 90 s in
Wiederholungen, übersieht alle weiteren Signale und gibt den Port dann auf („unable to enumerate USB device“). Aus
0.7 bleibt nur die Schlitzlänge: etwa 4,5 s für 20 Mio. Schleifendurchläufe, die CPU läuft also mit grob 40–50 MHz.

**Sonde 0.9** morst nicht mehr und holt zusätzlich das USB-Pad aus dem Suspend (GGPIO Bits 18:17 = 0). Ein Pad im
Suspend zieht den Pull-up weiter an, der Empfänger schläft: Gerät sichtbar, keine Antwort, auch nicht auf
SET_ADDRESS. Befehl 5 meldet GGPIO beim Start.

**Ergebnis 0.9:** unverändert (`-110`, nach dem Port-Power-Cycle `-62`). Damit sind ausgeschlossen: Signatur,
Startfähigkeit, Flash-Tempo, Watchdog, Ausnahmen, PCGCCTL, globales NAK, Pad-Suspend. Eigener Takt (0.5) legt die
Sonde lahm. **Ab hier wird nicht weiter geraten.** Nächste Schritte: (1) Prüfen, ob die Originalfirmware v1.06 nach
dem Sprung selbst per USB erscheint (normal einschalten, USB gesteckt, dmesg). (2) Ein echter Diagnosekanal:
UART- oder JTAG-Pads am HR_C7000 suchen (Platinenfotos), damit die Sonde ihre Messwerte seriell ausgibt.

**Originalfirmware v1.06 (dmesg, noch offen):** Nach dem Einschalten ohne PTT meldet sich der Bootloader an
(1206:0227); der Screenshot endet 0,02 s später. Ob beim Sprung in v1.06 ein „USB disconnect“ folgt, ist noch zu
messen (2 Minuten zusehen). Kommt keins, übergibt der Bootloader USB laufend, und das „disconnect“ in den
Sonden-Logs war die Sonde selbst (DCTL.SftDiscon), gefolgt von einem Kern-Reset, der den Kern lahmlegt.

**Sonde 0.11** übernimmt den Kern ohne Reset und ohne Eingriff in Pad, GUSBCFG und Geschwindigkeit; sie meldet sich nur
kurz ab und wieder an. Kommt trotzdem keine Anfrage, probiert sie nach je etwa 8 s Taktvarianten für 24, 25, 26 und
29 MHz Quarz durch (ohne die CPU umzuschalten; Radioddity nennt einen „29.00AN“-Oszillator).

**Zeitablauf beachten:** Im dmesg-Bild blieb der Bootloader nach dem Einschalten ohne PTT etwa 80 s am USB, bevor er
sich abmeldete und die Sonde startete. Er wartet mit gestecktem USB offenbar eine Weile auf das Update-Programm.
Deshalb nach dem Einschalten mindestens 2 Minuten zusehen.

| cmd | Name | Antwort |
|---|---|---|
| 5 | TAKT (ab 0.5, ab 0.6 nur lesend) | Aktion (0 nichts, 1 PLL gestartet, 2 nur USB-Teiler, 3 PLL neu; +0x80 nicht eingerastet), beim Start CTRL, PLL, DIV, USB, Freigaben; jetzt CTRL, PLL, USB |

### Sonde 0.3: unabhängig vom Bootloader

| Was | Warum |
|---|---|
| Watchdog füttern als erster Befehl nach der Startsignatur | Falls der Bootloader ihn scharf gelassen hat (Vermutung C) |
| Code, Konstanten und Daten ins SRAM kopieren (ab 0x20000) und dort laufen | Flash-Controller und Cache sind dann egal (C) |
| Eigene Ausnahmetabelle (VBR auf 0x20C00, 128 Einträge) | Eine Ausnahme landet in der Sonde, nicht im Bootloader (B) |
| Ausnahme: Nummer (PSR-VEC), Adresse (EPC) und Startschritt merken, USB-Teil neu starten, ab dann ohne Eingriff ins USB-Pad | Die Sonde meldet sich trotzdem, und `n8gd73 sonde info` sagt, wo es klemmte |
| Startschritt mitzählen (1 main, 2 USB-Takt, 3 USB-Pad, 4 Kern-Reset, 5 angemeldet, 6 aufgezählt, 7 konfiguriert) | Zeigt in der Info, wie weit der Start kam |

Die Startsignatur steht jetzt als echte Befehle in `entry.S` (`lrw r1, [psr_start]; mtcr r1, psr`); der eigene
Assembler erzeugt daraus genau `2C 11 01 C0 20 64`, `check_image.py` prüft das.

### Messplan

Jeder Schritt dauert wenige Minuten. Bitte die Ausgaben vollständig schicken.

1. **Sonde 0.3 schreiben:** PTT halten, einschalten, USB anstecken, dann
   `n8gd73 write n8-gd73-sonde.bin --start`. Nach dem Schreiben schickt der Flasher den Startbefehl 0x33 und sieht
   15 s zu, was am USB passiert (Zeitstempel und Urteil).
2. **Ohne USB einschalten:** Funkgerät aus, USB-Kabel **ab**, ohne PTT einschalten, 10 s warten. Beobachten: LED
   (Farbe, an/aus/blinkt), Display (dunkel/hell/Hintergrundlicht). Dann USB anstecken und
   `lsusb | grep -iE "1209|1206"; sudo dmesg | tail -15`.
3. **Mit USB einschalten:** Funkgerät aus, USB steckt, ohne PTT einschalten, 10 s warten, dasselbe ansehen.
4. Hängt danach der Bootloader am USB: `n8gd73 start` (ohne Schreiben, nur 0x33 und 15 s Beobachtung).
5. Erscheint die Sonde: `n8gd73 sonde info`. Die letzte Zeile zeigt Startschritt und Ausnahmen.

| Ergebnis | Bedeutung | Nächster Schritt |
|---|---|---|
| Sonde erscheint in 2 oder 3 | Gelöst: Es war B oder C | Pins messen |
| Sonde erscheint nur nach 0x33 (1 oder 4), beim Einschalten nie | Abbild gut, der Bootloader startet es beim Einschalten nicht (A) | Mit 2 und 3 vergleichen; prüfen, ob USB beim Einschalten den Update-Modus erzwingt |
| Nach 0x33 verschwindet der Bootloader, aber keine Sonde | Der Sprung klappt, USB der Sonde kommt nicht hoch | LED/Display beobachten, dann Sonde mit Lebenszeichen über einen Pin (sobald einer bekannt ist) |
| Bootloader bleibt nach 0x33 | 0x33 wirkt nicht oder braucht einen anderen Zustand | Mitschnitt des Herstellerprogramms nach dem Update ansehen |

Zurück zur Originalfirmware geht es in jedem Fall: PTT halten, einschalten, v1.06 schreiben.

## Tasten-Assistent (App ab 0.5.5)

Firmware › **Tasten-Assistent** ordnet jede Taste ihrem Pin zu, ohne dass jemand Registerwerte lesen muss.

<p align="center"><img src="screenshots/tasten.png" width="640" alt="Tasten-Assistent"></p>

So geht es:

1. Sonde schreiben und starten, bis sie am USB erscheint (siehe oben).
2. In der App unter Firmware › „Sonde: am Gerät messen“ verbinden.
3. Firmware › „Tasten-Assistent“ öffnen, **Starten** drücken und das Gerät etwa eine Sekunde nicht berühren
   (die App nimmt dabei den Ruhezustand auf).
4. Die App färbt auf der eigenen Skizze des GD-73 das gesuchte Element blau und schreibt darüber „Drücken: …“.
   Taste drücken, kurz halten, loslassen. Ist der Pin erkannt, wird das Element grün und die App springt weiter.
5. Ein Element, das sich nicht messen lässt (z. B. der Ein/Aus-Taster, falls er das Gerät ausschaltet), mit
   **Überspringen** auslassen, es wird gelb. Mit einem Klick auf ein Element der Skizze lässt es sich (nochmal) messen.
6. Zum Schluss die Tabelle mit **Kopieren** oder **Speichern** (`gd73-tastenbelegung.txt`) weitergeben.

Ein/Aus nur **kurz** drücken: 3 Sekunden schalten das Gerät aus.

Wie die Erkennung arbeitet:

- Die App liest etwa 50-mal pro Sekunde die Eingangsregister (EXT, +0x50) von GPIO A, B und C.
- Die Fronttasten hängen vermutlich an einer Matrix. Die Originalfirmware benutzt B7, B13, B24 und B27 (Pins 39, 45,
  56, 59) als Spalten. Der Assistent schaltet bei jeder Abtastung erst keine Spalte, dann jede Spalte allein als
  Ausgang auf 0 und liest dazwischen. Ändert sich ein Pin schon ohne Spalte, hängt die Taste direkt am Pin
  („direkt, gedrückt = 0“). Fällt ein Pin nur unter einer Spalte auf 0, ist es eine Matrix-Taste („Spalte × Zeile“).
- Ein Treffer gilt erst, wenn er zweimal hintereinander gleich ausfällt. Danach wartet der Assistent, bis die Taste
  losgelassen ist.
- Beim Anhalten stellt die App Richtung und Pegel von GPIO B wieder her. Andere Pins und der Sender bleiben unberührt.

## Kommandozeile

```sh
n8gd73 start                               # Bootloader: Anwendung starten (0x33), 15 s den USB beobachten
n8gd73 sonde info                          # Version, USB-Kern, Taktfreigaben, ab 0.3 Startschritt und Ausnahmen
n8gd73 sonde gpio                          # alle 96 GPIO beobachten, Änderungen fortlaufend
n8gd73 sonde lesen 0x14100000 4            # Worte lesen
n8gd73 sonde bytes 0x0301A000 64           # Bytes lesen
n8gd73 sonde schreiben 0x14100000 0x2000 --maske 0x2000   # nur Bit 13 setzen
```

## Protokoll

USB Full Speed, herstellerspezifische Schnittstelle, Bulk OUT `0x02` und Bulk IN `0x81`, je höchstens 64 Byte.

| Richtung | Aufbau |
|---|---|
| Anfrage | `cmd`, `seq`, 2 Byte frei, Argumente (Little Endian) |
| Antwort | `cmd`, `seq`, `status` (0 = gut, 1 = unbekannt, 2 = Länge), 0, Daten |

| cmd | Name | Argumente | Antwort |
|---|---|---|---|
| 1 | INFO | – | Version (u16), 0, GSNPSID, DSTS, CLK_MGR 0x02C, ab 0.2 GGPIO, ab 0.3 Ausnahmen (Anzahl u16, Schritt jetzt u8, Schritt bei der letzten u8), Nummer, Adresse; dann Text |
| 2 | READ32 | Adresse (u32), Anzahl (1–14) | Worte |
| 3 | WRITE32 | Adresse, Wert, Maske | alter Wert, neuer Wert |
| 4 | READ8 | Adresse, Anzahl (1–60) | Bytes |

## Grundlagen

| Fakt | Quelle |
|---|---|
| Der Bootloader startet die Anwendung bei 0x0301A000 nur, wenn sie mit `2C 11 01 C0` beginnt | Anfang der Originalfirmware; dieselbe Prüfung wie bei anderen HR_C7000-Ladern ([RadioFoundry](https://github.com/radiofoundry/radiofoundry), `docs/spec/hardware-db25d.md` 2) |
| USB-Kern Synopsys DWC2 bei 0x13000000, feste Endpunktrichtungen, 122 Worte FIFO, Taktfreigaben in CLK_MGR 0x02C | RadioFoundry, `docs/spec/hardware-dm32.md` 3.11 (Datenblatt) |
| GPIO-Bänke A/B/C bei 0x14020000, 0x14100000, 0x14110000 | RadioFoundry, `docs/spec/hardware-dm32.md` 3 und 3.9 |
| Watchdog bei 0x14010000, Schlüssel und Futterwert | RadioFoundry, `docs/spec/hardware-dm32.md` 3.5 |

| Der DB25-D-Lader startet nach einem Update ohne Prüfung, beim Einschalten nur mit `2C 11 01 C0` | RadioFoundry, `docs/spec/hardware-db25d.md` 2 |
| Der Baofeng-Bootloader des DM-32 lässt den Flash-Controller im Einzelbit-Modus mit Teiler 4 | RadioFoundry, `docs/spec/hardware-dm32.md` 1.1 |
| Watchdog: 4 s, ein Watchdog-Reset behält Freigabe und Ladewert | RadioFoundry, `docs/spec/watchdog.md` 2 und 3 |

Der USB-Treiber der Sonde ist eigener Code: ohne Interrupts, im Polling, ohne DMA.

## Bauen

```sh
make -C firmware/sonde CROSS=/pfad/zu/csky-elf-      # GCC 14.2 für C-SKY
cp firmware/sonde/build/n8-gd73-sonde.bin app/assets/firmware/
```

Den Compiler gibt es fertig im öffentlichen Image `ghcr.io/radiofoundry/rfoundry-csky-gcc14:20261011b`. Die CI baut
die Sonde damit und prüft, dass das Abbild in der App dasselbe ist.

Ohne Docker lässt er sich auch selbst bauen, wie RadioFoundry `tools/build-csky-toolchain.sh` (binutils, GCC 14.2.0
nur C, `--with-cpu=ck803s --with-float=soft --disable-multilib`, `make all-gcc all-target-libgcc`; newlib braucht
die Sonde nicht). Am 07.12.2026 so gebaut aus dem unveränderten `gcc-14.2.0.tar.xz` (SHA-256 `a7b39bc6…`, steckt in
Ubuntus Quellpaket `gcc-14_14.2.0.orig.tar.gz`) und binutils 2.42: Die Sonde 0.2 kam bytegleich heraus.
