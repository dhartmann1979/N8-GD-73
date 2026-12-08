<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# N8-GD-73-Firmware

Die eigene Firmware für das GD-73 entsteht in [`firmware/n8`](../firmware/n8). Sie baut auf dem auf, was Sonde 0.13 am
Gerät gezeigt hat (Start, Takt, USB, Display) und auf der gemessenen Tastenbelegung
([originalfirmware-analyse.md](originalfirmware-analyse.md#tastenbelegung-gemessen-am-08122026-mit-sonde-013-und-dem-tasten-assistenten)).

> [!IMPORTANT]
> **Stand 0.5: nur Empfang (FM).** Der AT1846S wird eingeschaltet und empfängt auf dem gewählten Kanal, das
> S-Meter zeigt den Pegel. Gesendet wird nie: Sendeweg (B2, B3) bleibt aus, PTT zeigt „Senden gesperrt“. Zurück zur Originalfirmware geht es jederzeit:
> PTT halten, einschalten, v1.06 schreiben.

## Leitlinie (Daniel, 08.12.2026)

Das N8-GD-73 bekommt **kein DualWatch**, nur Simplex: eine Hauptanzeige, gestaltet wie der Haupt-VFO/Kanal beim
N8-GD-88, im N8-Design, mit **Live-S-Meter**, und alles butterweich und schnell. Umsetzung in 0.1:

- Statuszeile (invertiert): Betriebsart links, Kanal in der Mitte, Akku rechts.
- Kanalname, darunter die Frequenz groß (Ziffern dreifach, schmaler Punkt; bei PMR446 die letzten zwei Stellen
  klein dahinter).
- S-Meter mit 23 Segmenten (S1–S9 in halben Stufen, dann bis +40 dB), Spitzenwert-Marke hält 1,5 s, Wert rechts
  (S0–S9 bzw. +10 … +40). Ohne RF-Teil bleibt es leer („-“); den Pegel liefert später der AT1846S.
- Fußzeile: Modulation und Raster, Leistung, „SIMPLEX“; bei PTT „Senden gesperrt“.
- Schnell: bis 40 Bilder je Sekunde, das Display bekommt nur die geänderten Seiten (8 Zeilen hoch) geschickt.

## Bildschirme

Die Bilder stammen aus dem Simulator (`make -C firmware/n8 sim`), der dieselbe Oberfläche auf dem PC durchspielt.

| | | |
|---|---|---|
| ![Start](screenshots/firmware/01-start.png) | ![AFU](screenshots/firmware/02-afu.png) | ![PTT](screenshots/firmware/03-ptt-gesperrt.png) |
| Startbild (1,5 s oder bis eine Taste kommt) | Hauptanzeige AFU: Kanal, Name, Frequenz groß, S-Meter (Beispielpegel im Simulator) | PTT: „Senden gesperrt“ |
| ![Freifunk](screenshots/firmware/04-freifunk-pmr3.png) | ![Menü](screenshots/firmware/05-menue.png) | ![Tastentest](screenshots/firmware/06-tastentest.png) |
| P1 schaltet AFU/Freifunk (PMR446-Kanäle) | MENU: Menü | Tastentest: jede Taste leuchtet beim Drücken |
| ![Display](screenshots/firmware/07-display.png) | ![Info](screenshots/firmware/08-info.png) | ![Aus](screenshots/firmware/09-aus.png) |
| Kontrast (▲▼, Vorgabe 26), Licht (MENU) | Version, Takt, Zeitquelle, USB, Laufzeit, Ausnahmen | Ein/Aus 3 s: Ausschalten |

## Bedienung

| Taste | Hauptanzeige | Menü |
|---|---|---|
| ▲ / ▼ | Kanal weiter/zurück (gedrückt halten wiederholt) | Eintrag wählen |
| MENU | Menü öffnen | Eintrag öffnen |
| ESC | – | zurück |
| P1 | Betriebsart AFU ↔ Freifunk | – |
| PTT | „Senden gesperrt“ | – |
| Ein/Aus 3 s | Ausschalten | Ausschalten |

Im Tastentest bleibt ESC selbst testbar: **ESC lang** drücken führt zurück.

## Aufbau

| Datei | Inhalt |
|---|---|
| `entry.S`, `n8.ld` | Einsprung mit Startsignatur 2C 11 01 C0, Kopie ins SRAM, eigene Ausnahmetabelle (wie die Sonde) |
| `board.c` | Watchdog, Takt wie die Originalfirmware (CPU 168 MHz, USB 48 MHz), Zeit, Ausschalten |
| `lcd.c` | Display-Treiber (ST7565-Befehlssatz am SPI-Controller 0x140E0000), schreibt den Bildspeicher |
| `gfx.c`, `font.py` | Bildspeicher 128 × 64, Linien, Flächen, Text 5 × 7 in 1- bis 4-facher Größe, eigene Schrift |
| `keys_hw.c` | Tasten abfragen: direkte Tasten B8–B12, Matrix B13/B24 × B14–B16 |
| `keys.c` | Entprellen (30 ms), Ereignisse Drücken, Lang (0,8 s), Wiederholen (▲▼ und Lautstärke), Loslassen |
| `ui.c` | Oberfläche: Statuszeile, Hauptanzeige, Menü, Tastentest, Display, Info, Aus |
| `rf.c` | AT1846S: Software-I2C (A7/A8), Einschaltfolge, Empfang, RSSI, Antennenweg, NF-Verstärker |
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

## Was am Gerät noch zu prüfen ist

1. **Startet sie?** Erwartet: Startbild „N8 / GD-73 / Firmware 0.5“, danach die Hauptanzeige.
2. **Tasten:** Menü › Tastentest, jede Taste einmal drücken. Jede Taste muss ihr Feld füllen.
3. **Zeitquelle:** Menü › Info › „Zeit“. „Kerntimer“ heißt, der CK803-Zeitgeber zählt und alle Zeiten stimmen.
   „Geschätzt“ heißt, die Firmware zählt Schleifendurchläufe; dann sind Entprellen und „lang drücken“ nur ungefähr.
4. **Kontrast und Licht:** Menü › Display. Bleibt das Licht bei „Aus“ an, ist B17 nicht das Hintergrundlicht.
5. **Ausschalten:** Ein/Aus 3 s halten. Das Gerät muss ausgehen (mit gestecktem USB kann es an bleiben).
6. **USB:** In der App unter „Sonde: am Gerät messen“ verbinden. Die Firmware meldet sich als „N8-GD-73 Firmware 0.5“.
