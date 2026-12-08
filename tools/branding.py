#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
# Erzeugt Iconset und Bannerlogos für N8-GD-73 (docs/branding/) im N8-Stil: Nachtblau, hellblauer Mond mit
# Sternen, weiße Schrift. Eigene Zeichnung. Aufruf: python3 tools/branding.py
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs/branding")
NAVY, MOON, EDGE, WHITE, DIM = (12, 18, 28), (90, 200, 250), (191, 232, 251), (255, 255, 255), (140, 160, 180)
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
REG = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
SS = 4  # Überabtastung für weiche Kanten


def star(d, cx, cy, r, col):
    k = r * 0.28
    d.polygon([(cx, cy - r), (cx + k, cy - k), (cx + r, cy), (cx + k, cy + k), (cx, cy + r), (cx - k, cy + k),
               (cx - r, cy), (cx - k, cy - k)], fill=col)


def moon(d, cx, cy, r, bg):
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=MOON)
    ox, oy, r2 = cx + r * 0.42, cy - r * 0.30, r * 0.86
    d.ellipse([ox - r2, oy - r2, ox + r2, oy + r2], fill=bg)


def radio(d, x, y, w, h):
    """Handfunkgerät: Antenne, Körper, Display mit Text, Tastenreihen."""
    aw = w * 0.16
    d.rounded_rectangle([x + w * 0.62, y - h * 0.32, x + w * 0.62 + aw, y + h * 0.05], radius=aw / 2, fill=WHITE)
    d.rounded_rectangle([x, y, x + w, y + h], radius=w * 0.16, fill=WHITE)
    sx, sy, sw, sh = x + w * 0.14, y + h * 0.10, w * 0.72, h * 0.30
    d.rounded_rectangle([sx, sy, sx + sw, sy + sh], radius=w * 0.05, fill=NAVY)
    d.rounded_rectangle([sx + sw * 0.08, sy + sh * 0.14, sx + sw * 0.92, sy + sh * 0.86], radius=w * 0.03, fill=MOON)
    for i in range(3):
        ry = y + h * (0.52 + 0.13 * i)
        d.rounded_rectangle([x + w * 0.16, ry, x + w * 0.84, ry + h * 0.06], radius=h * 0.03, fill=NAVY)


def icon(size):
    S = size * SS
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    rad = S * 0.2
    d.rounded_rectangle([0, 0, S - 1, S - 1], radius=rad, fill=NAVY)
    if size >= 32:
        bw = max(SS, S * 0.018)
        d.rounded_rectangle([S * 0.04, S * 0.04, S * 0.96, S * 0.96], radius=rad * 0.85, outline=EDGE, width=int(bw))
    moon(d, S * 0.33, S * 0.36, S * 0.19, NAVY)
    if size >= 48:
        star(d, S * 0.52, S * 0.17, S * 0.05, MOON)
        star(d, S * 0.15, S * 0.70, S * 0.03, MOON)
        star(d, S * 0.44, S * 0.60, S * 0.025, MOON)
    radio(d, S * 0.55, S * 0.40, S * 0.30, S * 0.46)
    return im.resize((size, size), Image.LANCZOS)


def banner(w, h, name, sub=True, shot=None, stack=False):
    S = SS
    im = Image.new("RGB", (w * S, h * S), NAVY)
    d = ImageDraw.Draw(im)
    H = h * S
    r = H * (0.24 if stack else 0.30)
    cx, cy = H * (0.45 if stack else 0.55), H * 0.50
    moon(d, cx, cy, r, NAVY)
    star(d, cx + r * 1.05, cy - r * 0.95, r * 0.20, MOON)
    star(d, cx + r * 0.55, cy - r * 0.15, r * 0.12, MOON)
    star(d, cx + r * 1.25, cy - r * 0.10, r * 0.09, MOON)
    tx = cx + r * 1.7
    right = w * S - H * 0.2
    if shot:
        sc = Image.open(shot).convert("RGB")
        sh = int(H * (0.34 if stack else 0.62))
        sw = int(sc.width * sh / sc.height)
        sc = sc.resize((sw, sh), Image.NEAREST)
        if stack:  # Bild unter den Text, Text bekommt die volle Breite
            x0, y0 = int(tx), int(H * 0.58)
            cy = H * 0.31
        else:
            x0, y0 = w * S - sw - int(H * 0.16), (H - sh) // 2
            right = x0 - H * 0.15
    avail = right - tx
    # Schriftgröße so wählen, dass Titel und Unterzeilen in den freien Platz passen
    k = 1.0
    while True:
        f1 = ImageFont.truetype(BOLD, int(H * 0.30 * k))
        f2 = ImageFont.truetype(REG, int(H * 0.085 * k))
        wid = max(d.textlength("N8-GD-73", font=f1),
                  d.textlength("Eigene Firmware für das Radioddity GD-73", font=f2) if sub else 0)
        if wid <= avail or k < 0.3: break
        k *= 0.95
    d.text((tx, cy - H * (0.27 if sub else 0.18) * k), "N8-GD-73", font=f1, fill=WHITE)
    if sub:
        d.text((tx + H * 0.01, cy + H * 0.12 * k), "Eigene Firmware für das Radioddity GD-73", font=f2, fill=EDGE)
        d.text((tx + H * 0.01, cy + H * 0.24 * k), "FM · DMR · Freifunk PMR446 · N8schicht", font=f2, fill=DIM)
    if shot:
        d.rounded_rectangle([x0 - S * 6, y0 - S * 6, x0 + sw + S * 6, y0 + sh + S * 6], radius=S * 14, fill=EDGE)
        im.paste(sc, (x0, y0))
    return im.resize((w, h), Image.LANCZOS)


os.makedirs(os.path.join(OUT, "icons"), exist_ok=True)
for s in (16, 32, 48, 64, 96, 128, 192, 256, 512, 1024):
    icon(s).save(os.path.join(OUT, "icons", f"n8-gd73-{s}.png"), optimize=True)
icon(256).save(os.path.join(OUT, "icons", "n8-gd73.ico"), sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
shot = os.path.join(ROOT, "docs/screenshots/firmware/02-afu.png")
banner(2100, 900, "N8-GD-73", shot=shot, stack=True).save(os.path.join(OUT, "banner-21x9.png"), optimize=True)
banner(1600, 400, "N8-GD-73", shot=shot).save(os.path.join(OUT, "banner-4x1.png"), optimize=True)
banner(1200, 300, "N8-GD-73", sub=False).save(os.path.join(OUT, "logo-wide.png"), optimize=True)
# Übersicht des Iconsets
sizes = (16, 32, 48, 64, 96, 128, 256)
sheet = Image.new("RGB", (sum(sizes) + 30 * len(sizes) + 30, 256 + 80), (240, 244, 248))
x = 30
for s in sizes:
    ic = Image.open(os.path.join(OUT, "icons", f"n8-gd73-{s}.png"))
    sheet.paste(ic, (x, 40 + 256 - s), ic)
    x += s + 30
sheet.save(os.path.join(OUT, "iconset.png"), optimize=True)
