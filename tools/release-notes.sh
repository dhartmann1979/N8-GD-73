#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
#
# Writes the release text for one version to stdout: download table with
# direct links, the CHANGELOG section of that version and screenshots.
# Usage: tools/release-notes.sh v0.5.6 [owner/repo]
set -euo pipefail
TAG="$1"
REPO="${2:-dhartmann1979/N8-GD-73}"
V="${TAG#v}"
DL="https://github.com/$REPO/releases/download/$TAG"
RAW="https://raw.githubusercontent.com/$REPO/$TAG/docs/screenshots"
cd "$(dirname "$0")/.."
# macOS nur, wenn der macOS-Bau dabei ist (der Runner startet nicht immer, das Release kommt dann ohne macOS)
MAC=""
if [ -z "${DIST:-}" ] || [ -f "$DIST/N8-GD-73-macos.zip" ]; then MAC="| macOS | [N8-GD-73-macos.zip]($DL/N8-GD-73-macos.zip) |
"; fi

cat <<TXT
<p align="center"><img src="https://raw.githubusercontent.com/$REPO/$TAG/docs/branding/banner-4x1.png" width="800" alt="N8-GD-73"></p>

## Download

| System | Datei |
|---|---|
| Windows (64 Bit) | [N8-GD-73-windows-x64.zip]($DL/N8-GD-73-windows-x64.zip) |
| Linux (x64) | [N8-GD-73-linux-x64.tar.gz]($DL/N8-GD-73-linux-x64.tar.gz) |
$MAC| N8-Firmware fürs GD-73 | [n8-gd73.bin]($DL/n8-gd73.bin) |
| N8-Optik-Patch für deine v1.06 (App wendet ihn beim Flashen an) | [n8-gd73-optik.n8p]($DL/n8-gd73-optik.n8p) |
| Sonde (Messwerkzeug fürs GD-73) | [n8-gd73-sonde.bin]($DL/n8-gd73-sonde.bin) |
| Prüfsummen | [SHA256SUMS]($DL/SHA256SUMS) |

Installation und Treiber: [README › Installieren](https://github.com/$REPO#installieren)

TXT

awk -v v="$V" '$0 ~ "^## "v"( |$)" {print "## Neu in " v; f=1; next} /^## / && f {exit} f' CHANGELOG.md > /tmp/notes-section.md
if [ -s /tmp/notes-section.md ]; then sed "s#](docs/#](https://github.com/$REPO/blob/$TAG/docs/#g" /tmp/notes-section.md; else echo "Siehe CHANGELOG.md"; fi

echo
echo "## Handbuch"
echo
echo "[Handbuch (Deutsch)](https://github.com/$REPO/blob/$TAG/docs/de/handbuch.md) – Bedienung, Display-Erklärung, Flashen und Rückweg zur Originalfirmware."
echo
echo "<img src=\"https://raw.githubusercontent.com/$REPO/$TAG/docs/screenshots/handbuch/display-fm.png\" width=\"560\" alt=\"Display-Erklärung\">"
echo
echo "## Screenshots"
echo
shot() { printf '<img src="%s/%s.png" width="420" alt="%s"> ' "$RAW" "$1" "$2"; }
echo '<p align="center">'
OP="https://raw.githubusercontent.com/$REPO/$TAG/docs/screenshots/optik"
for f in 01-startlogo 02-hauptanzeige 03-menue 04-untermenue 05-zonen vergleich-original-n8; do printf '<img src="%s/%s.png" width="276" alt="N8-Optik %s"> ' "$OP" "$f" "$f"; done; echo
FW="https://raw.githubusercontent.com/$REPO/$TAG/docs/screenshots/firmware"
for f in 02-afu 02b-empfang 28-akku-laedt 09b-display-licht 27-menue-mikrofon 27b-menue-leistung 10-info 15-dmr-ruf 26-dmr-direkt 07-senden 25-hinweis 24-led-test 21-frei-dmr-pmr1 22-frei-dmr-ruf 23-menue-betrieb 20-codec-test 19-dmr-test 16-dmr-alias 17-dmr-position 18-dmr-zuletzt 12-kontakte 13-sprechgruppen ; do printf '<img src="%s/%s.png" width="276" alt="%s"> ' "$FW" "$f" "$f"; done; echo
shot update "Aktualisierung"; shot tasten "Tasten-Assistent"; shot sonde "Sonde: am Gerät messen"; echo
shot flash "Firmware flashen"; shot analyse "Firmware-Analyse"; echo
shot betriebsart "Betriebsart AFU / Freifunk"; shot kanaele "Kanäle"; echo
shot grundeinstellungen "Grundeinstellungen"; shot relais "Relais und RepeaterMap"; echo
echo '</p>'
echo
cat <<'TXT'
---
**Hinweis.** Der Flasher ist am GD-73 getestet (Originalfirmware v1.05 und v1.06). Vor dem Schreiben den Codeplug
sichern. `n8-gd73.bin` ist die eigene Firmware im Test: FM-Empfang, Senden nur nach Einschalten im Menü (PMR446 bzw.
70-cm-Simplex, kleinste Leistung, höchstens 180 s). Erste Sendeversuche bitte nur in eine Dummy-Last.
`n8-gd73-sonde.bin` ist das Messwerkzeug und funkt nicht. Zurück geht es jederzeit über den Update-Modus (PTT halten
und einschalten, v1.06 schreiben).
TXT
