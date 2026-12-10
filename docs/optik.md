<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# N8-Optik für die Originalfirmware v1.06

Stand: 10.12.2026. Wunsch von Daniel: die Optik der eigenen N8-Firmware in die Originalfirmware des GD-73 übernehmen,
flashbar über die App. Funk, Menüs, Codeplug und DMR bleiben die des Herstellers; nur das Display bekommt das
N8-Aussehen.

## Grundsatz

- **Nur ein Patch, keine veränderte Herstellerdatei.** Im Repository und in den Releases liegt nur unser eigener Code
  (`firmware/optik`, GPL-3.0-or-later), unsere eigene Schrift und eine Liste von Einsprungstellen (Adressen). Die App
  wendet den Patch beim Flashen auf die Originalfirmware v1.06 an, die sie selbst bei Radioddity lädt oder die der
  Nutzer wählt (Prüfung per SHA-256). Das Ergebnis wird nur ans Funkgerät geschrieben und nirgends gespeichert.
- **Nachsehen, alles neu bauen** (Regel seit 08.12.2026, siehe [originalfirmware-analyse.md](originalfirmware-analyse.md)):
  Die Befunde unten sind in eigenen Worten beschrieben.
- **Rückweg:** In der App den Schalter „N8-Optik einbauen“ ausschalten und v1.06 schreiben. Der Bootloader bleibt wie
  immer unberührt (PTT halten, einschalten).

## Was in v1.06 nachgesehen wurde

| Befund | Bedeutung für den Patch |
|---|---|
| Die Firmware hat **keinen Bildspeicher**, sie schreibt direkt ins Display. Jedes Byte läuft durch genau zwei kleine Routinen: „Befehl“ (A0 = C6 low, SPI Nr. 2) und „Daten“ (A0 high). | Beide Routinen ersetzen wir. Damit läuft alles, was die Firmware zeichnet, in einen eigenen Schattenspeicher. |
| Alle Zeichenroutinen schützen sich gegenseitig mit **einer Sperre** des Betriebssystems (µC/OS-III). | Unser Task holt sich dieselbe Sperre, bevor er den Schattenspeicher kopiert: kein halbes Bild. |
| **ASCII-Zeichen** (32–126) kommen aus einer **Tabelle im Programmflash** (8 × 16 Punkte, je 16 Byte: obere Seite, untere Seite). Chinesische Zeichen und andere Unicode-Zeichen (16 × 16) liegen im externen Datenflash. Texte sind UTF-8. | Die Tabelle wird durch die N8-Schrift ersetzt (reiner Datenteil, kein Code). |
| Das **Startbild** ist ein 1-Bit-BMP im externen Datenflash. Ob es erscheint, regelt eine Einstellung (Bild, Text oder nichts). | Die Routine „Startbild zeichnen“ wird durch das N8-Startlogo ersetzt. |
| Menüs zeichnen einen **Rahmen** (Linie oben, unten, links, rechts), einige mit Titelzeile, Listen eine **Bildlaufleiste** rechts (Spalten 120–126). Jedes Menübild entsteht gleich: Bild löschen, Rahmen, Titel, je sichtbarer Zeile eine Menüzeile (Seite 3 und 6, zwei Zeilen je Bild), zuletzt die Bildlaufleiste mit Anzahl und Position. | Stufe 2 merkt sich Titel, Zeilen und Position und zeichnet daraus eine N8-Liste. |
| **Hauptanzeige:** Symbolzeile (Feldstärke, Leistung, Betriebsart, Akku) auf Seite 0–1, gestrichelte Linie, Zonenname (UTF-16) auf Seite 3, Frequenz (printf `%f`, MHz) auf Seite 6. Zeichen auf Seite 6 landen in den Zeilen 46–57 (nicht genau auf der Seitengrenze). | Stufe 3 zeichnet Zonenname und Frequenz groß und geglättet neu, solange dort nichts anderes steht. |
| Programmflash: v1.06 endet bei 0x03084A0B. **Bis 0x03100000 ist alles frei** und wird von v1.06 nicht benutzt (rund 490 KB). | Unser Code liegt ab 0x03085000 und läuft direkt aus dem Flash (wie fast die ganze Originalfirmware). |
| SRAM: v1.06 belegt 0x10000–0x552CF (Code, Daten, .bss) und den Startstapel bis 0x562CF. Darüber benutzt v1.06 nichts. | Unsere Variablen liegen bei 0x56400–0x57FFF (7 KB, davon 5,8 KB belegt). |
| Die Taskanlage des Betriebssystems ist von außen aufrufbar; Tasks der Originalfirmware laufen mit Priorität 18 bis 38. | Unser Display-Task läuft mit 45, also nach allen anderen. |

## Wie der Patch arbeitet

1. **Start:** Der Startcode von v1.06 ruft am Ende die Hauptfunktion auf. Dieser Aufruf geht jetzt zuerst an
   `n8_start`, das unseren RAM-Bereich löscht (die Originalfirmware löscht nur ihren eigenen) und dann weitermacht.
2. **Display-Schicht** (`optik.c`): `n8_lcd_cmd` und `n8_lcd_data` ersetzen die beiden Display-Routinen. Seiten- und
   Spaltenbefehle stellen nur den Schreibzeiger, Datenbytes landen im Schattenspeicher (8 Seiten × 132 Spalten).
   Andere Befehle (Einschalten, Kontrast, Anzeige aus/an) gehen in eine kleine Warteschlange und werden vom Task in
   der richtigen Reihenfolge geschickt; vor dem Start des Tasks (Einschaltfolge) direkt.
3. **N8-Task:** Wird im Einschaltablauf des Displays gestartet (der Aufruf der Einschaltfolge zeigt auf
   `n8_lcd_power_on`). Alle 20 ms: Hat die Originalfirmware gezeichnet und ist seit einem Takt fertig, holt er die
   Zeichensperre, kopiert den Schattenspeicher, gibt die Sperre frei, setzt das N8-Bild zusammen (`compose.c`) und
   schickt nur die Seiten, die sich geändert haben. Folge: kein Flackern mehr, wenn die Originalfirmware Bildteile
   löscht und neu zeichnet.
4. **Startlogo:** `n8_boot_logo` ersetzt das Startbild aus dem Datenflash. Der Task zeigt das N8-Logo (Mond, Sterne,
   „N8“, GD-73, „ORIGINAL V1.06“, Version der Optik), bis die Originalfirmware wieder etwas zeichnet.
5. **N8-Schrift:** `font16.py` erzeugt aus unseren 5 × 7-Zeichen (`firmware/n8/font.py`) eine schlanke 5 × 14-Schrift
   mit geglätteten Schrägen und schreibt sie über die ASCII-Tabelle von v1.06.
6. **Menüs (Stufe 2, ab 2.1.0):** `n8_clear` ersetzt „ganzes Bild löschen“ und setzt die gemerkten Menüteile zurück.
   `n8_title` und `n8_item` ersetzen Titelzeile und Menüzeile: Text, Seite und Auswahl merken, dann über die
   Textroutine von v1.06 genauso zeichnen wie vorher. An den sechs Aufrufstellen der Bildlaufleiste merkt `n8_scroll`
   Anzahl und Position. `compose.c` macht daraus: invertierte Kopfleiste (9 Punkte, Titel in Großbuchstaben, rechts
   „Position/Anzahl“), zwei Zeilen zu 26 Punkten mit dem Symbol der Originalfirmware und dem Text in der N8-Schrift,
   gewählte Zeile invertiert mit runden Ecken, schmale gepunktete Bildlaufleiste mit 3 Punkte breitem Schieber.
   Zeichnet die Originalfirmware nach dem letzten Menüteil noch etwas (z. B. eine Meldung), bleibt das Originalbild.
   Texte mit chinesischen Zeichen bleiben ebenfalls im Original (Menüsprache Chinesisch).
7. **Hauptanzeige und Namenslisten (Stufe 3, ab 2.1.0):** `n8_label` sitzt an allen 24 Aufrufstellen der
   Namensroutine (UTF-16-Text, z. B. Zonen- und Kanalnamen), `n8_ptext` in den beiden printf-artigen Textroutinen
   (z. B. Frequenz). Beide merken je Seite den Text und eine Prüfsumme der Zeile (Seiten *p*−1 … *p*+1, Spalten
   20–118). Stimmt die Prüfsumme beim Zusammensetzen noch, hat die Originalfirmware dort nichts anderes gezeichnet,
   und `compose.c` zeichnet die Zeile neu: auf der Hauptanzeige Zonenname und Frequenz groß und geglättet (N8-Schrift
   doppelt, wie in der N8-Firmware), die Symbolzeile bleibt, darunter eine durchgehende Linie statt der gestrichelten.
   Listen, deren Zeilen Namen sind (Zonenauswahl), werden wie Menüs dargestellt.

### Einsprungstellen (`firmware/optik/hooks.txt`)

| Adresse | Art | Was |
|---|---|---|
| 0x0301A074 | Aufruf umbiegen | Startcode → `n8_start` |
| 0x0301DFCC | Routine ersetzen | Display-Befehl → `n8_lcd_cmd` |
| 0x0301E044 | Routine ersetzen | Display-Daten → `n8_lcd_data` |
| 0x0301E064 | Routine ersetzen | Startbild → `n8_boot_logo` |
| 0x0301E5DA | Aufruf umbiegen | Display-Einschaltfolge → `n8_lcd_power_on` (startet den Task) |
| 0x03060784 | Daten | 95 × 16 Byte N8-Schrift |
| 0x0301E584 | Routine ersetzen | Bild löschen → `n8_clear` |
| 0x0301F548 | Routine ersetzen | Titelzeile → `n8_title` |
| 0x0301F588 | Routine ersetzen | Menüzeile → `n8_item` |
| 6 Stellen (0x0302968E …) | Aufruf umbiegen | Bildlaufleiste → `n8_scroll` |
| 24 Stellen (0x0301B63E …) | Aufruf umbiegen | Namensroutine (UTF-16) → `n8_label` |
| 0x0301F5E6, 0x0301F644 | Aufruf umbiegen | fertiger Text der printf-artigen Routinen → `n8_ptext` |

„Routine ersetzen“ schreibt an den Anfang der Routine `lrw r12, Ziel; jmp r12` mit der Zieladresse dahinter (höchstens
12 Byte, r12 ist nach der Aufrufkonvention frei). „Aufruf umbiegen“ ersetzt einen 32-Bit-`bsr` durch einen auf unsere
Funktion.

### Aufgerufene Routinen von v1.06 (`firmware/optik/stock.h`)

Pin setzen/löschen (für A0), SPI schreiben (Display = SPI Nr. 2), Warten in ms (Takt des Betriebssystems 10 ms),
Sperre belegen/freigeben, Task anlegen (µC/OS-III, 13 Argumente). Ab 2.1.0 außerdem: Text in 8 × 16-Zellen
(seite, x, text, invers), Textbreite in Zellen, Bildlaufleiste, Namensroutine (UTF-16), und die Zeichentabelle
selbst (unsere N8-Schrift) zum Zeichnen der Menüzeilen.

## Patch-Datei (`*.n8p`)

Gebaut mit `make -C firmware/optik` (`mkpatch.py`), liegt in der App unter `assets/firmware/n8-gd73-optik.n8p`; die
CI prüft, dass beide gleich sind. Aufbau (Little Endian):

| Versatz | Inhalt |
|---|---|
| 0 | `N8OPTIK1` |
| 8 | Formatversion 1, Optik-Version (Haupt << 16 \| Neben << 8 \| Fehler), Codeadresse, Codelänge, Anzahl Einträge, 0, 0 |
| 36 | SHA-256 der Originalfirmware, auf die der Patch passt (v1.06) |
| 68 | Einträge: Adresse, Länge, Bytes (auf 4 Byte aufgefüllt) |
| … | eigener Code (auf 4 Byte aufgefüllt) |
| Ende | CRC-32 über alles davor |

Anwenden (`OptikPatch.apply` in `packages/n8_gd73/lib/src/optik.dart`): SHA-256 der Grundlage prüfen, Einträge
schreiben (nur innerhalb von v1.06), mit 0xFF bis zur Codeadresse auffüllen, Code anhängen.

Kommandozeile:

```sh
n8gd73 optik GD-73_v1.06.bin n8-gd73-optik.n8p              # prüfen und anwenden, ohne Gerät
n8gd73 write GD-73_v1.06.bin --optik n8-gd73-optik.n8p      # mit N8-Optik schreiben
```

## Stufen

| Stufe | Inhalt | Stand |
|---|---|---|
| 1 | Patch-Rahmen, Display-Schicht mit eigenem Task, N8-Schrift, N8-Startlogo, flackerfreies Bild | 2.0.0, im Simulator geprüft, am Gerät offen |
| 2 | Menüs und Listen im N8-Stil (Kopfleiste mit Position, Zeilen mit runden Auswahlbalken, schmale Bildlaufleiste) | 2.1.0, im Simulator geprüft, am Gerät offen |
| 3 | Hauptanzeige: Zonenname und Frequenz groß und geglättet, durchgehende Linie; Zonenauswahl als N8-Liste | 2.1.0, im Simulator geprüft; Symbolzeile, S-Meter und Fußzeile im N8-Stil folgen (dafür fehlt noch die Bedeutung der Symbole) |
| 4 | CPS für den Codeplug der Originalfirmware | 2.0.0: lesen, sichern, schreiben; 2.1.0: Zonen und Kanäle (Name, Frequenzen, Belegung) bearbeiten (`docs/spec/original-codeplug.md`); Kontakte und übrige Kanalfelder folgen |

## Simulator (`tools/emu/gd73emu.py`)

Damit niemand ein ungeprüftes Abbild flasht, läuft die Originalfirmware – mit oder ohne Patch – auf dem PC. Der
Simulator führt den C-SKY-Code aus (objdump zerlegt, jede Zeile wird eine kleine Python-Funktion, PyPy macht es
erträglich schnell) und bildet nach, was v1.06 zum Laufen braucht: Takt und Zeitgeber (Betriebssystem-Takt
10 ms), Interrupt-Controller, GPIO mit Interrupts und der Tastenmatrix (Spalten B13/B24, Zeilen B14–B16),
SPI-Display, SPI-Datenflash, I2C-Controller, ADC. Die Echtheitsprüfung mit dem Sicherheitschip liefert im
Simulator „echt“ (im Gerät antwortet der Chip selbst). Funk ist nur Speicher.

```
pypy3 tools/emu/gd73emu.py GD-73_v1.06.bin --patch firmware/optik/build/n8-gd73-optik.n8p \
      --cross /opt/csky-elf/bin/csky-elf- --skript ablauf.txt -o bilder/
```

Skriptzeilen: `datenflash ADR HEX…` (vor dem Start Datenflash vorgeben, z. B. `0x522 59 5A AA FE 54` als
Codeplug-Kennung, `0x5B1 01` Menüsprache Englisch, `0x5D0 02` Startbild), `taste EIN 2050` (Einschalten),
`taste MENU|ESC|AUF|AB|P1|P2|SEITE|LAUTER|LEISER|PTT [ms]`, `warte MS`, `bild NAME`, `sichern DATEI`
(Zustand speichern, mit `--laden` weitermachen). Der Start bis zur Hauptanzeige dauert im Simulator etwa 7 s
Gerätezeit (rund 1,5 min Rechenzeit).

Gefunden hat der Simulator gleich einen Fehler, bevor ihn jemand am Gerät sah: In der ersten Fassung der
Display-Schicht verschluckte die Entprellung jede Änderung, das Display blieb nach dem ersten Bild leer
(behoben in 2.0.0).

<img src="screenshots/optik/vergleich-original-n8.png" width="520" alt="Links Original v1.06, rechts mit N8-Optik (Simulator)">

Links Original v1.06, rechts mit N8-Optik 2.1.0 (Hauptanzeige, Menü, Untermenü), jeweils mit dem Testcodeplug
`tools/emu/testcodeplug.txt` (eigene Testdaten: eine Zone „PMR446“ mit einem Kanal auf 446,00625 MHz; als Skript
direkt lauffähig).
