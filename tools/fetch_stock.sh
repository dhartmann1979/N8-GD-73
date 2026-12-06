#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
# Lädt das offizielle GD-73-Paket v1.05 von Radioddity nach stock/ (wird nicht ins Repository eingecheckt).
set -eu
cd "$(dirname "$0")/.."
mkdir -p stock
URL="https://radioddity.s3.amazonaws.com/2020-05-15%20GD-73%20v1.05%20update%20package.zip"
[ -f stock/gd73_v1.05.zip ] || curl -fL -o stock/gd73_v1.05.zip "$URL"
python3 - <<'P'
import zipfile, hashlib
z = zipfile.ZipFile('stock/gd73_v1.05.zip')
n = [i for i in z.namelist() if i.endswith('GD_73_V1.05A.bin')][0]
d = z.read(n); open('stock/GD_73_V1.05A.bin', 'wb').write(d)
h = hashlib.sha256(d).hexdigest()
ok = h == '3d919ad56212a12935a7b1ed86950affd45d86e3e2da2c5f1cf413b04d591edc'
print('stock/GD_73_V1.05A.bin', len(d), h, 'OK' if ok else 'ABWEICHEND!')
P
