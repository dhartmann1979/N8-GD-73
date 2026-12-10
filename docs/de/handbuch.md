<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# N8-GD-73 – Handbuch

Eigene Firmware im N8-Design für das **Radioddity GD-73** (GD-73A, 70 cm) und das PC-Werkzeug **N8-GD-73**
(App für Linux, Windows und macOS sowie Kommandozeile). Dieses Handbuch beschreibt das erste Release **1.0.0**
(Firmware 1.0).

> **Stand der Firmware:** FM-Empfang und FM-Senden (nur mit Abgleich, nur erlaubte Kanäle), DMR-Anzeige mit
> Kontakten, Sprechgruppen, Talker Alias und Position, erster DMR-Empfangstest am Basisband, N8schicht-Vocoder an Bord.
> DMR-Sprache mit dem Codec aus der Spenderfirmware v1.06, DMR-Senden ab 1.9.0 eingebaut (ungetestet, im Menü
> gesperrt). Erste Sendeversuche bitte nur an einer Dummy-Last.

## Inhalt

1. [Sicherheit und Regeln](#1-sicherheit-und-regeln)
2. [Firmware aufspielen und zurück zur Originalfirmware](#2-firmware-aufspielen)
3. [Tasten](#3-tasten)
4. [Die Anzeige erklärt](#4-die-anzeige-erklärt)
5. [Betriebsarten AFU und Freifunk](#5-betriebsarten)
6. [Menü](#6-menü)
7. [DMR](#7-dmr)
8. [LED](#8-led)
9. [Testseiten](#9-testseiten)
10. [Bekannte Grenzen](#10-bekannte-grenzen)

## 1. Sicherheit und Regeln

- **Senden ist nach dem Einschalten immer AUS.** Erst *Menü › Senden = AN* gibt die PTT frei.
- Gesendet wird nur auf erlaubten Kanälen: **AFU** auf den Simplex-Kanälen im 70-cm-Band (430–440 MHz, Relais-
  ausgaben nur hören), **Freifunk** nur auf **PMR446** mit höchstens **500 mW** und **180 s** am Stück.
- Ohne gelesenen Abgleich (Leistungstabelle aus dem Datenflash des Geräts) sendet die Firmware nicht.
- AFU-Betrieb nur mit gültiger Zulassung. Erste Versuche an einer Dummy-Last.

## 2. Firmware aufspielen

**Update-Modus:** Gerät aus, **PTT halten**, einschalten (die LED leuchtet rot), USB-Kabel anstecken.

- **App:** *Firmware › Flashen* – „N8-Firmware“ wählen, unter „2. Codec-Spender“ einmal die **Originalfirmware
  v1.06** laden und schreiben. Danach startet das Gerät neu.
- **Kommandozeile:** `n8gd73 write n8-gd73.bin --codec GD-73_v1.06.bin` (die N8-Datei liegt jedem Release bei,
  v1.06 holt `n8gd73 fetch` bei Radioddity).
- **DMR-Codec:** Die N8-Firmware bringt keinen eigenen Sprachcodec mit. Die App schneidet ihn beim Schreiben aus
  der v1.06-Datei aus und schreibt ihn mit ([codec.md](../codec.md)). Ohne v1.06 geht FM, DMR bleibt ohne Sprache.
  Prüfen: *Menü › Codec-Test*.
- Unter Linux einmal die udev-Regel installieren (`packaging/linux/install-udev.sh`), siehe
  [linux-udev.md](../linux-udev.md).

**Zurück zur Originalfirmware:** genauso in den Update-Modus, dann in der App *Originalfirmware v1.06* laden und
schreiben (oder `n8gd73 fetch` und `n8gd73 write GD-73_v1.06.bin`). Der Bootloader des Geräts wird nie verändert.

**Originalfirmware mit N8-Optik (ab 2.0.0):** In *Firmware › Flashen* den Knopf **Original v1.06 + N8-Optik**
wählen (Schalter *N8-Optik einbauen* an). Die App setzt den Patch beim Schreiben in deine v1.06-Datei ein: N8-Startlogo,
N8-Schrift, flackerfreies Display, ab 2.1.0 Menülisten im N8-Stil (Kopfleiste mit Position, runde Auswahlbalken,
schmale Bildlaufleiste) und eine Hauptanzeige mit großem Zonennamen und großer Frequenz. Funk, Menüaufbau und
Bedienung bleiben die der Originalfirmware ([optik.md](../optik.md)). Bei Menüsprache Chinesisch bleiben Menüs im
Original.
Kommandozeile: `n8gd73 write GD-73_v1.06.bin --optik n8-gd73-optik.n8p`. Zurück zur reinen v1.06: Schalter aus und
neu schreiben.

**Codeplug der Originalfirmware (ab 2.0.0):** Gerät mit Originalfirmware normal einschalten (ohne PTT), USB stecken,
in der App *Grundeinstellungen › Codeplug der Originalfirmware v1.06 › Vom Gerät lesen*. Die App sichert jeden
gelesenen Stand als Datei; *Zum Gerät schreiben* liest vorher den alten Stand und sichert ihn ebenfalls.
Kommandozeile: `n8gd73 original lesen codeplug.bin` bzw. `n8gd73 original schreiben codeplug.bin`.

Ab 2.1.0 erscheinen nach dem Lesen (oder *Datei laden*) darunter **Zonen** und **Kanäle**: Zeile antippen zum
Bearbeiten von Name (höchstens 8 Zeichen), Empfangs- und Sendefrequenz bzw. der Kanalnummern einer Zone (bis 16);
*+ Kanal* hängt eine Kopie des letzten Kanals an, *+ Zone* eine leere Zone. Alle übrigen Kanaleinstellungen bleiben
wie gelesen. Danach *Zum Gerät schreiben* oder *Als Datei speichern*. Zonen und Kanäle einer Datei als JSON:
`n8gd73 original inhalt codeplug.bin`.

## 3. Tasten

| Taste | Hauptanzeige | Menü |
|---|---|---|
| ▲ / ▼ | Kanal weiter / zurück | Menüpunkt wählen |
| MENU | Menü öffnen | Punkt öffnen / umschalten |
| ESC | – (bestätigt Hinweise) | zurück |
| P1 | Betriebsart: AFU → Frei FM → Frei DMR → AFU | – |
| PTT | Senden (wenn erlaubt) | – |
| + / − | Lautstärke 0–16 (3 dB je Stufe) | Lautstärke |
| Ein/Aus | 3 s halten: ausschalten | 3 s halten: ausschalten |

Jede Taste bestätigt zuerst einen offenen **Hinweis** (gelb blitzende LED), bevor sie wieder ihre Aufgabe hat.

## 4. Die Anzeige erklärt

### FM-Kanal

![Display FM, nummeriert](../screenshots/handbuch/display-fm.png)

| Nr. | Bereich | Bedeutung |
|---|---|---|
| 1 | Zustand | **RUHE**, **EMPFANG** (Squelch offen bzw. DMR-Ruf) oder **SENDEN** – kleines helles Feld in der Kopfleiste |
| 2 | Art | **FM** oder **DMR** |
| 3 | Betriebsart | **AFU** oder **FREI** (Freifunk) |
| 4 | Lautstärke | Lautsprecher-Symbol und Stufe 0–16 |
| 5 | Akku | Ladestand in Prozent und Symbol mit drei Balken (voll) bis keiner; blinkt, wenn der Akku leer ist; beim Laden laufen die Balken durch, voll geladen stehen drei |
| 6 | Zone | Art der Kanalliste: SIMPLEX 70CM, DMR 70CM, PMR446, PMR446 DMR; beim Ruf das Ziel |
| 7 | Zähler | Kanal / Anzahl Kanäle |
| 8 | Kanalnummer | klein vor dem Namen |
| 9 | Kanalname | groß, geglättete Schrift; beim DMR-Ruf das Rufzeichen |
| 10 | Frequenz / Ziel | → Frequenz in MHz; auf DMR-Kanälen → TG |
| 11 | Badges | Raster (12.5K), Farbcode (CC1), Zeitschlitz (TS1, TS2, TS1/2), Leistung (0.5W) |
| 12 | S / T | **S** beim Empfang, **T** beim Senden |
| 13 | S-Meter | 9 Kästchen S1–S9, 4 Kästchen bis +40 dB, Strich = Spitzenwert; beim Senden (Feld „M“) der Mikrofonpegel mit Rohwert, die Spur darunter zeigt die Restzeit |
| 14 | Wert | S1–S9, +10…+40, „--“ ohne Signal; beim Senden Sekunden bis zur 180-s-Grenze |
| 15 | Rauschpegel | gepunktete Spur, in Ruhe live: zeigt den Pegel am Empfänger, volle Breite = Squelch-Schwelle (aus dem Abgleich des Geräts wie im Original). Bei Empfang leer, beim Senden die Restzeit |
| 16 | Belegungsleiste | Tasten als dunkle Badges mit ihrer Aufgabe; Hinweise, Lautstärke, beim Ruf ID und Dauer |

### DMR-Ruf

![Display DMR-Ruf, nummeriert](../screenshots/handbuch/display-dmr.png)

| Nr. | Bereich | Bedeutung |
|---|---|---|
| 1 | Zustand | EMPFANG während des Rufs |
| 2 | Ziel | → TG mit Name aus der Sprechgruppenliste bzw. Einzelruf |
| 3 | Rufzeichen | aus der Kontaktliste, sonst aus dem Talker Alias, sonst die ID |
| 4 | Name / Alias | Name aus der Kontaktliste oder Talker Alias |
| 5 | Zeitschlitz | TS1, TS2 oder TS1/2 |
| 6 | ID | DMR-ID des Rufers; mit GPS statt dessen Locator, km/h und Richtung |
| 7 | Dauer | Sekunden seit Rufbeginn |

Nach dem Ruf steht unten **ZULETZT** mit Rufzeichen und Zeit.

**Gestaltung:** Leisten laufen durch, zwischen allen Bereichen bleibt mindestens ein Pixel Luft, kleine Schrift für
Zone, Status und Belegungsleiste.

## 5. Betriebsarten

| Betriebsart | Kanäle | Senden |
|---|---|---|
| **AFU** | Anruf 433,500, Simplex 433,400 / 433,600, DMR direkt 433,450 (TS1/2), Relais 438,400 (FM), Relais DMR 439,100 (TS1, TG 262) | FM- und DMR-Simplex (DMR nur mit *Menü › DMR-Senden = AN*), Relais nur hören |
| **Frei FM** | PMR446 Kanal 1–16 (446,00625 MHz + n × 12,5 kHz) | FM, 500 mW, 180 s |
| **Frei DMR** | PMR446 Kanal 1–16, Farbcode 1, beide Zeitschlitze | noch nicht |

Umschalten mit **P1** oder *Menü › Betrieb*. Zwischen Frei FM und Frei DMR bleibt der Kanal stehen. Die Kanalliste
kommt später per CPS ins Gerät.

| ![AFU](../screenshots/firmware/02-afu.png) | ![Frei FM](../screenshots/firmware/04-freifunk-pmr3.png) | ![Frei DMR](../screenshots/firmware/21-frei-dmr-pmr1.png) |
|---|---|---|
| AFU, FM-Simplex | Frei FM, PMR446 | Frei DMR, PMR446 |

## 6. Menü

![Menü](../screenshots/firmware/06-menue.png)

| Punkt | Wirkung |
|---|---|
| BETRIEB | AFU / FREI FM / FREI DMR (wie P1) |
| KONTAKTE | Kontaktliste (Rufzeichen, Name, ID), ▲▼ blättern |
| SPRECHGRUPPEN | Sprechgruppen (TG und Name) |
| SQUELCH | AUS oder Stufe 1–9 (4 = wie Originalfirmware) |
| MIKROFON | Mikrofonverstärkung 1–10 (Vorgabe 3; 7–10 entsprechen den Original-Stufen 2–6), wirkt beim Senden |
| FM-TON | Weg der FM-NF: C7000 (Vorgabe, über den HR_C7000 und seinen Codec, Lautstärke regelbar) oder ANALOG (direkt vom Funkchip zum Verstärker) |
| LEISTUNG | 0.5W, 0.8W, 1W, 1.5W, 2W (MENU schaltet weiter). 0,5 W und 2 W kommen aus dem Abgleich des Geräts, die Stufen dazwischen sind gerechnet. Im Freifunk fest 0,5 W |
| SENDEN | AN / AUS – nach dem Einschalten immer AUS |
| DMR-SENDEN | AN / AUS – zusätzliche Sperre nur für DMR, nach dem Einschalten immer AUS, wird nicht gespeichert. Gesendet wird nur auf AFU-Simplex-Kanälen, mit eigener DMR-ID aus dem CPS und dem Codec aus v1.06 |
| DISPLAY | MENU wählt die Zeile, ▲▼ ändert: Kontrast (0–63) und „LICHT AUS NACH“ (AUS, 5 S, 10 S, 15 S, 20 S, 30 S, 1 MIN, 2 MIN, IMMER AN; Vorgabe 10 S). Jede Taste, Empfang, Senden und Hinweise schalten das Licht wieder an. |
| TASTENTEST | zeigt jede gedrückte Taste; ESC lang = zurück |
| DMR-TEST | Rohwerte des DMR-Basisbands: letzter Burst (390), Schlitzstatus (41C), SPRACHE = Bursts / Rahmen / Fehler, IRQ = TX-Schlitz / RX-Schlitz / Systemliste / Neustarts, LC/Fehler mit Farbcode |
| CODEC-TEST | zeigt, ob der DMR-Codec aus v1.06 mitgeschrieben wurde (SLOT), ob der Sicherheitschip des Geräts antwortet (CHIP 0X7A), das Ergebnis der Echtheitsprüfung und eine Probe des Decoders (DEKODER: Zeit für 200 ms Sprache, Fehler, Spitzenwert) |
| AUDIO-TEST | schaltet Tonquelle B18 (CPU statt AT1846S), Audioschalter, Stummschaltung, RF-NF, 440-Hz-Ton laufend nachgefüllt (TON TAKT A0, zeigt AN HW oder AN UHR) und fester 1-kHz-Ton im Wiedergabepuffer (TON PUFFER A0) – beide schalten den Lautsprecher selbst ein – und Codec-Bit einzeln (▲▼ wählen, MENU schalten, P1 alle) |
| LED-TEST | schaltet die LED-Pins einzeln (Farbzuordnung prüfen) |
| INFO | Firmware, NF (Lautstärke-Register 0x44 zurückgelesen, Tonquelle ANALOG/CPU), Abgleich, Akku (Spannung geschätzt, Messwert, LÄDT/VOLL), RF-Chip, Laufzeit; „USB“ oben, wenn verbunden |
| AUSSCHALTEN | Gerät aus |

| ![Kontakte](../screenshots/firmware/12-kontakte.png) | ![Sprechgruppen](../screenshots/firmware/13-sprechgruppen.png) | ![Info](../screenshots/firmware/10-info.png) |
|---|---|---|

## 7. DMR

- Rufe zeigen Ziel, Rufzeichen, Name bzw. **Talker Alias**, Zeitschlitz und ID.
- Sendet die Gegenstation ihre **Position** mit (GPS im Embedded LC), stehen unten Locator, Geschwindigkeit und
  Richtung.
- Kontakte und Sprechgruppen schreibt das CPS (*CPS › Kontakte & Sprechgruppen*, dann „Zum Gerät schreiben“).

### DMR senden (ab 1.9.0, ungetestet)

1. Im CPS unter *Grundeinstellungen* die eigene **DMR-ID** eintragen und zum Gerät schreiben.
2. Beim Flashen muss der **Codec aus v1.06** mitgeschrieben worden sein (*Menü › Codec-Test*: SLOT BEREIT).
3. *Menü › Senden = AN* **und** *Menü › DMR-Senden = AN*.
4. AFU-DMR-Simplexkanal wählen, PTT drücken. Gesendet wird ein Gruppenruf an die Sprechgruppe des Kanals (ohne
   Eintrag TG 9), Zeitschlitz und Farbcode aus dem Kanal.

Fehlt etwas, nennt der Hinweis den Grund: „DMR-Senden aus: MENU“, „DMR-ID fehlt (CPS)“ oder „Codec fehlt“.
**Erster Test nur an einer Dummy-Last.** Im Freifunk (Frei DMR) bleibt DMR-Senden gesperrt.

![DMR-Senden](../screenshots/firmware/31-menue-dmr-senden.png)

| ![Ruf](../screenshots/firmware/15-dmr-ruf.png) | ![Alias](../screenshots/firmware/16-dmr-alias.png) | ![Position](../screenshots/firmware/17-dmr-position.png) |
|---|---|---|
| Ruf eines Kontakts | Talker Alias | Position, km/h, Richtung |

## 8. LED

| Farbe | Bedeutung |
|---|---|
| Grün | Empfang (FM: Squelch offen, DMR: laufender Ruf) |
| Rot | Senden |
| Gelb, blitzend | offener Hinweis, z. B. „KEIN SENDEKANAL“ oder „ZEIT UM“ – blitzt, bis eine Taste ihn bestätigt |
| Nur beim Laden: Rot / Gelb / Grün | Ladestand: rot unter 34 %, gelb 34–89 %, grün ab 90 % (voll) |

Vorrang: Senden vor Empfang vor Hinweis vor Ladestand. Ohne Ladekabel ist die LED in Ruhe aus.

![Hinweis](../screenshots/firmware/25-hinweis.png)

Die LED hängt an zwei Pins (B0, B1). Falls Farben vertauscht sind: *Menü › LED-Test* durchschalten und die Farben
melden.

## 9. Testseiten

| ![Tastentest](../screenshots/firmware/08-tastentest.png) | ![DMR-Test](../screenshots/firmware/19-dmr-test.png) | ![Codec-Test](../screenshots/firmware/20-codec-test.png) |
|---|---|---|
| Tastentest | DMR-Test | Codec-Test |

## 10. Bekannte Grenzen

- DMR: Der Codec wird geladen und geprüft, Sprache wird aber noch nicht ausgegeben; Senden in DMR fehlt.
- Kanalliste, Grundeinstellungen, Kontakte und Sprechgruppen schreibt das CPS ins Gerät (CPS › „Zum Gerät
  schreiben“, Funkgerät normal eingeschaltet am USB). Einstellungen aus dem Menü (Lautstärke, Mikrofon, Kanal,
  Squelch, Licht, Leistung, Betriebsart, Kontrast) speichert das Gerät 5 s nach der letzten Änderung und beim
  Ausschalten.
- Akkuspannung nur geschätzt (Schwellen wie das Original); LED-Farben noch nicht am Gerät bestätigt.
- Die Originalfirmware lässt sich jederzeit zurückspielen (Abschnitt 2).

---
Firmware: GPL-3.0-or-later (enthält den N8schicht-Vocoder) · App und CPS: MIT · © 2026 Die N8schicht
