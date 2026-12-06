<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Fahrplan N8-GD-73

| Schritt | Inhalt | Stand |
|---|---|---|
| 1 | Herstellerpaket sichern, Abbild prüfen (Verschlüsselung, Ladeadresse) | ✅ unverschlüsselt, 0x0301A000 |
| 2 | Update-Protokoll aus `UsbUpgrade.exe` | ✅ dokumentiert, `gd73_flash.py` |
| 3 | Funktionskarte gegen DM-32UV | ✅ erste Fassung (168 Funktionen) |
| 4 | Flasher am Gerät: Chip-ID lesen, dann die Original-Firmware v1.05 neu schreiben | offen – braucht das Funkgerät |
| 5 | Hardware: Platinenfotos (RF-Chip, Display, SPI-Flash), Pinbelegung aus dem Abbild | offen |
| 6 | C-SKY-Disassembler einrichten, Treiber für Display/Tasten/RF im Abbild finden | offen |
| 7 | Vollständiges Flash-Abbild lesen (Bootloader + Kalibrierung) als Sicherung – Weg wie `C7000_read_progmem.py`, angepasst auf USB | offen |
| 8 | Board `gd73` in der N8-GD-88-Codebasis (`platform/hrc7000`), erst Startbild und Tasten | offen |
| 9 | FM, dann DMR (Vokoder aus dem Original übernehmen wie beim DM-32/GD-88) | offen |
| 10 | N8-Design (Kacheln, Iconset, Banner, Startbild), Deutsch, Freifunk-Sperre | offen |
| 11 | Flutter-CPS/Flasher (Windows, Linux, macOS) wie beim GD-88 | offen |
