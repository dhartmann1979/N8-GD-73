<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Copyright (c) 2026 Die N8schicht -->
# N8-GD-73-Firmware

Die eigene Firmware für das GD-73 entsteht in [`firmware/n8`](../firmware/n8). Sie baut auf dem auf, was Sonde 0.13 am
Gerät gezeigt hat (Start, Takt, USB, Display) und auf der gemessenen Tastenbelegung
([originalfirmware-analyse.md](originalfirmware-analyse.md#tastenbelegung-gemessen-am-08122026-mit-sonde-013-und-dem-tasten-assistenten)).

> [!NOTE]
> **1.3.0: DMR-Codec beim Flashen aus der Spenderfirmware v1.06** ([codec.md](codec.md)): die App hängt ihn als Codec-Slot an, die Firmware lädt ihn nach 0x10000 und schließt ihn an; **Menü › Codec-Test** (ersetzt den Vocoder-Test). Firmware selbst nur noch 31 KB (N8-Vocoder nicht mehr gelinkt), RAM ab 0x24000.
> **1.1.1: Menü › Audio-Test** – jedes Glied des NF-Wegs einzeln schalten (Verstärker, Schalter, Stumm, RF-NF, 1-kHz-Ton, Aufnahmeweg, Codec).
> **1.1.0:** Ladeerkennung mit der Pinfunktion wie im Original; die App holt neue Firmware automatisch von GitHub.
> **1.0.2: richtige Uhr** (Zeitgeber 1 wie im Original; vorher lief die Zeit geschätzt und viel zu schnell, deshalb sprangen Kanal und Lautstärke), **Akku- und Ladeanzeige**, **Menü › Mikrofon** 1–6, Hub-Register korrigiert.
> **1.0.1:** neues Startlogo (Mond mit Sternen, fettes geglättetes N8).
> **1.0 – First Release** (08.12.2026): Handbuch mit Display-Erklärung in [de/handbuch.md](de/handbuch.md).
> **0.18: Zeitschlitz-Badge** TS1, TS2 oder TS1/2 auf allen DMR-Kanälen.
> **0.17: immer 1 Pixel Luft** zwischen allen Bereichen (Gestaltungsregel, gilt für alle Ansichten).
> **0.16: schlanke Belegungsleiste** (Taste als dunkles Badge, Aufgabe in kleiner Schrift; links MENU, rechts P1/PTT).
> **0.15: schlanke Zonen- und Statuszeile** (kleine 3×5-Schrift, Großbuchstaben).
> **0.14: weiche große Schrift** (Kantenglättung nach Scale2x/EPX bei doppelter Größe).
> **0.13: schlankere Badges** (TS/CC/Leistung/Raster in kleiner Schrift, 7 Punkte hoch, runde Ecken; Rauschabstand-Spur bleibt beim Empfang stehen, nur leer).
> **0.12: Optik und LED** (Kopfleiste durchgehend, Zustand klein im hellen Feld; LED grün Empfang, rot Senden, gelb blitzt bis ein Hinweis bestätigt ist; Menü › LED-Test).
> **0.11: DMR auch im Freifunk** (P1 oder Menü › Betrieb: AFU → Frei FM → Frei DMR; DMR-Empfang auf den 16 PMR446-Kanälen, Senden in DMR noch gesperrt).
> **0.10: Vocoder an Bord** (Menü › Vocoder-Test: Rechenzeit, Vergleich mit dem PC, 1 s Ton über den Tonpuffer; [dmr.md](dmr.md#vocoder-und-lizenz)).
> **0.9: erster DMR-Empfangstest** (Menü › DMR-Test, Ablauf in [dmr.md](dmr.md#basisband-im-hr_c7000-nachgesehen-am-08122026)).
> **Seit 0.8: DMR-Anzeige** mit Kontakten, Sprechgruppen, Talker Alias und Position aus inband GPS, bisher nur im
> Simulator mit Testdaten (der DMR-Funkteil fehlt noch): [dmr.md](dmr.md). **Lizenz:** `firmware/n8` steht ab 0.8
> unter **GPL-3.0-or-later** (Entscheidung Daniel, 08.12.2026), damit der N8schicht-Vocoder hinein darf; App und CPS
> bleiben MIT.

> [!IMPORTANT]
> **Stand 0.6: FM-Empfang mit Squelch und Lautstärke, Senden zum Testen.** Senden ist nach jedem Einschalten
> **aus** und geht nur, wenn es unter Menü › Senden eingeschaltet ist, nur auf PMR446 (Freifunk) bzw. den
> 70-cm-Simplex-Kanälen (AFU), immer mit der **kleinsten Leistung** aus dem Abgleich des Geräts und höchstens
> **180 s** am Stück. Fehlt der Abgleich, sendet die Firmware nicht. Erste Sendeversuche nur in eine Dummy-Last.
> Zurück zur Originalfirmware geht es jederzeit: PTT halten, einschalten, v1.06 schreiben.

## Gestaltungsregeln (Daniel, 08.12.2026)

- Zwischen allen Abteilen und Bereichen der Anzeige immer mindestens **1 Pixel Luft** (auch zu Linien, Rahmen und
  Bildlaufleisten).
- Leisten laufen durch und werden nicht unterbrochen.
- Kleine 3×5-Schrift für Zone, Status und Belegungsleiste; schlanke Badges (7 Punkte hoch, runde Ecken); große Schrift
  geglättet.

## Leitlinie (Daniel, 08.12.2026)

Das N8-GD-73 bekommt **kein DualWatch**, nur Simplex. Die Hauptanzeige sieht **aus wie beim N8-GD-88**, nur in
Schwarzweiß auf 128 × 64 Punkten, mit Live-S-Meter und Rauschabstand, alles flüssig animiert. Aufbau seit 0.7:

| Zeile (Punkte) | GD-88 | GD-73 |
|---|---|---|
| 0–8 | Statuszeile: Zustand, Betriebsart, Band, Signal, Akku | invertiert; Zustand **RUHE / EMPFANG / SENDEN** hell abgesetzt, „FM“ bzw. „DMR“, AFU/FREI, Zustand in kleiner Schrift im hellen Feld mit runden Ecken (Leiste bleibt durchgehend), Lautsprecher mit Stufe, Akku |
| 10–16 | Zone mit Zähler rechts | „Simplex 70cm“ bzw. „PMR446“, rechts Kanal x/n |
| 18–31 | Kanalnummer + Name groß | Nummer klein, Name doppelt groß |
| 33–41 | Ziel und Chips (TS, CC, Leistung) | Pfeil + Frequenz, Chips „12.5K“ und Leistung mit Balken |
| – | Mittelbereich „letzter Ruf“ | entfällt (kein Platz; bei FM gibt es keine Rufkennung) |
| 44–53 | S-Meter mit Skala | Feld „S“, Skala 1 3 5 7 9 +40, 13 Kästchen (9 S-Stufen, 4 × 10 dB), Wert rechts; beim Senden Feld „M“: Mikrofonpegel (AT1846S 0x1A Bits 15:8, Rohwert über dem Balken, 8 je Kästchen angenommen), Spur darunter = Restzeit, rechts Sekunden |
| 55–56 | schmaler Balken darunter | **Rauschpegel** live in Ruhe, volle Breite = Squelch-Schwelle (seit 1.2.0, Daniel); bei Empfang leer, beim Senden Restzeit |
| 57–63 | Belegungsleiste | kleine Schrift: [MENU] MENÜ links, [P1] BETRIEB bzw. [PTT] SENDEN / NUR EMPFANG rechts; Hinweise dunkel mit runden Ecken; beim Ruf ID und Dauer, Position; nach + / − die Lautstärke |

**Animation:** Pegel und Rauschabstand laufen zeitbasiert weich nach (hoch in etwa 40 ms, runter in etwa 250 ms),
die Kästchen füllen sich auf ein Hundertstel genau, die Spitzenwert-Marke hält 1,5 s und sinkt dann. Beim Senden
zeigt der Balken die verbleibende Sendezeit. Das Display bekommt bis zu 40 Bilder je Sekunde, aber nur geänderte
Seiten.

**Rauschabstand:** Die Originalfirmware liest dafür kein eigenes Register. Die Firmware merkt sich das Grundrauschen
(folgt Tiefen sofort, steigt nur mit 0,5 dB/s) und zeigt den Pegel darüber. Das ist eine Schätzung.

![Empfang als Animation aus dem Simulator](screenshots/firmware/empfang.gif)

## Bildschirme

Die Bilder stammen aus dem Simulator (`make -C firmware/n8 sim`), der dieselbe Oberfläche auf dem PC durchspielt.

| | | |
|---|---|---|
| ![Start](screenshots/firmware/01-start.png) | ![Ruhe](screenshots/firmware/02-afu.png) | ![Empfang](screenshots/firmware/02b-empfang.png) |
| Startbild | Ruhe: schwaches Signal unter der Squelch-Schwelle, Rauschabstand live | Empfang: S-Meter (Rauschabstand ausgeblendet) |
| ![PTT](screenshots/firmware/03-ptt-gesperrt.png) | ![Freifunk](screenshots/firmware/04-freifunk-pmr3.png) | ![Lautstärke](screenshots/firmware/05-lautstaerke.png) |
| PTT bei Menü › Senden = AUS | P1: Freifunk (PMR446) | + / −: Lautstärke 0–8 |
| ![Menü](screenshots/firmware/06-menue.png) | ![Senden](screenshots/firmware/07-senden.png) | ![Tastentest](screenshots/firmware/08-tastentest.png) |
| Menü: Squelch, Senden | Senden: „M“, Balken = Mikrofonpegel, Spur = Restzeit | Tastentest |
| ![Display](screenshots/firmware/09-display.png) | ![Info](screenshots/firmware/10-info.png) | ![Aus](screenshots/firmware/11-aus.png) |
| Kontrast, Licht-Abschaltzeit | Version, Zeitquelle, Abgleich, Akku, RF (USB oben) | Ausschalten |
| ![Kontakte](screenshots/firmware/12-kontakte.png) | ![Sprechgruppen](screenshots/firmware/13-sprechgruppen.png) | ![DMR Ruhe](screenshots/firmware/14-dmr-ruhe.png) |
| Menü › Kontakte | Menü › Sprechgruppen | DMR-Kanal in Ruhe |
| ![DMR Ruf](screenshots/firmware/15-dmr-ruf.png) | ![Talker Alias](screenshots/firmware/16-dmr-alias.png) | ![Position](screenshots/firmware/17-dmr-position.png) |
| DMR-Ruf eines Kontakts | Talker Alias (unbekannte ID) | Locator, km/h, Richtung |
| ![DMR-Test](screenshots/firmware/19-dmr-test.png) | ![Codec-Test](screenshots/firmware/20-codec-test.png) | ![Menü Betrieb](screenshots/firmware/23-menue-betrieb.png) |
| Menü › DMR-Test: Rohwerte des Basisbands | Menü › Codec-Test (Beispielwerte) | Menü › Betrieb (auch P1) |
| ![Frei DMR PMR 1](screenshots/firmware/21-frei-dmr-pmr1.png) | ![Frei DMR Ruf](screenshots/firmware/22-frei-dmr-ruf.png) | |
| Frei DMR: PMR446 Kanal 1 in Ruhe | Frei DMR: Ruf auf PMR446 | |
| ![DMR direkt](screenshots/firmware/26-dmr-direkt.png) | | |
| AFU DMR direkt: TS1/2 | | |
| ![LED-Test](screenshots/firmware/24-led-test.png) | ![Hinweis](screenshots/firmware/25-hinweis.png) | ![Mikrofon](screenshots/firmware/27-menue-mikrofon.png) |
| Menü › LED-Test: B0/B1 einzeln | Hinweis bleibt bis zur Bestätigung (LED blitzt gelb) | Menü › Mikrofon 1–6 |
| ![Audio-Test](screenshots/firmware/30-audio-test.png) | | |
| Menü › Audio-Test: NF-Weg Glied für Glied | | |
| ![Akku lädt](screenshots/firmware/28-akku-laedt.png) | ![Akku leer](screenshots/firmware/29-akku-leer.png) | |
| Laden: Balken laufen durch | Akku leer: Symbol blinkt | |

Mehr zum DMR-Teil: [dmr.md](dmr.md). Tests der Protokollschicht am PC: `make -C firmware/n8 test`.

## Bedienung

| Taste | Hauptanzeige | Menü |
|---|---|---|
| ▲ / ▼ | Kanal weiter/zurück (gedrückt halten wiederholt) | Eintrag wählen |
| MENU | Menü öffnen | Eintrag öffnen |
| ESC | – | zurück |
| P1 | Betriebsart weiter: AFU → Frei FM (PMR446) → Frei DMR (PMR446) → AFU; ebenso Menü › Betrieb | – |
| PTT | Senden (nur mit Menü › Senden = AN, sonst Grund in der Fußzeile) | – |
| + / − (Seite) | Lautstärke 0–8 | Lautstärke 0–8 |
| Ein/Aus 3 s | Ausschalten | Ausschalten |

Im Tastentest bleibt ESC selbst testbar: **ESC lang** drücken führt zurück.

## Aufbau

| Datei | Inhalt |
|---|---|
| `entry.S`, `n8.ld` | Einsprung mit Startsignatur 2C 11 01 C0, Kopie ins SRAM, eigene Ausnahmetabelle (wie die Sonde) |
| `board.c` | Watchdog, Takt wie die Originalfirmware (CPU 168 MHz, USB 48 MHz), Zeit aus Zeitgeber 1 (APB 42 MHz), Ausschalten |
| `adc.c`, `bat.c` | ADC des HR_C7000 (Akku an Kanal 2), Ladeerkennung C18, Akkustufen mit Hysterese |
| `lcd.c` | Display-Treiber (ST7565-Befehlssatz am SPI-Controller 0x140E0000), schreibt den Bildspeicher |
| `gfx.c`, `font.py` | Bildspeicher 128 × 64, Linien, Flächen, Text 5 × 7 in 1- bis 4-facher Größe, eigene Schrift |
| `keys_hw.c` | Tasten abfragen: direkte Tasten B8–B12, Matrix B13/B24 × B14–B16 |
| `keys.c` | Entprellen (30 ms), Ereignisse Drücken, Lang (0,8 s), Wiederholen (▲▼ und Lautstärke), Loslassen |
| `ui.c` | Oberfläche: Statuszeile, Hauptanzeige, Menü, Tastentest, Display, Info, Aus |
| `rf.c` | AT1846S: Software-I2C (A7/A8), Einschaltfolge, Empfang, RSSI, Stummschaltung, Senden mit Leistungsrampe, Antennenweg |
| `audio.c` | NF-Weg: Codec des HR_C7000 einschalten, Lautstärke, Lautsprecher bei offenem Squelch (B21/B22), Tonquelle B18 (FM analog / DMR und Töne aus dem Prozessor), Tonpuffer |
| `codec.c` | DMR-Codec aus der Spenderfirmware v1.06: Slot prüfen, laden, anschließen, Echtheitsprüfung, Decoder (docs/codec.md) |
| `voice.c` | DMR-Sprache: Burst aus dem Sprachpuffer 0x16000960, Rahmen dekodieren, Ring, Tonpuffer |
| `si2c.c` | Software-I2C (AT1846S an A7/A8, Sicherheitschip an A5/A6) |
| `cal.c` | Abgleichdaten aus dem Datenflash (Adresse 0, 154 Byte), DAC-Wert kleine Leistung je Frequenz; ab 1.7.0 auch Datenflash schreiben (nur oberhalb 1 MB) |
| `cp.c`, `cp_store.c` | Codeplug N8CP (Einstellungen, Kanäle, Kontakte) bauen, prüfen, übernehmen; Ablage im Datenflash und USB-Befehle 7–11 ([spec/codeplug.md](spec/codeplug.md)) |
| `usb.c` | USB-Diagnose wie die Sonde (1209:0001), zusätzlich Befehl 6 „Tasten“ |
| `sim/sim.c` | Simulator: spielt Tasten durch und schreibt die Bildschirme als Bilder |

Gebaut wird mit demselben C-SKY-GCC 14.2 wie die Sonde: `make -C firmware/n8` (Ergebnis `build/n8-gd73.bin`).
Die CI baut die Firmware bei jedem Push und prüft, dass `app/assets/firmware/n8-gd73.bin` dem Build entspricht.

## Testverlauf

- **0.1 (08.12.2026, 01:08):** Display blieb schwarz, Gerät nur an, solange Ein/Aus gedrückt war (und nur mit USB).
  Ursache: Die Firmware hat die Selbsthaltung B20 nicht gesetzt.
- **0.2:** B20 wird im Einsprung als Erstes auf 1 gelegt; Display-Start mit genau dem Zeitablauf der
  Originalfirmware, Licht erst nach dem ersten Bild; Ein/Aus schaltet erst aus, wenn sie nach dem Einschalten einmal
  losgelassen wurde.

- **0.2 (01:25):** Gerät bleibt an, Display arbeitet, ist aber sehr dunkel: Inhalt nur als Schatten zu sehen.
- **0.3:** Die Originalfirmware schaltet das Licht immer mit B17 **und B27** gemeinsam; 0.2 hatte nur B17. 0.3 schaltet
  beide. Unter Menü › Display lässt sich die Darstellung jetzt mit P1 invertieren (0xA7) und der Kontrast mit ▲▼
  einstellen, um den besten Wert am Gerät zu finden.

- **0.3 (01:41):** Display gut lesbar mit Kontrast 26, Invertieren war nicht nötig.
- **0.4:** Kontrast 26 fest als Vorgabe, Invertieren wieder entfernt.

- **0.4:** Kontrast 26 fest.
- **0.5:** Empfang: eigener AT1846S-Treiber (docs/at1846s.md), Frequenz je Kanal, Live-S-Meter aus dem RSSI (20-mal
  je Sekunde), Menü › Lautsprecher schaltet den NF-Verstärker (B18), Info zeigt Chip-Kennung und RSSI-Rohwert.

- **0.5 (08.12.2026, nachts):** noch nicht am Gerät gemeldet.
- **0.6:** weiter in der Originalfirmware nachgesehen ([originalfirmware-analyse.md](originalfirmware-analyse.md#nf-weg-nachgesehen-am-08122026)):
  - NF-Weg: Der NF-Verstärker B18 ist bei **0 an** (0.5 hatte ihn mit 1 eingeschaltet, also eher aus). Dazu
    gehören der Audioschalter B21 und die Stummschaltung B22 (60 ms Pause gegen Knacken) und die Einschaltfolge des
    Codecs im HR_C7000. 0.6 macht das wie das Original.
  - Lautstärke 0–8 mit + / − (Codec-Pegel und AT1846S 0x44, Tabellen wie das Original), Vorgabe 4.
  - Squelch über den gemittelten RSSI, Stufe 4 entspricht der Schwelle des Originals (45), Menü › Squelch 0–9.
  - Register 0x05 des AT1846S hängt von der Frequenz ab; normal 0x8763. 0.5 schrieb fest 0x8543 (Fehler).
  - Antennenweg: Pins B2–B4 bekommen die GPIO-Funktion (SYS 0x038 Bits 27–29) wie beim Original.
  - Senden wie das Original (Reihenfolge B4 aus, AT1846S senden, B3, B2, Leistung über eine Rampe am DAC), Leistung
    aus dem Geräteabgleich, immer die kleinere der beiden Tabellen. Grenzen siehe oben.

- **0.7:** Hauptanzeige im Aufbau des N8-GD-88 (siehe Leitlinie), eigene Kleinbuchstaben und Umlaute, kleine
  Skalenziffern, animiertes S-Meter mit Rauschabstand. Funk unverändert gegenüber 0.6.
- **0.7.1:** Rauschabstand nur noch in Ruhe live (Daniel), bei Empfang und Senden ausgeblendet.

- **1.0.1 (08.12.2026, abends):** Vocoder-Test „250 Rahmen, 6 ms, GLEICH, Ton gespielt“. Lautstärke und Kanalwahl
  gingen nicht. Ursache: Die Zeit lief nur geschätzt (Kerntimer zählt nicht, 250 Durchläufe ÷ 40 = 6 „ms“), viel zu
  schnell; die Tastenwiederholung setzte sofort ein und raste.
- **1.0.2:** Zeitgeber 1 wie im Original, Akku und Laden, Mikrofonverstärkung, Hub 0x59 korrigiert. Am Gerät
  prüfen: Info „TAKT/APB“, Vocoder-Test (erwartet eine echte Rechenzeit), ein kurzer Druck auf ▲▼ bzw. + / − = genau
  ein Schritt, Akku-Symbol und Info › Akku (mit und ohne Ladegerät).
- **1.0.2 am Gerät:** N8-Vocoder 226,8 ms je Rahmen, 11-mal zu langsam. Daniel: DMR-Codec aus der Spenderfirmware
  v1.06 beim Flashen holen.
- **1.3.0:** Codec-Slot ([codec.md](codec.md)), Menü › Codec-Test. Am Gerät prüfen: mit geladener v1.06 flashen,
  Codec-Test öffnen und ein Foto schicken (SLOT, CHIP, PRÜFUNG, MERKER, ZEIT).

## Was am Gerät noch zu prüfen ist

1. **Startet sie?** Erwartet: Startbild „N8 / GD-73 / Firmware 0.7.1“, danach die Hauptanzeige.
2. **Tasten:** Menü › Tastentest, jede Taste einmal drücken. Jede Taste muss ihr Feld füllen.
3. **Zeitquelle:** Menü › Info, zweite Zeile. „TAKT/APB“ heißt, Zeitgeber 1 zählt und alle Zeiten stimmen (ab 1.0.2).
   „TAKT (GESCH.)“ heißt, die Firmware zählt Schleifendurchläufe; dann sind Entprellen, Tastenwiederholung und
   Zeitgrenzen falsch (so war es bis 1.0.1).
4. **Kontrast und Licht:** Menü › Display. MENU wählt die Zeile, ▲▼ ändert. Bei „LICHT AUS NACH AUS“ muss das Licht ausgehen, sonst ist B17/B27 nicht das Hintergrundlicht.
5. **Ausschalten:** Ein/Aus 3 s halten. Das Gerät muss ausgehen (mit gestecktem USB kann es an bleiben).
6. **USB:** In der App unter „Sonde: am Gerät messen“ verbinden. Die Firmware meldet sich als „N8-GD-73 Firmware 0.7.1“.
7. **Hören:** Kanal mit Signal wählen (z. B. ein zweites Funkgerät auf PMR 1). Bei Signal zeigt die Fußzeile „FM RX“
   und der Lautsprecher spielt; + / − ändern die Lautstärke. Ohne Signal muss es still sein (Squelch 4).
8. **Info › Abgleich:** „OK DAC …“ heißt, die Abgleichdaten wurden gelesen. „FEHLT“: Senden bleibt gesperrt.
9. **Senden (Dummy-Last oder zweites Gerät daneben):** Menü › Senden = AN, PMR-Kanal, PTT. Fußzeile „SENDEN 180S“
   zählt herunter; das zweite Gerät muss den Träger hören. Nach dem Loslassen wieder Empfang.
