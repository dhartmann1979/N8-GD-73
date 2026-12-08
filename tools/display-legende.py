#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
# Erzeugt die nummerierten Display-Erklärungen fürs Handbuch aus den Simulator-Bildern
# (docs/screenshots/firmware/*.png, Maßstab 4, Rand 8). Aufruf: python3 tools/display-legende.py
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "docs/screenshots/firmware")
DST = os.path.join(ROOT, "docs/screenshots/handbuch")
FONT = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 15)
ACC = (208, 74, 2)  # N8-Orange
M = 64  # Rand um das Display

def legend(src, dst, marks):
    im = Image.open(os.path.join(SRC, src)).convert("RGB")
    W, H = im.size
    out = Image.new("RGB", (W + 2 * M, H + 2 * M), "white")
    out.paste(im, (M, M))
    d = ImageDraw.Draw(out)
    for n, (px, py, side, pos) in enumerate(marks, 1):
        x, y = M + 8 + px * 4 + 2, M + 8 + py * 4 + 2  # Punkt im Display
        if side == "top": cx, cy = M + 8 + pos * 4, M // 2
        elif side == "bottom": cx, cy = M + 8 + pos * 4, H + M + M // 2
        elif side == "left": cx, cy = M // 2, M + 8 + pos * 4
        else: cx, cy = W + M + M // 2, M + 8 + pos * 4
        d.line([(cx, cy), (x, y)], fill=ACC, width=2)
        d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=ACC)
        r = 13
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=ACC, outline="white", width=2)
        t = str(n)
        tw = d.textlength(t, font=FONT)
        d.text((cx - tw / 2, cy - 9), t, fill="white", font=FONT)
    out.save(os.path.join(DST, dst), optimize=True)

# (x, y im Display 128x64, Seite der Nummer, Lage der Nummer entlang der Seite in Displaypunkten)
legend("02-afu.png", "display-fm.png", [
    (12, 4, "top", 8),     # 1 Zustand
    (35, 4, "top", 34),    # 2 FM/DMR
    (52, 4, "top", 54),    # 3 AFU/FREI
    (97, 4, "top", 92),    # 4 Lautstärke
    (110, 4, "top", 112),  # 5 Akku (Prozent und Symbol)
    (12, 13, "left", 13),  # 6 Zone
    (122, 13, "right", 13),# 7 Zähler
    (1, 27, "left", 27),   # 8 Kanalnummer
    (60, 22, "right", 22), # 9 Kanalname
    (20, 35, "left", 36),  # 10 Frequenz
    (100, 35, "right", 35),# 11 Badges
    (3, 47, "left", 47),   # 12 S / T
    (40, 50, "bottom", 30),# 13 S-Meter
    (120, 47, "right", 47),# 14 Wert
    (60, 55, "bottom", 62),# 15 Rauschabstand
    (110, 60, "bottom", 110), # 16 Belegungsleiste
])
legend("15-dmr-ruf.png", "display-dmr.png", [
    (12, 4, "top", 10),    # 1 Zustand EMPFANG
    (40, 13, "left", 13),  # 2 Ziel des Rufs
    (30, 24, "left", 26),  # 3 Rufzeichen
    (30, 35, "left", 37),  # 4 Name / Alias
    (118, 35, "right", 35),# 5 Zeitschlitz
    (20, 60, "bottom", 20),# 6 ID
    (124, 60, "bottom", 120), # 7 Dauer
])
