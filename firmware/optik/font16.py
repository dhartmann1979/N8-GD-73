#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Die N8schicht
# Erzeugt font16.bin (python3 font16.py font16.bin [vorschau.png]): die N8-Schrift für die 8×16-Zeichentabelle der
# Originalfirmware (ASCII 32-126, je 16 Byte: 8 Spalten obere Seite, 8 Spalten untere Seite, Bit 0 oben).
# Grundlage sind unsere eigenen 5×7-Zeichen aus firmware/n8/font.py, hier um die fehlenden ASCII-Zeichen ergänzt
# und auf 5×14 gestreckt. An Treppenstufen werden halbe Punkte ergänzt (wie EPX, nur senkrecht), so werden
# Schrägen und Rundungen weicher. Schlank, mittig in der Zelle, eine Spalte Luft links.
import os, sys
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'n8', 'font.py'), encoding='utf-8').read()
ns = {}
exec(src.split('def cols')[0], ns)
G = dict(ns['G'])
G.update({
'"': ["01010", "01010", "01010", "00000", "00000", "00000", "00000"],
'$': ["00100", "01111", "10100", "01110", "00101", "11110", "00100"],
'&': ["01100", "10010", "10100", "01000", "10101", "10010", "01101"],
';': ["00000", "01100", "01100", "00000", "01100", "00100", "01000"],
'@': ["01110", "10001", "10111", "10101", "10111", "10000", "01110"],
'[': ["01110", "01000", "01000", "01000", "01000", "01000", "01110"],
'\\': ["00000", "10000", "01000", "00100", "00010", "00001", "00000"],
']': ["01110", "00010", "00010", "00010", "00010", "00010", "01110"],
'^': ["00100", "01010", "10001", "00000", "00000", "00000", "00000"],
'`': ["01000", "00100", "00010", "00000", "00000", "00000", "00000"],
'{': ["00010", "00100", "00100", "01000", "00100", "00100", "00010"],
'|': ["00100", "00100", "00100", "00100", "00100", "00100", "00100"],
'}': ["01000", "00100", "00100", "00010", "00100", "00100", "01000"],
'~': ["00000", "00000", "01000", "10101", "00010", "00000", "00000"],
})
# Kleinbuchstaben mit Unterlänge: in 5×7 hochgesetzt, hier eine Zeile tiefer (Unterlänge in Zeile 15)
DESC = set('gjpqy')

def px(g, x, y):
    return 0 <= x < 5 and 0 <= y < 7 and g[y][x] == '1'

def glyph16(c):
    g = G.get(c, G['?'])
    cols = [0] * 8
    dy = 2 if c in DESC else 1
    for x in range(5):
        for y in range(7):
            p = px(g, x, y)
            top = bot = p
            for yy, on in ((2 * y + dy, top), (2 * y + 1 + dy, bot)):
                if on and yy < 16:
                    cols[x + 1] |= 1 << yy
    # Treppen glätten: zwei diagonal benachbarte Punkte (x,y) und (x±1,y+1) bekommen einen halben Zwischenpunkt
    for x in range(5):
        for y in range(6):
            for s in (-1, 1):
                if px(g, x, y) and px(g, x + s, y + 1) and not px(g, x, y + 1) and not px(g, x + s, y):
                    yy = 2 * y + 2 + dy  # obere Hälfte der Zelle darunter
                    if yy < 16:
                        cols[x + 1] |= 1 << yy
    out = bytearray(16)
    for x in range(8):
        out[x] = cols[x] & 0xFF
        out[8 + x] = cols[x] >> 8
    return bytes(out)

data = b''.join(glyph16(chr(c)) for c in range(32, 127))
assert len(data) == 95 * 16
open(sys.argv[1], 'wb').write(data)
if len(sys.argv) > 2:
    from PIL import Image
    img = Image.new('1', (16 * 9, 6 * 17))
    for i in range(95):
        for x in range(8):
            for y in range(16):
                b = data[16 * i + (y // 8) * 8 + x]
                if b >> (y % 8) & 1:
                    img.putpixel(((i % 16) * 9 + x, (i // 16) * 17 + y), 1)
    img.resize((img.width * 4, img.height * 4)).save(sys.argv[2])
