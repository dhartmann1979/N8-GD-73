#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
# Richtet die udev-Regel für das GD-73 ein und prüft/korrigiert dabei Besitzer und Rechte.
set -eu
SRC="$(cd "$(dirname "$0")" && pwd)/60-n8-gd73.rules"
DST=/etc/udev/rules.d/60-n8-gd73.rules
if [ "$(id -u)" -ne 0 ]; then
  echo "Bitte mit sudo starten: sudo $0"; exit 1
fi
[ -r "$SRC" ] || { echo "Regeldatei fehlt: $SRC"; exit 1; }
getent group plugdev >/dev/null 2>&1 || groupadd --system plugdev
install -o root -g root -m 0644 "$SRC" "$DST"
# Rechte prüfen und korrigieren (falls die Datei schon da war oder umask/Besitz abweichen)
[ "$(stat -c '%U:%G %a' "$DST")" = "root:root 644" ] || { chown root:root "$DST"; chmod 0644 "$DST"; echo "Rechte von $DST korrigiert."; }
U="${SUDO_USER:-}"
if [ -n "$U" ] && ! id -nG "$U" | tr ' ' '\n' | grep -qx plugdev; then
  usermod -aG plugdev "$U" && echo "$U zur Gruppe plugdev hinzugefügt (wirkt nach neuer Anmeldung)."
fi
udevadm control --reload-rules
udevadm trigger --subsystem-match=usb --attr-match=idVendor=1206 || true
echo "Fertig: $DST ($(stat -c '%U:%G %a' "$DST")). Funkgerät neu anstecken."
