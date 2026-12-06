<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Fahrplan N8-GD-73

| Schritt | Inhalt | Stand |
|---|---|---|
| 1 | Herstellerpaket sichern, Abbild prüfen (Verschlüsselung, Ladeadresse) | ✅ unverschlüsselt, 0x0301A000 |
| 2 | Update-Protokoll aus `UsbUpgrade.exe` | ✅ dokumentiert |
| 3 | Funktionskarte gegen DM-32UV | ✅ erste Fassung (168 Funktionen) |
| 4 | Projekt komplett in Dart: Kern, Kommandozeile, Flutter-App (Windows, Linux, macOS) | ✅ 0.2.0 |
| 5 | Flasher am Gerät: Chip-ID lesen, dann die Originalfirmware v1.05 neu schreiben | offen – braucht das Funkgerät |
| 6 | Hardware: Platinenfotos (RF-Chip, Display, SPI-Flash), Pinbelegung | offen |
| 7 | C-SKY-Disassembler einrichten, Treiber für Display/Tasten/RF im Abbild finden | offen |
| 8 | Vollständiges Flash-Abbild lesen (Bootloader + Kalibrierung) als Sicherung, über USB | offen |
| 9 | Firmware-Basis festlegen: Board `gd73` in der N8-GD-88-Codebasis (RadioFoundry `hrc7000`, C) – siehe Hinweis unten | offen |
| 10 | FM, dann DMR (Vokoder aus dem Original übernehmen wie beim DM-32/GD-88) | offen |
| 11 | N8-Design (Kacheln, Iconset, Banner, Startbild), Deutsch, Freifunk-Sperre | offen |
| 12 | Codeplug-Editor in der App (CPS-Protokoll über USB, `.rdt`-Aufbau) | offen |

## Hinweis zu Schritt 9

Die Firmware selbst läuft auf dem C-SKY-Kern des HR_C7000 und wird in C gebaut (csky-elf-gcc) – Dart gibt es dort
nicht. Alles auf dem Rechner (Flasher, Analyse, CPS, Werkzeuge) ist Dart/Flutter.

RadioFoundry arbeitet nach strengen Clean-Room-Regeln: keine Disassembly und keine dekompilierten Herstellerprogramme
als Quelle. Die Erkenntnisse in diesem Repository (Funktionskarte gegen dm32uv-re, Update-Protokoll aus dem
dekompilierten `UsbUpgrade.exe`) sind so nicht entstanden. Vor einem Beitrag zu RadioFoundry müssen die nötigen
Fakten (Ladeadresse, Update-Weg) clean beschrieben oder unabhängig am Gerät gemessen werden (USB-Mitschnitt).
