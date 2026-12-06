# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'tools'))
import gd73_flash as f

def test_checksum_rfc1071():
    # Beispiel aus RFC 1071: 0001 f203 f4f5 f6f7 -> Summe ddf2, Prüfsumme 220d
    assert f.checksum(bytes.fromhex('0001f203f4f5f6f7')) == 0x220D

def test_packet_layout_and_checksum():
    pb = f.PacketBuilder()
    p = pb.build(f.STX, 7, bytes(range(53)))
    assert len(p) == 64 and p[:2] == b'h!' and p[2] == f.STX
    assert p[6] | p[7] << 8 == 55 and p[8] | p[9] << 8 == 7
    assert p[10:63] == bytes(range(53)) and p[63] == 0x10
    assert f.checksum(p[:64]) == 0          # Prüfsumme eingesetzt -> Gesamtsumme 0

def test_header_packet():
    pb = f.PacketBuilder()
    p = pb.build(f.SOH, 0, b'436668')
    assert p[6] == 8 and p[10:16] == b'436668' and p[16] == 0x10
    assert f.checksum(p[:17]) == 0

def test_plan_stock_size():
    img = bytes(436668)
    steps = list(f.plan(img))
    assert steps[0][0] == f.SOH and steps[0][1] == 0
    data = steps[1:]
    assert len(data) == -(-436668 // 53)
    assert all(s[0] == f.STX for s in data[:-1]) and data[-1][0] == f.EOT
    assert data[-1][1] == len(data) and len(data[-1][2]) == 436668 % 53
    assert b''.join(s[2] for s in data) == img
