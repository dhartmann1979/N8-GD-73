#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
"""Prüft das Sonden-Abbild: Es muss mit 2C 11 01 C0 beginnen, sonst startet der Bootloader es nicht."""
import sys

data = open(sys.argv[1], 'rb').read()
if data[:4] != bytes([0x2C, 0x11, 0x01, 0xC0]):
    sys.exit(f'{sys.argv[1]}: beginnt nicht mit 2C 11 01 C0, der Bootloader würde es nicht starten')
if data[4:6] != bytes([0x20, 0x64]):
    sys.exit(f'{sys.argv[1]}: Byte 4-5 sind nicht 20 64 (zweite Hälfte von mtcr r1, psr)')
if data[0xB0:0xB4] != bytes([0x00, 0x01, 0x00, 0x80]):
    sys.exit(f'{sys.argv[1]}: an 0xB0 steht nicht der PSR-Wert 0x80000100')
if len(data) > 942080:
    sys.exit(f'{sys.argv[1]}: zu groß ({len(data)} Byte)')
print(f'{sys.argv[1]}: {len(data)} Byte, Signatur gut')
