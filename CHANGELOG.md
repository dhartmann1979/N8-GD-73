<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Änderungen

## 0.1.0 – 06.12.2026 – Analyse-Grundlage

Erster Stand des Projekts. Noch keine Firmware zum Flashen.

**Herstellerfirmware untersucht** (`GD_73_V1.05A.bin` aus dem Radioddity-Paket v1.05)
- Das Abbild ist **nicht verschlüsselt**; uC/OS und die Kennung `walkie-talkie-C7000` sind direkt lesbar.
- **Ladeadresse 0x0301A000** bestimmt: 98,4 % der absoluten Flash-Zeiger fallen ins Abbild, und nur mit dieser Basis
  zeigen Zeiger auf alle Menütexte. Darunter liegt ein 104 KB großer Bootloader, den das Update nicht anfasst.
- Interner Gerätename **SD530K** (aus den Codeplug-Vorlagen der CPS).

**Update-Protokoll dokumentiert** (`docs/update-protokoll.md`)
- Aus dem .NET-Herstellerprogramm `UsbUpgrade.exe` übernommen: USB-Bulk mit VID 0x1206 / PID 0x0227, Ein-Byte-Befehle
  (Update-Modus, Chip-ID, Start), 64-Byte-Pakete mit RFC-1071-Prüfsumme, 53 Byte Nutzdaten je Paket.
- Keine Verschlüsselung, keine Signatur.

**Werkzeuge**
- `tools/gd73_flash.py` – N8-Flasher für die Kommandozeile (pyusb, Windows/Linux/macOS): Chip-ID lesen, Firmware
  schreiben, Pakete ohne Gerät bauen (`--dry-run`, `--dump`). Bricht bei falschem Paketzähler ab, statt wie das
  Original weiterzuschreiben. **Am Gerät noch ungetestet.**
- `tools/gd73_analyze.py` – Ladeadresse und Funktionskarte gegen die DM-32UV-Analyse (awkaplan/dm32uv-re).
- `tools/fetch_stock.sh` – lädt das Herstellerpaket und prüft die SHA-256; Herstellerdateien bleiben außerhalb des Repos.
- `data/gd73_function_map.json` – 168 wiedererkannte Funktionen (85 byte-gleich), darunter der Modem-/Vokoder-Block
  bei 0x03069000–0x03073000.
- `tests/test_flash_protocol.py` – Prüfsumme, Paketaufbau, Aufteilung eines Abbilds in Originalgröße.

**Projekt**
- README, Hardware-Notizen, Fahrplan, Impressum, Datenschutzerklärung, vollständiges N8-Icon-Set (`docs/icons/`).
