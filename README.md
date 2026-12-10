<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
<p align="center">
  <img src="docs/branding/banner-4x1.png" width="800" alt="N8-GD-73">
</p>

<h1 align="center">N8-GD-73</h1>

<p align="center">
  Eigene Firmware im N8-Design für das <b>Radioddity GD-73</b> – Flasher, CPS und Werkzeuge komplett in Dart/Flutter für Windows, Linux und macOS.<br>
  Ein Projekt von <b>Die N8schicht</b>.
</p>

> [!WARNING]
> **Neu in 2.1.0: [N8-Optik für die Originalfirmware](docs/optik.md) mit Menüs und Hauptanzeige im N8-Stil.** Die
> App baut beim Flashen einen kleinen Patch in deine eigene v1.06 ein (N8-Startlogo, N8-Schrift, flackerfreie
> Display-Schicht, N8-Menülisten, Zonenname und Frequenz groß). Das CPS liest und schreibt den
> [Codeplug der Originalfirmware](docs/spec/original-codeplug.md) und bearbeitet darin Zonen und Kanäle; ein
> [Simulator](tools/emu/gd73emu.py) zeigt die Firmware vorher auf dem PC.
>
> **Phase 2: eigene Firmware im Aufbau.** Der Flasher ist am GD-73 getestet: Die Originalfirmware v1.06 und v1.05
> lassen sich laden und schreiben, auch als Downgrade. Die erste eigene Firmware ist die [Sonde](docs/sonde.md), ein
> Messwerkzeug für die Pinbelegung. Die eigene [N8-Firmware](docs/firmware.md) (Stand 2.1.0, Hauptanzeige im Aufbau des N8-GD-88, DMR-Anzeige, DMR-Empfangstest, DMR-Codec beim Flashen aus der Spenderfirmware v1.06) startet am Gerät, zeigt
> Display und Menü und empfängt FM mit Live-S-Meter. Neu in 0.6 (am Gerät noch ungetestet): Squelch, Lautstärke,
> NF-Weg wie das Original und Senden zum Testen: nur wenn im Menü
> eingeschaltet, nur PMR446 bzw. 70-cm-Simplex, kleinste Leistung aus dem Geräteabgleich, höchstens 180 s. Das CPS
> bereitet Betriebsart, Grundeinstellungen und Kanäle dafür vor.

<p align="center">
  <img src="docs/screenshots/firmware/empfang.gif" width="276" alt="N8-Firmware: Empfang (Animation)">
  <img src="docs/screenshots/firmware/02b-empfang.png" width="276" alt="N8-Firmware: Hauptanzeige beim Empfang">
  <img src="docs/screenshots/firmware/07-senden.png" width="276" alt="N8-Firmware: Senden">
</p>
<p align="center">
  <img src="docs/screenshots/firmware/15-dmr-ruf.png" width="276" alt="N8-Firmware: DMR-Ruf eines Kontakts">
  <img src="docs/screenshots/firmware/16-dmr-alias.png" width="276" alt="N8-Firmware: DMR Talker Alias">
  <img src="docs/screenshots/firmware/17-dmr-position.png" width="276" alt="N8-Firmware: DMR-Position">
</p>
<p align="center">
  <img src="docs/screenshots/betriebsart.png" width="420" alt="Betriebsart AFU / Freifunk">
  <img src="docs/screenshots/kanaele.png" width="420" alt="Kanäle mit Sendeprüfung">
</p>
<p align="center">
  <img src="docs/screenshots/grundeinstellungen.png" width="420" alt="Grundeinstellungen">
  <img src="docs/screenshots/relais.png" width="420" alt="Relais und RepeaterMap">
</p>
<p align="center">
  <img src="docs/screenshots/plaene.png" width="420" alt="Band- und Frequenzpläne">
  <img src="docs/screenshots/flash.png" width="420" alt="Firmware flashen">
</p>
<p align="center">
  <img src="docs/screenshots/tasten.png" width="420" alt="Tasten-Assistent">
  <img src="docs/screenshots/sonde.png" width="420" alt="Sonde: am Gerät messen">
</p>

## Was die App kann

| Bereich | Was |
|---|---|
| **Betriebsart AFU / Freifunk** | Umschalten mit einem Klick, Anzeige `AFU`/`FREI` in der Kopfzeile. Freifunk: Senden nur auf den 16 PMR446-Kanälen (FM und DMR446, höchstens 500 mW). Jeder Kanal wird danach geprüft. Regeln: [docs/spec/betriebsart.md](docs/spec/betriebsart.md) |
| **Grundeinstellungen** | Rufzeichen, DMR-ID, Startzeilen, Leistung, Squelch, VOX, Sendezeit, Beleuchtung, DMR-Vorgaben. Als Datei sichern und laden, als Profil speichern, Voreinstellungen (N8-Standard, Amateurfunk DL, Freifunk PMR446, GD-73E), Export als 128-Byte-Block für die Firmware ([docs/spec/einstellungsblock.md](docs/spec/einstellungsblock.md)) |
| **Kanäle** | Liste mit Sendeprüfung je Kanal (frei, Leistung begrenzt, gesperrt, nur hören), Leistung je Kanal, Export als Frequenzplan |
| **Band- & Frequenzpläne** | IARU-Region-1-Bandplan mit PMR446, mitgelieferte Frequenzpläne (PMR446 FM, DMR446, 70-cm-Simplex, DMR-Simplex, Relais-Raster), Import eigener Pläne als JSON/CSV/CHIRP ([Beispiele](docs/import)) |
| **Relais & RepeaterMap** | FM- und DMR-Relais auf 70 cm im Umkreis deines Locators direkt aus der Umkreissuche von repeatermap.de (ohne Zugangsschlüssel), CTCSS und Farbcode aus den Bemerkungen; dazu RadioID.net und Dateien (CHIRP-CSV, gespeicherte Such- oder Umkreisseite); Filter nach Locator und Umkreis, Übernahme als Kanäle |
| **Datenbank** | alles in einer verschlüsselten SQLite-Datenbank (SQLite3MultipleCiphers, ChaCha20-Poly1305); Salz über einen Schritt-für-Schritt-Assistenten beim ersten Start, Passwort optional |
| **Aktualisierung** | wie der N8-Client: beim Start fragt die App GitHub nach der neuesten Version, lädt ein neues App-Paket, ersetzt sich selbst und startet neu (abschaltbar). Die neueste N8-Firmware holt sie automatisch, solange sie kein neueres CPS braucht (System › Aktualisierung) |
| **Firmware** | Flasher (USB, Isolate), Originalfirmware v1.06/v1.05 laden und prüfen, Analyse, **Sonde**: eigene Test-Firmware, die per USB Pins und Register des laufenden Funkgeräts zeigt ([docs/sonde.md](docs/sonde.md)) |

> [!NOTE]
> Das GD-73 ist ein reines UHF-Gerät (GD-73A 406,1–470 MHz, GD-73E nur PMR446). Anmeldefrei sendet es deshalb nur auf
> PMR446. Am Funkgerät selbst gibt es das Menü erst mit der N8-Firmware – bis dahin legt das CPS die Einstellungen fest.

## Alles in Dart

| Teil | Ort | Was |
|---|---|---|
| **Kern** | [`packages/n8_gd73`](packages/n8_gd73) | USB-Update-Protokoll, libusb über `dart:ffi`, Flasher-Ablauf, Analyse, Originalfirmware, Freifunk-Regeln, Grundeinstellungen, Band-/Frequenzpläne, Relais-Import |
| **Kommandozeile** | `packages/n8_gd73/bin/n8gd73.dart` | `id`, `write`, `packets`, `fetch`, `analyze` |
| **App** | [`app`](app) | N8-GD-73 Flasher und CPS mit Flutter für Windows, Linux und macOS im N8-Design |
| **Tests** | `packages/n8_gd73/test`, `app/test` | Prüfsumme, Paketaufbau, Ablauf gegen ein simuliertes Funkgerät, Oberfläche |

Die Firmware für das Funkgerät selbst ist C ([`firmware/`](firmware), GCC 14.2 für C-SKY), denn der Kern des HR_C7000
kennt kein Dart. Alles auf dem Rechner ist Dart.

## Warum das machbar ist

Das GD-73 steckt auf einem **HR_C7000** (C-SKY CK803S mit eingebautem DMR-Teil) – demselben Chip wie das Baofeng
DM-32UV und das Radioddity GD-88. Für diesen Chip gibt es mit [RadioFoundry](https://github.com/RadioFoundry/RadioFoundry)
eine offene Plattform (`platform/hrc7000`), auf der auch [N8-GD-88](https://github.com/dhartmann1979/N8-GD-88) aufbaut.

Bisher gesichert (Details: [docs/hardware-gd73.md](docs/hardware-gd73.md)):

- **Firmware unverschlüsselt.** `GD-73_v1.06.bin` und `GD_73_V1.05A.bin` sind reine Abbilder der Anwendung.
- **Ladeadresse 0x0301A000**, nachgewiesen über 2.114 von 2.148 absoluten Zeigern (98,4 %). Der Bootloader darunter
  (104 KB) wird beim Update nicht angefasst – nach einem Fehlversuch bleibt der Update-Modus erreichbar.
- **Update per USB** ohne Verschlüsselung und ohne Signatur, VID `0x1206` / PID `0x0227`, 64-Byte-Pakete mit
  16-Bit-Prüfsumme: [docs/update-protokoll.md](docs/update-protokoll.md).
- **Gemeinsamer Code mit dem DM-32UV:** 168 Funktionen wiedererkannt, 85 davon byte-gleich
  ([data/gd73_function_map.json](data/gd73_function_map.json)).

## Installieren

Fertige Pakete für Windows, Linux und macOS liegen unter [Releases](https://github.com/dhartmann1979/N8-GD-73/releases). Jede neue Version in `VERSION` erscheint dort automatisch als Release, mit Download-Tabelle, Änderungen und Screenshots.

**Handbuch:** [docs/de/handbuch.md](docs/de/handbuch.md) – Bedienung, Display-Erklärung, Flashen und Rückweg.

Direkt zur aktuellen Version **2.1.0**:

| System | Download |
|---|---|
| Windows (64 Bit) | [N8-GD-73-windows-x64.zip](https://github.com/dhartmann1979/N8-GD-73/releases/download/v2.1.0/N8-GD-73-windows-x64.zip) |
| Linux (x64) | [N8-GD-73-linux-x64.tar.gz](https://github.com/dhartmann1979/N8-GD-73/releases/download/v2.1.0/N8-GD-73-linux-x64.tar.gz) |
| macOS | [N8-GD-73-macos.zip](https://github.com/dhartmann1979/N8-GD-73/releases/download/v2.1.0/N8-GD-73-macos.zip) |
| N8-Firmware fürs GD-73 (FM, Senden im Menü, DMR auch auf PMR446, LED, Akku, Mikrofon, Leistung, DMR-Sprache mit dem Codec aus deiner v1.06, den die App beim Flashen mitschreibt) | [n8-gd73.bin](https://github.com/dhartmann1979/N8-GD-73/releases/download/v2.1.0/n8-gd73.bin) |
| N8-Optik-Patch für deine Originalfirmware v1.06 (die App wendet ihn beim Flashen an) | [n8-gd73-optik.n8p](https://github.com/dhartmann1979/N8-GD-73/releases/download/v2.1.0/n8-gd73-optik.n8p) |
| Sonde (Messwerkzeug) | [n8-gd73-sonde.bin](https://github.com/dhartmann1979/N8-GD-73/releases/download/v2.1.0/n8-gd73-sonde.bin) |

| System | Was zusätzlich nötig ist |
|---|---|
| Windows | einmal den WinUSB-Treiber für das Funkgerät im Update-Modus („USB-Gerät 1206:0227“) mit [Zadig](https://zadig.akeo.ie) installieren; `libusb-1.0.dll` liegt der App bei |
| Linux | `sudo apt install libusb-1.0-0`, dann `sudo udev/install-udev.sh` aus dem Paket ([docs/linux-udev.md](docs/linux-udev.md)) |
| macOS | nichts, libusb ist in der App enthalten |

**Aktualisieren:** Ab 1.1.0 aktualisiert sich die App beim Start selbst (System › Aktualisierung), sofern sie ihren Ordner beschreiben darf. Liegt sie z. B. unter `/opt` ohne Schreibrechte, zeigt sie die neue Version nur an.

Update-Modus am GD-73: Funkgerät aus, **PTT halten und einschalten** (rote LED), loslassen, dann USB anstecken.

## Selbst bauen

```sh
# Kern und Kommandozeile
cd packages/n8_gd73
dart pub get && dart test
dart run bin/n8gd73.dart fetch -o ../../stock          # Originalfirmware v1.06 laden und prüfen (--version 1.05 für v1.05)
dart run bin/n8gd73.dart analyze ../../stock/GD-73_v1.06.bin
dart run bin/n8gd73.dart id                            # Funkgerät im Update-Modus: Chip-ID lesen
dart run bin/n8gd73.dart write ../../stock/GD-73_v1.06.bin

# App
cd ../../app
flutter pub get && flutter test
flutter build linux          # windows / macos auf dem jeweiligen System
```

Die Herstellerdateien werden nicht eingecheckt (`stock/` steht in `.gitignore`).

## Fahrplan

Siehe [docs/roadmap.md](docs/roadmap.md). Der Flasher läuft am Gerät. Nächste Schritte: Platinenfotos und Pinbelegung,
dann eine vollständige Sicherung des Flash über USB.

## Dank

- [awkaplan/dm32uv-re](https://github.com/awkaplan/dm32uv-re) – Analyse der DM-32UV-Firmware, Grundlage der Funktionskarte
- [rogerclarkmelbourne/DM32](https://github.com/rogerclarkmelbourne/DM32) – HR_C7000-Werkzeuge (Roger Clark, VK3KYY)
- [RadioFoundry](https://github.com/RadioFoundry/RadioFoundry) – offene Firmware für HR_C7000-Funkgeräte

## Rechtliches

[MIT-Lizenz](LICENSE), die Firmware in `firmware/n8` unter [GPL-3.0-or-later](firmware/n8/LICENSE) · [Impressum](IMPRESSUM.md) · [Datenschutz](DATENSCHUTZ.md).
Kein Projekt von Radioddity. Nutzung auf eigenes Risiko; vorher die Original-Firmware und den Codeplug sichern.
