<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Linux: Zugriff auf das GD-73 ohne root

Im Update-Modus meldet sich das GD-73 als USB-Gerät `1206:0227`, mit laufender [Sonde](sonde.md) als `1209:0001`. Damit der Flasher ohne `sudo` darauf zugreifen darf,
einmal die udev-Regel einrichten:

```sh
sudo packaging/linux/install-udev.sh
```

Das Skript kopiert `packaging/linux/60-n8-gd73.rules` nach `/etc/udev/rules.d/`, prüft und korrigiert Besitzer und
Rechte (root:root, 0644), legt bei Bedarf die Gruppe `plugdev` an, trägt dich dort ein und lädt die Regeln neu.
Danach das Funkgerät neu anstecken. Außerdem wird libusb gebraucht: `sudo apt install libusb-1.0-0`.
