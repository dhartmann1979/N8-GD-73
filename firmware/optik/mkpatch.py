#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Die N8schicht
#
# Baut den N8-Optik-Patch (Format in docs/optik.md, „Patch-Datei“):
#   mkpatch.py hooks.txt symbole.txt code.bin VERSION ausgabe.n8p
# symbole.txt = Ausgabe von nm (Adresse Typ Name). Der Patch enthält nur eigenen Code, eigene Daten und die
# Sprungbefehle an den Einsprungstellen; nichts aus der Originalfirmware. Die App wendet ihn beim Flashen auf die
# Originalfirmware v1.06 an (geprüft per SHA-256).
import struct, sys, zlib

BASE_SHA = bytes.fromhex('382ffc7484b427d5a63bb899ef9a773208522fd13593b8439d440fc576031894')
APP_BASE, BASE_END = 0x0301A000, 0x0301A000 + 0x6AA0C  # v1.06: Ladeadresse und Dateiende
BLOB_ADDR = 0x03085000


def ins32(v):  # 32-Bit-Befehl: obere Hälfte zuerst, je 16 Bit Little Endian
    return struct.pack('<HH', v >> 16, v & 0xFFFF)


def bsr(at, target):
    off = target - at
    assert off % 2 == 0 and -(1 << 26) <= off < (1 << 26), 'bsr außer Reichweite'
    return ins32(0xE0000000 | ((off >> 1) & 0x3FFFFFF))


def jump_stub(at, target):
    # lrw r12, [Literal]; jmp r12; (nop); Literal  -- das Literal liegt auf der nächsten 4-Byte-Grenze nach at+6
    lit = (at + 6 + 3) & ~3
    off = (lit - (at & ~3)) >> 2
    out = ins32(0xEA8C0000 | off) + struct.pack('<H', 0x7830)
    if (at + 6) % 4:
        out += struct.pack('<H', 0x6C03)  # mov r0, r0
    return out + struct.pack('<I', target)


def main():
    hooks, symfile, binfile, version, outfile = sys.argv[1:6]
    syms = {}
    for line in open(symfile):
        p = line.split()
        if len(p) == 3:
            syms[p[2]] = int(p[0], 16)
    blob = open(binfile, 'rb').read()
    recs = []
    for line in open(hooks, encoding='utf-8'):
        line = line.split('#')[0].split()
        if not line:
            continue
        kind, addr = line[0], int(line[1], 16)
        if kind == 'func':
            room, sym = int(line[2], 16), line[3]
            data = jump_stub(addr, syms[sym])
            assert len(data) <= room, f'{sym}: Sprung passt nicht in {room} Byte'
        elif kind == 'call':
            data = bsr(addr, syms[line[2]])
        elif kind == 'data':
            data = open(line[2], 'rb').read()
        else:
            raise SystemExit(f'unbekannte Art {kind}')
        assert APP_BASE <= addr and addr + len(data) <= BASE_END, f'{line}: außerhalb von v1.06'
        recs.append((addr, data))
    recs.sort()
    for (a, d), (b, _) in zip(recs, recs[1:]):
        assert a + len(d) <= b, f'Einträge bei {a:#x} und {b:#x} überlappen'
    maj, mi, pa = (int(x) for x in version.strip().split('.'))
    out = bytearray(b'N8OPTIK1')
    out += struct.pack('<7I', 1, (maj << 16) | (mi << 8) | pa, BLOB_ADDR, len(blob), len(recs), 0, 0)
    out += BASE_SHA
    assert len(out) == 68
    for a, d in recs:
        out += struct.pack('<II', a, len(d)) + d + bytes(-len(d) % 4)
    out += blob + bytes(-len(blob) % 4)
    out += struct.pack('<I', zlib.crc32(out))
    open(outfile, 'wb').write(out)
    print(f'{outfile}: {len(recs)} Einsprungstellen, Code {len(blob)} Byte ab {BLOB_ADDR:#x}, Patch {len(out)} Byte')


main()
