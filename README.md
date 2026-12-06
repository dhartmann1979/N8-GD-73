<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
<p align="center">
  <img src="docs/icons/n8-logo.png" height="72" alt="N8">
</p>

<h1 align="center">N8-GD-73</h1>

<p align="center">
  Eigene Firmware im N8-Design für das <b>Radioddity GD-73</b> – mit N8-Flasher für Windows, Linux und macOS.<br>
  Ein Projekt von <b>Die N8schicht</b>.
</p>

> [!WARNING]
> **Phase 1: Analyse.** Es gibt noch keine Firmware zum Flashen. Dieses Repository sammelt, was über die Hardware
> und die Herstellerfirmware gesichert ist, und die Werkzeuge dafür. Der Flasher ist aus dem Herstellerprogramm
> nachgebaut, aber am Gerät noch nicht getestet.

## Warum das machbar ist

Das GD-73 steckt auf einem **HR_C7000** (C-SKY CK803S mit eingebautem DMR-Teil) – demselben Chip wie das Baofeng
DM-32UV und das Radioddity GD-88. Für diesen Chip gibt es mit [RadioFoundry](https://github.com/RadioFoundry/RadioFoundry)
schon eine offene Plattform (`platform/hrc7000`), auf der auch [N8-GD-88](https://github.com/dhartmann1979/N8-GD-88)
aufbaut. Das GD-73 wird dort als neues Board ergänzt.

Bisher gesichert (Details: [docs/hardware-gd73.md](docs/hardware-gd73.md)):

- **Firmware unverschlüsselt.** `GD_73_V1.05A.bin` ist ein reines Abbild der Anwendung.
- **Ladeadresse 0x0301A000**, nachgewiesen über 2.114 von 2.148 absoluten Zeigern (98,4 %). Der Bootloader darunter
  (104 KB) wird beim Update nicht angefasst – nach einem Fehlversuch bleibt der Update-Modus erreichbar.
- **Update per USB** ohne Verschlüsselung und ohne Signatur, VID `0x1206` / PID `0x0227`, 64-Byte-Pakete mit
  16-Bit-Prüfsumme. Vollständig beschrieben in [docs/update-protokoll.md](docs/update-protokoll.md).
- **Gemeinsamer Code mit dem DM-32UV:** 168 Funktionen wiedererkannt, 85 davon byte-gleich, darunter ein ganzer Block
  der Modem-/Vokoder-Bibliothek ([data/gd73_function_map.json](data/gd73_function_map.json)).

## Werkzeuge

| Datei | Zweck |
|---|---|
| `tools/fetch_stock.sh` | lädt das offizielle Radioddity-Paket v1.05 nach `stock/` und prüft die SHA-256 |
| `tools/gd73_analyze.py` | bestimmt die Ladeadresse und baut die Funktionskarte gegen die DM-32UV-Analyse |
| `tools/gd73_flash.py` | **N8-Flasher (Kommandozeile):** Chip-ID lesen, Firmware schreiben, Pakete trocken bauen |
| `tests/` | Prüfsumme, Paketaufbau und Aufteilung des Abbilds (`python3 -m pytest tests`) |

```sh
tools/fetch_stock.sh
python3 tools/gd73_analyze.py stock/GD_73_V1.05A.bin
pip install pyusb
python3 tools/gd73_flash.py id                          # Funkgerät im Update-Modus: PTT halten + einschalten
python3 tools/gd73_flash.py write stock/GD_73_V1.05A.bin --dry-run
```

Die Herstellerdateien werden nicht eingecheckt (`stock/` steht in `.gitignore`).

## Fahrplan

Siehe [docs/roadmap.md](docs/roadmap.md). Kurz: Hardware klären → Flasher am Gerät mit der Original-Firmware
prüfen → Board `gd73` in der N8-GD-88-Codebasis (RadioFoundry `hrc7000`) → N8-Design → Flutter-CPS/Flasher wie beim GD-88.

## Dank

- [awkaplan/dm32uv-re](https://github.com/awkaplan/dm32uv-re) – Analyse der DM-32UV-Firmware, Grundlage der Funktionskarte
- [rogerclarkmelbourne/DM32](https://github.com/rogerclarkmelbourne/DM32) – HR_C7000-Werkzeuge (Roger Clark, VK3KYY)
- [RadioFoundry](https://github.com/RadioFoundry/RadioFoundry) – offene Firmware für HR_C7000-Funkgeräte

## Rechtliches

[MIT-Lizenz](LICENSE) · [Impressum](IMPRESSUM.md) · [Datenschutz](DATENSCHUTZ.md).
Kein Projekt von Radioddity. Nutzung auf eigenes Risiko; vorher die Original-Firmware und den Codeplug sichern.
