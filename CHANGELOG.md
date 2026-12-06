<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Änderungen

## 0.2.0 – 06.12.2026 – Alles in Dart

Das ganze Projekt läuft jetzt auf Dart. Die Python-Werkzeuge aus 0.1.0 sind entfernt; ihre Aufgaben übernehmen der
Dart-Kern, die Kommandozeile und die neue Flutter-App.

**Kern `packages/n8_gd73`**
- `protocol.dart`: Pakete, RFC-1071-Prüfsumme und Aufteilung des Abbilds. Die gebauten Pakete sind byte-gleich mit
  der Python-Fassung aus 0.1.0 (nachgeprüft an der Originalfirmware: 8.241 Pakete).
- `libusb.dart`: USB über `dart:ffi` direkt an libusb-1.0 – keine weiteren Pakete nötig. Sucht die Bibliothek neben
  der App (Windows, macOS-Bundle) und im System (Linux, Homebrew).
- `flasher.dart`: Ablauf Chip-ID → Update-Modus → Dateikopf → Datenpakete, bricht bei falschem Paketzähler ab;
  austauschbarer Übertragungsweg für Tests.
- `analyze.dart`: Ladeadresse und Funktionskarte gegen die DM-32UV-Analyse (gleiches Ergebnis wie 0.1.0: 168
  Funktionen, 85 exakt).
- `stock.dart`: lädt die Originalfirmware v1.05 von Radioddity, entpackt sie und prüft die SHA-256.
- Kommandozeile `n8gd73` mit `id`, `write`, `packets`, `fetch`, `analyze`. `write` verweigert Dateien, die nicht wie
  die Originalfirmware beginnen, außer mit `--force`.
- Tests: Prüfsumme, Paketaufbau, Reste im Puffer wie beim Original, Abbild in Originalgröße, kompletter Schreibvorgang
  gegen ein simuliertes Funkgerät (prüft jedes Paket), Abbruch bei falschem Zähler, Größengrenze, Originalfirmware.

**App `app` – N8-GD-73 Flasher (Flutter, Windows/Linux/macOS)**
- N8-Design wie beim N8-GD-88: Kopfzeile nach Vorbild des ADN-FRN-Servers, Menübaum links mit standardmäßig
  zugeklappten Gruppen, gleich hohe Blöcke über die ganze Breite.
- Seiten: Übersicht, Verbindung (Chip-ID lesen), Firmware flashen (Originalfirmware laden oder Datei wählen,
  Prüfsumme, Fortschritt), Firmware-Analyse, Protokoll, Über & Impressum mit Datenschutz.
- USB läuft in einem eigenen Isolate, die Oberfläche bleibt während des Schreibens flüssig.
- Sicherheitsabfrage vor dem Schreiben; Hinweis, wenn eine Datei nicht wie die Originalfirmware beginnt.
- Vollständiges N8-Icon-Set für Windows (`app_icon.ico`), macOS (16–1024 px) und das Linux-Fenster; Programmname
  `n8-gd73`, Fenstertitel „N8-GD-73“.
- macOS: Berechtigungen für USB, Netzwerk (Download) und gewählte Dateien.

**Linux**
- udev-Regel `packaging/linux/60-n8-gd73.rules` und `install-udev.sh`, das Besitzer und Rechte der Regel prüft und
  korrigiert, die Gruppe `plugdev` anlegt und den Nutzer einträgt ([docs/linux-udev.md](docs/linux-udev.md)).

**Builds**
- GitHub Actions: Tests für Kern und App, Pakete für Linux (tar.gz), Windows (zip mit `libusb-1.0.dll`) und macOS
  (App mit gebündelter libusb). Ein Tag `v*` erzeugt ein Release mit dem passenden Abschnitt aus diesem Changelog.

**Doku**
- README mit Screenshots der App, Bauanleitung und Installation je System; Protokoll- und Hardware-Doku auf die
  Dart-Dateien umgestellt; Fahrplan um einen Hinweis zur Firmware-Basis (C auf dem Funkgerät, Clean-Room-Regeln von
  RadioFoundry) ergänzt.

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
