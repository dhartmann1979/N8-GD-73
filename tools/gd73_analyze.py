#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
"""Analyse der GD-73-Herstellerfirmware (GD_73_V1.05A.bin).

1. Ladeadresse: zählt absolute Zeiger (0x030xxxxx) und findet die Basis, unter der die Zeiger auf
   bekannte Texte („Zone“, „Channel“, …) im Abbild zeigen.
2. Funktionskarte: sucht die Funktionen der analysierten DM-32UV-Firmware (awkaplan/dm32uv-re,
   meta/functions.json) byteweise im GD-73-Abbild (gleiches HR_C7000-SDK).

  gd73_analyze.py stock/GD_73_V1.05A.bin --dm32re ../dm32uv-re --out data/gd73_function_map.json
"""
import argparse, collections, json, struct, sys

def find_base(g):
    words = collections.Counter(struct.unpack_from('<I', g, i)[0] for i in range(0, len(g) - 3, 4))
    marks = [m for m in (b'Zone', b'Channel', b'Contact', b'Scan', b'Talk', b'Power') if g.find(m) >= 0]
    offs = [g.find(m) for m in marks]
    best = max(range(0x03000000, 0x03100000, 0x1000), key=lambda b: sum(1 for o in offs if words.get(b + o)))
    ptr = [w for w, n in words.items() for _ in range(n) if 0x03000000 <= w < 0x03200000]
    inside = sum(1 for w in ptr if best <= w < best + len(g))
    return best, inside, len(ptr)

def function_map(g, base, re_dir, max_diff=0.25):
    fn = json.load(open(re_dir + '/meta/functions.json'))['functions']
    d = open(re_dir + '/data/firmware/DM32.00.01.048.bin', 'rb').read()
    idx = collections.defaultdict(list)
    for i in range(0, len(g) - 8, 2):
        idx[g[i:i + 8]].append(i)
    out = []
    for f in fn:
        a, s = int(f['addr'], 16), f.get('size') or 0
        if s < 20 or not (0x03000000 <= a < 0x03000000 + len(d)):
            continue
        b = d[a - 0x03000000:a - 0x03000000 + s]
        cands = {p - k for k in range(0, min(len(b) - 8, 64), 2) for p in idx.get(b[k:k + 8], [])[:20]}
        best = None
        for p in cands:
            if 0 <= p and p + s <= len(g):
                h = g[p:p + s]
                r = sum(1 for j in range(0, s - 1, 2) if h[j:j + 2] != b[j:j + 2]) / (s / 2)
                if best is None or r < best[1]:
                    best = (p, r)
        if best and best[1] <= max_diff:
            out.append(dict(name=f['name'], dm32=f['addr_hex'], gd73=hex(base + best[0]), size=s,
                            diff=round(best[1], 3), subsystem=f['subsystem'], confidence_dm32=f['confidence']))
    return out

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('image'); ap.add_argument('--dm32re'); ap.add_argument('--out')
    a = ap.parse_args()
    g = open(a.image, 'rb').read()
    base, inside, total = find_base(g)
    print('Größe %d Byte, Ladeadresse 0x%08X, %d von %d Flash-Zeigern im Abbild (%.1f %%)'
          % (len(g), base, inside, total, 100 * inside / max(total, 1)))
    if a.dm32re:
        m = function_map(g, base, a.dm32re)
        print('%d DM-32-Funktionen gefunden (%d exakt)' % (len(m), sum(1 for x in m if x['diff'] == 0)))
        if a.out:
            json.dump(m, open(a.out, 'w'), indent=1, ensure_ascii=False)

if __name__ == '__main__':
    main()
