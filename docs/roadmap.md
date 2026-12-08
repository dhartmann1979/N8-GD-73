<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Fahrplan N8-GD-73

| Schritt | Inhalt | Stand |
|---|---|---|
| 1 | Herstellerpaket sichern, Abbild prüfen (Verschlüsselung, Ladeadresse) | ✅ unverschlüsselt, 0x0301A000 |
| 2 | Update-Protokoll aus `UsbUpgrade.exe` | ✅ dokumentiert |
| 3 | Funktionskarte gegen DM-32UV | ✅ erste Fassung (168 Funktionen) |
| 4 | Projekt komplett in Dart: Kern, Kommandozeile, Flutter-App (Windows, Linux, macOS) | ✅ 0.2.0 |
| 5 | CPS: Betriebsart AFU/Freifunk, Grundeinstellungen, Band-/Frequenzpläne, RepeaterMap, verschlüsselte DB | ✅ 0.3.0 |
| 6 | Flasher am Gerät: Chip-ID lesen, dann die Originalfirmware neu schreiben | ✅ 0.3.6 (v1.06 → v1.05, 49 min); 0.4.0: 7 min |
| 7 | Hardware: Platinenfotos (RF-Chip, Display, SPI-Flash), Pinbelegung | 🔶 AT1846S und M25PE16 bekannt; Display offen. Pins mit der [Sonde](sonde.md) messen (0.5.0; Start aus dem Bootloader in Klärung, 0.5.2) |
| 8 | C-SKY-Disassembler einrichten, Treiber für Display/Tasten/RF im Abbild finden | 🔶 0.5.3: Disassembler läuft (eigener Compiler), Takt und USB verstanden ([Analyse](originalfirmware-analyse.md)); Display und Verdrahtung in Arbeit |
| 9 | Vollständiges Flash-Abbild lesen (Bootloader + Kalibrierung) als Sicherung, über USB | offen |
| 10 | Firmware-Basis festlegen: Board `gd73` in der N8-GD-88-Codebasis (RadioFoundry `hrc7000`, C) – siehe Hinweis unten | offen |
| 11 | FM, dann DMR mit dem Vokoder der N8schicht (siehe unten) | offen |
| 12 | N8-Design (Kacheln, Iconset, Banner, Startbild), Deutsch, Freifunk-Sperre | offen |
| 13 | Menü Betriebsart und Einstellungsblock in der Firmware (docs/spec/betriebsart.md, einstellungsblock.md); CPS überträgt per USB | offen |

## Hinweis zu Schritt 10

Die Firmware selbst läuft auf dem C-SKY-Kern des HR_C7000 und wird in C gebaut (csky-elf-gcc) – Dart gibt es dort
nicht. Alles auf dem Rechner (Flasher, Analyse, CPS, Werkzeuge) ist Dart/Flutter.

Seit 08.12.2026 darf die Originalfirmware analysiert werden: nur nachsehen, alles neu bauen, nichts übernehmen,
Erkenntnisse in eigenen Worten ([originalfirmware-analyse.md](originalfirmware-analyse.md)).

RadioFoundry arbeitet nach strengen Clean-Room-Regeln: keine Disassembly und keine dekompilierten Herstellerprogramme
als Quelle. Die Erkenntnisse in diesem Repository (Funktionskarte gegen dm32uv-re, Update-Protokoll aus dem
dekompilierten `UsbUpgrade.exe`) sind so nicht entstanden. Vor einem Beitrag zu RadioFoundry müssen die nötigen
Fakten (Ladeadresse, Update-Weg) clean beschrieben oder unabhängig am Gerät gemessen werden (USB-Mitschnitt).

## DMR-Vokoder (Entscheidung Daniel, 08.12.2026)

Für DMR kommt der **Vokoder der N8schicht** in die Firmware, nicht der aus der Originalfirmware. Wo er liegt und unter
welcher Lizenz, klären wir, wenn DMR dran ist.
