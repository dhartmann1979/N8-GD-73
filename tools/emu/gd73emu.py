#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Die N8schicht
#
# GD-73-Simulator: führt eine Firmware für das GD-73 (Originalfirmware v1.06, auf Wunsch mit N8-Optik-Patch) auf dem
# PC aus und macht Bilder vom Display. Zweck: Vorschaubilder der N8-Optik und Prüfen, dass der Patch läuft, ohne
# Funkgerät (docs/optik.md, „Simulator“).
#
# Aufbau: Der Befehlssatz (C-SKY V2, CK803) wird nicht selbst dekodiert. objdump aus unserem C-SKY-Compiler zerlegt
# das Abbild; jede Zeile wird einmal in eine kleine Python-Funktion übersetzt. Dazu Modelle für das, was die Firmware
# zum Laufen braucht: SRAM, Taktverwaltung, Zeitgeber (Betriebssystem-Takt), Interrupt-Controller, GPIO mit Tasten,
# SPI-Display (ST7565, 128 x 64), SPI-Datenflash, ADC. Funk (AT1846S, HR_C7000) ist nur als Speicher da.
#
# Die Originalfirmware liest der Simulator nur aus der Datei des Nutzers; in diesem Repository steht nichts davon.
#
#   gd73emu.py GD-73_v1.06.bin [--patch n8-gd73-optik.n8p] [--skript tasten.txt] [-o bilder/]
import argparse
import pickle, os, re, struct, subprocess, sys, tempfile, zlib, hashlib

M32 = 0xFFFFFFFF
APP = 0x0301A000


def s32(v):
    v &= M32
    return v - (1 << 32) if v & 0x80000000 else v


# ───────────────────────── Speicher und Geräte ─────────────────────────

class Lcd:
    """ST7565-Controller: 8 Seiten x 132 Spalten, Bit 0 oben."""

    def __init__(self):
        self.ram = [bytearray(132) for _ in range(9)]
        self.page = self.col = 0
        self.on = False
        self.contrast = 0
        self._c81 = False
        self.writes = 0

    def cmd(self, c):
        if self._c81:
            self.contrast, self._c81 = c, False
        elif 0xB0 <= c <= 0xB8:
            self.page = c & 0xF
        elif c & 0xF0 == 0x10:
            self.col = (self.col & 0x0F) | ((c & 0xF) << 4)
        elif c <= 0x0F:
            self.col = (self.col & 0xF0) | c
        elif c == 0x81:
            self._c81 = True
        elif c == 0xAF:
            self.on = True
        elif c == 0xAE:
            self.on = False

    def data(self, d):
        if self.col < 132:
            self.ram[self.page][self.col] = d
        self.col += 1
        self.writes += 1

    def image(self):
        return [bytes(self.ram[p][:128]) for p in range(8)]


class DataFlash:
    """SPI-Datenflash (Befehle 03 lesen, 0B schnell lesen, 05 Status, 06 schreiben erlauben, 02 Seite, 20/D8 löschen, 9F ID)."""

    def __init__(self, size=2 << 20, path=None):
        self.mem = bytearray(b'\xff' * size)
        self.path = path
        if path and os.path.exists(path):
            d = open(path, 'rb').read()
            self.mem[:len(d)] = d
        self.reset()

    def reset(self):
        self.buf = []
        self.out = []

    def xfer(self, b):
        """Ein Byte senden, ein Byte zurück (Vollduplex)."""
        self.buf.append(b)
        c = self.buf[0]
        n = len(self.buf)
        if c in (0x03, 0x0B):
            hdr = 4 if c == 0x03 else 5
            if n > hdr:
                a = (self.buf[1] << 16 | self.buf[2] << 8 | self.buf[3]) + (n - hdr - 1)
                return self.mem[a % len(self.mem)]
            return 0xFF
        if c == 0x05:
            return 0x00
        if c == 0x9F:
            return [0, 0xC8, 0x40, 0x15][min(n - 1, 3)]
        if c == 0x02 and n > 4:
            a = (self.buf[1] << 16 | self.buf[2] << 8 | self.buf[3]) + (n - 5)
            a = (a & ~0xFF) | (a & 0xFF)
            self.mem[a % len(self.mem)] &= b
        return 0xFF

    def cs_end(self):
        if self.buf and self.buf[0] in (0x20, 0xD8) and len(self.buf) >= 4:
            a = self.buf[1] << 16 | self.buf[2] << 8 | self.buf[3]
            n = 4096 if self.buf[0] == 0x20 else 65536
            a &= ~(n - 1)
            self.mem[a:a + n] = b'\xff' * n
        self.reset()


class Board:
    def __init__(self, image, dataflash=None, log=print):
        self.log = log
        self.sram = bytearray(0x60000)
        self.flash = bytearray(b'\xff' * 0x100000)
        self.flash[APP - 0x03000000:APP - 0x03000000 + len(image)] = image
        self.modem = bytearray(0x10000)       # 0x18000000
        self.c7000 = bytearray(0x10000)       # 0x16000000 (Register des HR_C7000, hier nur Speicher)
        self.io = {}                          # sonstige Register: letzter geschriebener Wert
        self.lcd = Lcd()
        self.df = DataFlash(path=dataflash)
        self.gpio_dr = [0, 0, 0]              # Ausgänge A, B, C
        self.gpio_in = [0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF & ~(1 << 18)]  # Eingänge (Taste gedrückt = 0; C18 = 0: kein Ladegerät)
        self.gpio_raw = [0, 0, 0]
        self.gpio_last = list(self.gpio_in)
        self.i2c_rx = []
        self.matrix = set()                   # gedrückte Matrixtasten (Spalte, Zeile)
        self.ssi_rx = {}                      # SPI-Controller: empfangene Bytes
        self.timers = [dict(load=0, cur=0, ctrl=0, irq=0) for _ in range(8)]
        self.intc = {0x08: M32, 0x68: M32}
        self.pending = set()
        self.cycles = 0
        self.unknown = {}

    # GPIO-Basis -> Index
    GPIO = {0x14020000: 0, 0x14100000: 1, 0x14110000: 2}
    GPIO_BASE = (0x14020000, 0x14100000, 0x14110000)
    SSI = (0x140A0000, 0x140B0000, 0x140E0000, 0x14150000, 0x04000000)

    def pin(self, n):
        return self.gpio_dr[n // 32] >> (n % 32) & 1

    # Tasten: direkte (Pin) und Fronttasten der Matrix (Spalte B13/B24, Zeile B14–B16), wie firmware/n8/keys_hw.c
    KEYS = {'SEITE': 40, 'LAUTER': 41, 'LEISER': 42, 'PTT': 43, 'EIN': 44,
            'ESC': (13, 14), 'MENU': (13, 15), 'AUF': (13, 16), 'P2': (24, 14), 'P1': (24, 15), 'AB': (24, 16)}

    GPIO_VEC = {0: 47, 1: 46, 2: 49}  # Interrupt-Vektoren der GPIO-Blöcke A, B, C (Registrierung in v1.06)

    def gpio_ext(self, g):
        """Pegel an den Pins: Ausgänge aus DR, Eingänge von außen (Tasten)."""
        base = self.GPIO_BASE[g]
        ddr = self.io.get(base + 4, 0)
        v = (self.gpio_in[g] & ~ddr) | (self.gpio_dr[g] & ddr)
        if g == 1:  # Tastenmatrix: Spalte als Ausgang auf 0 zieht die Zeile der gedrückten Taste auf 0
            for col, row in self.matrix:
                if ddr >> col & 1 and not self.gpio_dr[1] >> col & 1:
                    v &= ~(1 << row)
        return v & M32

    def gpio_update(self):
        """GPIO-Interrupts (DesignWare-Art): 0x30 an, 0x34 Maske, 0x38 Flanke, 0x3C Polarität, 0x4C quittieren."""
        for g, base in enumerate(self.GPIO_BASE):
            lvl = self.gpio_ext(g)
            last = self.gpio_last[g]
            en = self.io.get(base + 0x30, 0)
            typ = self.io.get(base + 0x38, 0)
            pol = self.io.get(base + 0x3C, 0)
            trig = ((~last & lvl) & pol) | ((last & ~lvl) & ~pol)
            act = (lvl & pol) | (~lvl & ~pol)
            raw = (self.gpio_raw[g] | (trig & en & typ)) & typ | (act & en & ~typ)
            self.gpio_raw[g] = raw & M32
            self.gpio_last[g] = lvl
            v = self.GPIO_VEC[g]
            if raw & en & ~self.io.get(base + 0x34, 0) & M32:
                self.pending.add(v)
            else:
                self.pending.discard(v)

    def key(self, pin, down):
        if isinstance(pin, str):
            pin = self.KEYS[pin.upper()] if not pin.isdigit() else int(pin)
        if isinstance(pin, tuple):
            (self.matrix.add if down else self.matrix.discard)(pin)
            self.gpio_update()
            return
        g, b = pin // 32, pin % 32
        if down:
            self.gpio_in[g] &= ~(1 << b)
        else:
            self.gpio_in[g] |= 1 << b
        self.gpio_update()

    # ── Lesen/Schreiben ──
    def rd(self, a, n):
        a &= M32
        if a < 0x60000:
            return int.from_bytes(self.sram[a:a + n], 'little')
        if 0x03000000 <= a < 0x03100000:
            o = a - 0x03000000
            return int.from_bytes(self.flash[o:o + n], 'little')
        if 0x18000000 <= a < 0x18010000:
            o = a - 0x18000000
            return int.from_bytes(self.modem[o:o + n], 'little')
        if 0x16000000 <= a < 0x16010000:
            o = a - 0x16000000
            return int.from_bytes(self.c7000[o:o + n], 'little')
        return self.io_rd(a, n)

    def wr(self, a, v, n):
        a &= M32
        b = (v & ((1 << (8 * n)) - 1)).to_bytes(n, 'little')
        if a < 0x60000:
            self.sram[a:a + n] = b
        elif 0x18000000 <= a < 0x18010000:
            o = a - 0x18000000
            self.modem[o:o + n] = b
        elif 0x16000000 <= a < 0x16010000:
            o = a - 0x16000000
            self.c7000[o:o + n] = b
        elif 0x03000000 <= a < 0x03100000:
            self.log(f'Schreiben in den Programmflash {a:#x}')
        else:
            self.io_wr(a, v & ((1 << (8 * n)) - 1), n)

    def io_rd(self, a, n):
        base, off = a & 0xFFFF0000, a & 0xFFFF
        if a == 0xE000F000:
            return self.io.get(a, 0)
        if base in self.GPIO:
            g = self.GPIO[base]
            if off == 0x00:
                return self.gpio_dr[g]
            if off == 0x50:
                return self.gpio_ext(g)
            if off == 0x40:
                return self.gpio_raw[g] & self.io.get(base + 0x30, 0) & ~self.io.get(base + 0x34, 0)
            if off == 0x44:
                return self.gpio_raw[g]
        if base == 0x14080000:  # I2C-Controller (DesignWare-Art): nie beschäftigt, gelesene Bytes = 0
            if off == 0x70:
                return 0x06 | (0x08 if self.i2c_rx else 0)
            if off == 0x78:
                return len(self.i2c_rx)
            if off == 0x10:
                return self.i2c_rx.pop(0) if self.i2c_rx else 0
            if off == 0x9C:
                return self.io.get(base + 0x6C, 0) & 1
            return 0
        if base in self.SSI:
            q = self.ssi_rx.setdefault(base, [])
            if off == 0x28:  # Status: nicht beschäftigt, Sendepuffer frei/leer, Empfang vorhanden
                return 0x06 | (0x08 if q else 0)
            if off == 0x24:
                return len(q)
            if off == 0x20:
                return 0
            if off == 0x60:
                return q.pop(0) if q else 0xFF
        if base == 0x11000000:
            v = self.io.get(a, 0)
            if off == 0x04:
                v |= 0xC0000000  # PLL eingerastet, umgeschaltet
            return v
        if base == 0x14000000:
            return self.timer_rd(off)
        if base == 0x17000000:
            return self.intc.get(off, 0)
        if base == 0x140D0000:  # ADC: Status 0x18 = fertig, Messwerte etwa 7,8 V Akku
            return 0 if off in (0x00, 0x08, 0x18, 0x20, 0x28, 0x2C) else 470
        if base == 0x13000000:
            return self.io.get(a, 0)
        self.unknown[a] = self.unknown.get(a, 0) + 1
        return self.io.get(a, 0)

    def io_wr(self, a, v, n):
        base, off = a & 0xFFFF0000, a & 0xFFFF
        self.io[a] = v
        if base in self.GPIO:
            g = self.GPIO[base]
            if off == 0x00:
                old = self.gpio_dr[g]
                self.gpio_dr[g] = v
                if g == 0 and (old ^ v) >> 18 & 1 and v >> 18 & 1:  # Datenflash: Chip-Select A18 hoch = Ende
                    self.df.cs_end()
            if off == 0x4C:
                self.gpio_raw[g] &= ~v
            if off in (0x04, 0x30, 0x34, 0x38, 0x3C, 0x4C) or (off == 0 and g == 1):
                self.gpio_update()
            return
        if base == 0x14080000 and off == 0x10 and v & 0x100:
            self.i2c_rx.append(0)
        if base in self.SSI:
            if off == 0x60:
                q = self.ssi_rx.setdefault(base, [])
                if base == 0x140E0000:  # Display, A0 = C6
                    (self.lcd.data if self.pin(70) else self.lcd.cmd)(v & 0xFF)
                    q.append(0xFF)
                elif base == 0x140A0000:  # Datenflash
                    q.append(self.df.xfer(v & 0xFF))
                else:
                    q.append(0xFF)
                if len(q) > 64:
                    del q[0]
            elif off == 0x10 and base == 0x140A0000 and v == 0:
                pass
            return
        if base == 0x14000000:
            self.timer_wr(off, v)
            return
        if base == 0x17000000:
            self.intc[off] = v
            return

    # ── Zeitgeber (DesignWare APB, je 0x14 Byte; Interrupt = Vektor 33 + Nummer) ──
    def timer_rd(self, off):
        if off >= 0xA0:
            return sum(1 << i for i, t in enumerate(self.timers) if t['irq'])
        i, r = divmod(off, 0x14)
        if i >= 8:
            return 0
        t = self.timers[i]
        if r == 0:
            return t['load']
        if r == 4:
            return int(t['cur']) & M32
        if r == 8:
            return t['ctrl']
        if r == 0x0C:
            t['irq'] = 0
            self.pending.discard(33 + i)
            return 0
        if r == 0x10:
            return t['irq']
        return 0

    def timer_wr(self, off, v):
        if off >= 0xA0:
            return
        i, r = divmod(off, 0x14)
        if i >= 8:
            return
        t = self.timers[i]
        if r == 0:
            t['load'] = v
        elif r == 8:
            if v & 1 and not t['ctrl'] & 1:
                t['cur'] = t['load']
            t['ctrl'] = v

    def tick(self, cyc):
        """cyc CPU-Takte (168 MHz) vergehen; Zeitgeber laufen mit 42 MHz."""
        self.cycles += cyc
        for i, t in enumerate(self.timers):
            if not t['ctrl'] & 1 or not t['load']:
                continue
            t['cur'] -= cyc / 4
            while t['cur'] <= 0:
                t['cur'] += t['load']
                if not t['ctrl'] & 4:
                    t['irq'] = 1
                    self.pending.add(33 + i)

    def irq(self):
        """Höchster freigegebener, anstehender Vektor oder None."""
        for v in sorted(self.pending):
            n = v - 32
            m = self.intc.get(0x08, M32) if n < 32 else self.intc.get(0x68, M32)
            if not m >> (n % 32) & 1:
                return v
        return None


# ───────────────────────── Prozessor ─────────────────────────

class Stop(Exception):
    pass


class Cpu:
    def __init__(self, board):
        self.b = board
        self.r = [0] * 32
        self.c = 0
        self.psr = 0x80000100
        self.vbr = 0
        self.epsr = self.epc = 0
        self.cr = {}
        self.pc = APP
        self.code = {}
        self.text = {}
        self.redis = None
        self.acc = 0

    def getpsr(self):
        return (self.psr & ~1) | self.c

    def setpsr(self, v):
        self.psr = v & M32
        self.c = v & 1

    def exception(self, vec):
        self.epsr = self.getpsr()
        self.epc = self.pc
        self.psr = (self.psr & ~((0xFF << 16) | 0x140)) | 0x80000000 | (vec << 16)
        self.pc = self.b.rd(self.vbr + 4 * vec, 4) & ~1

    def load_dis(self, path, lines=None):
        for line in (lines if lines is not None else open(path)):
            m = re.match(r'\s*([0-9a-f]+):\s+([0-9a-f]{4,8})\s+(\S+)\s*(.*)$', line.rstrip())
            if not m:
                continue
            a = int(m.group(1), 16)
            size = len(m.group(2)) // 2
            ops = m.group(4).split('//')[0].strip()
            self.text[a] = (size, m.group(3), ops)

    def compile(self, a):
        if a not in self.text and self.redis:
            # Lineares Zerlegen ist an Daten zwischen Funktionen aus dem Takt geraten: ab hier neu zerlegen.
            self.load_dis(None, self.redis(a))
        if a not in self.text:
            raise Stop(f'kein Befehl bei {a:#x}')
        size, mn, ops = self.text[a]
        f = build(self, a, size, mn, ops)
        self.code[a] = f
        return f


REG = {f'r{i}': i for i in range(32)}
REG.update(sp=14, lr=15)


def rn(s):
    return REG[s.strip()]


def num(s):
    s = s.strip()
    return int(s, 0)


def split_ops(ops):
    """Operanden an Kommas trennen, aber nicht in (rx, ry << n) und cr<a, b>."""
    out, cur, depth, prev = [], '', 0, ''
    for ch in ops:
        if ch == '(' or (ch == '<' and prev.isalpha()):
            depth += 1
        elif ch == ')' or (ch == '>' and depth and prev != '>' and not cur.endswith('<')):
            depth = max(0, depth - 1)
        if ch == ',' and depth == 0:
            out.append(cur.strip())
            cur = ''
        else:
            cur += ch
        prev = ch
    if cur.strip():
        out.append(cur.strip())
    return out


def build(cpu, a, size, mn, ops):
    """Übersetzt einen Befehl in eine Funktion f(cpu) -> nächste Adresse."""
    r = cpu.r
    b = cpu.b
    nxt = a + size
    o = split_ops(ops)

    def bad(msg='nicht umgesetzt'):
        def f(c):
            raise Stop(f'{msg}: {a:#x} {mn} {ops}')
        return f

    # ── Sprünge ──
    if mn in ('br', 'bt', 'bf', 'bsr', 'bez', 'bnez', 'bhz', 'blsz', 'blz', 'bhsz'):
        if mn in ('br', 'bt', 'bf', 'bsr'):
            t = num(o[0])
        else:
            x, t = rn(o[0]), num(o[1])
        if mn == 'br':
            return lambda c: t
        if mn == 'bt':
            return lambda c: t if c.c else nxt
        if mn == 'bf':
            return lambda c: nxt if c.c else t
        if mn == 'bsr':
            def f(c):
                r[15] = nxt
                return t
            return f
        cond = {'bez': lambda v: v == 0, 'bnez': lambda v: v != 0, 'bhz': lambda v: s32(v) > 0,
                'blsz': lambda v: s32(v) <= 0, 'blz': lambda v: s32(v) < 0, 'bhsz': lambda v: s32(v) >= 0}[mn]
        return lambda c: t if cond(r[x]) else nxt
    if mn in ('jmp', 'jsr'):
        x = rn(o[0])
        if mn == 'jmp':
            return lambda c: r[x] & ~1
        def f(c):
            t = r[x] & ~1
            r[15] = nxt
            return t
        return f
    if mn == 'rts':
        return lambda c: r[15] & ~1
    if mn == 'rte':
        def f(c):
            c.setpsr(c.epsr)
            return c.epc
        return f
    if mn == 'nie':
        def f(c):
            r[14] = (r[14] - 8) & M32
            b.wr(r[14], c.epc, 4)
            b.wr(r[14] + 4, c.epsr, 4)
            c.psr |= 0x140
            return nxt
        return f
    if mn in ('push', 'pop'):
        regs = []
        for part in o:
            if '-' in part:
                x, y = part.split('-')
                regs += list(range(rn(x), rn(y) + 1))
            else:
                regs.append(rn(part))
        n = 4 * len(regs)
        if mn == 'push':
            def f(c):
                sp = (r[14] - n) & M32
                for i, x in enumerate(regs):
                    b.wr(sp + 4 * i, r[x], 4)
                r[14] = sp
                return nxt
            return f
        def f(c):
            sp = r[14]
            for i, x in enumerate(regs):
                r[x] = b.rd(sp + 4 * i, 4)
            r[14] = (sp + n) & M32
            return r[15] & ~1
        return f
    if mn in ('stm', 'ldm'):
        x, y = o[0].split('-')
        regs = list(range(rn(x), rn(y) + 1))
        base = rn(o[1].strip('()'))
        if mn == 'stm':
            def f(c):
                for i, q in enumerate(regs):
                    b.wr(r[base] + 4 * i, r[q], 4)
                return nxt
            return f
        def f(c):
            p = r[base]
            for i, q in enumerate(regs):
                r[q] = b.rd(p + 4 * i, 4)
            return nxt
        return f

    # ── Laden/Speichern ──
    m = re.match(r'(ld|st)\.(b|h|w|hs|bs)$', mn)
    if m:
        n = {'b': 1, 'h': 2, 'w': 4, 'hs': 2, 'bs': 1}[m.group(2)]
        sgn = m.group(2) in ('hs', 'bs')
        z = rn(o[0])
        bx, off = o[1].strip('()').split(',')
        bx, off = rn(bx), num(off)
        if m.group(1) == 'ld':
            def f(c):
                v = b.rd(r[bx] + off, n)
                if sgn and v >> (8 * n - 1):
                    v |= M32 ^ ((1 << 8 * n) - 1)
                r[z] = v
                return nxt
            return f
        def f(c):
            b.wr(r[bx] + off, r[z], n)
            return nxt
        return f
    m = re.match(r'(ldr|str)\.(b|h|w|hs|bs)$', mn)
    if m:
        n = {'b': 1, 'h': 2, 'w': 4, 'hs': 2, 'bs': 1}[m.group(2)]
        sgn = m.group(2) in ('hs', 'bs')
        z = rn(o[0])
        mm = re.match(r'\((r\d+), (r\d+) << (\d+)\)', o[1])
        if not mm:
            return bad()
        bx, ix, sh = rn(mm.group(1)), rn(mm.group(2)), int(mm.group(3))
        if m.group(1) == 'ldr':
            def f(c):
                v = b.rd(r[bx] + (r[ix] << sh), n)
                if sgn and v >> (8 * n - 1):
                    v |= M32 ^ ((1 << 8 * n) - 1)
                r[z] = v
                return nxt
            return f
        def f(c):
            b.wr(r[bx] + (r[ix] << sh), r[z], n)
            return nxt
        return f
    if mn in ('lrw', 'grs'):
        z, v = rn(o[0]), num(o[1]) & M32
        def f(c):
            r[z] = v
            return nxt
        return f
    if mn in ('mfcr', 'mtcr'):
        z = rn(o[0])
        cr = int(re.match(r'cr<(\d+), (\d+)>', o[1]).group(1))
        if mn == 'mfcr':
            def f(c):
                r[z] = {0: c.getpsr(), 1: c.vbr, 2: c.epsr, 4: c.epc}.get(cr, c.cr.get(cr, 0))
                return nxt
            return f
        def f(c):
            v = r[z]
            if cr == 0:
                c.setpsr(v)
            elif cr == 1:
                c.vbr = v
            elif cr == 2:
                c.epsr = v
            elif cr == 4:
                c.epc = v
            else:
                c.cr[cr] = v
            return nxt
        return f
    if mn in ('psrclr', 'psrset'):
        bits = {'ie': 0x40, 'fe': 0x10, 'ee': 0x100, 'af': 0x2}
        msk = 0
        for x in o:
            msk |= bits[x]
        if mn == 'psrclr':
            def f(c):
                c.psr &= ~msk
                return nxt
            return f
        def f(c):
            c.psr |= msk
            return nxt
        return f

    # ── Rechnen ──
    def un(fn):  # rz = fn(rx)  (2 Operanden: rz, rx)
        z, x = rn(o[0]), rn(o[1])
        def f(c):
            r[z] = fn(r[x]) & M32
            return nxt
        return f

    if mn == 'mov':
        return un(lambda v: v)
    if mn == 'movi':
        z, v = rn(o[0]), num(o[1])
        def f(c):
            r[z] = v
            return nxt
        return f
    if mn == 'movih':
        z, v = rn(o[0]), num(o[1]) << 16
        def f(c):
            r[z] = v
            return nxt
        return f
    if mn == 'bmaski':
        z, v = rn(o[0]), (1 << num(o[1])) - 1
        def f(c):
            r[z] = v & M32
            return nxt
        return f
    if mn == 'bgeni':
        z, v = rn(o[0]), 1 << num(o[1])
        def f(c):
            r[z] = v
            return nxt
        return f
    if mn in ('zextb', 'zexth', 'sextb', 'sexth', 'revb', 'revh', 'abs', 'ff0', 'ff1'):
        fn = {
            'zextb': lambda v: v & 0xFF, 'zexth': lambda v: v & 0xFFFF,
            'sextb': lambda v: (v & 0xFF) - ((v & 0x80) << 1), 'sexth': lambda v: (v & 0xFFFF) - ((v & 0x8000) << 1),
            'revb': lambda v: int.from_bytes((v & M32).to_bytes(4, 'little'), 'big'),
            'revh': lambda v: ((v & 0x00FF00FF) << 8) | ((v >> 8) & 0x00FF00FF),
            'abs': lambda v: abs(s32(v)),
            'ff1': lambda v: 32 - (v & M32).bit_length(),
            'ff0': lambda v: 32 - ((~v) & M32).bit_length(),
        }[mn]
        return un(fn)
    if mn in ('xtrb0', 'xtrb1', 'xtrb2', 'xtrb3'):
        sh = {'xtrb0': 24, 'xtrb1': 16, 'xtrb2': 8, 'xtrb3': 0}[mn]
        z, x = rn(o[0]), rn(o[1])
        def f(c):
            v = (r[x] >> sh) & 0xFF
            r[z] = v
            c.c = int(v != 0)
            return nxt
        return f
    if mn in ('zext', 'sext'):
        z, x, msb, lsb = rn(o[0]), rn(o[1]), num(o[2]), num(o[3])
        w = msb - lsb + 1
        mask = (1 << w) - 1
        if mn == 'zext':
            def f(c):
                r[z] = (r[x] >> lsb) & mask
                return nxt
            return f
        def f(c):
            v = (r[x] >> lsb) & mask
            if v >> (w - 1):
                v -= 1 << w
            r[z] = v & M32
            return nxt
        return f
    if mn == 'ins':
        z, x, msb, lsb = rn(o[0]), rn(o[1]), num(o[2]), num(o[3])
        mask = ((1 << (msb - lsb + 1)) - 1) << lsb
        def f(c):
            r[z] = (r[z] & ~mask | (r[x] << lsb) & mask) & M32
            return nxt
        return f

    # Zwei- und Dreioperanden: rz, rx[, ry|imm]
    ALU = {
        'addu': lambda x, y: x + y, 'subu': lambda x, y: x - y, 'and': lambda x, y: x & y, 'or': lambda x, y: x | y,
        'xor': lambda x, y: x ^ y, 'nor': lambda x, y: ~(x | y), 'andn': lambda x, y: x & ~y,
        'lsl': lambda x, y: x << (y & 63) if (y & 63) < 32 else 0, 'lsr': lambda x, y: x >> (y & 63) if (y & 63) < 32 else 0,
        'asr': lambda x, y: s32(x) >> min(y & 63, 31), 'rotl': lambda x, y: ((x << (y & 31)) | (x >> (32 - (y & 31)))) if y & 31 else x,
        'mult': lambda x, y: x * y, 'mulsh': lambda x, y: s16(x) * s16(y),
        'divu': lambda x, y: x // y if y else 0, 'divs': lambda x, y: int(s32(x) / s32(y)) if s32(y) else 0,
        'ixw': lambda x, y: x + (y << 2), 'ixh': lambda x, y: x + (y << 1),
        'addi': lambda x, y: x + y, 'subi': lambda x, y: x - y, 'andi': lambda x, y: x & y, 'ori': lambda x, y: x | y,
        'xori': lambda x, y: x ^ y, 'andni': lambda x, y: x & ~y,
        'lsli': lambda x, y: x << y, 'lsri': lambda x, y: x >> y, 'asri': lambda x, y: s32(x) >> y,
        'rotli': lambda x, y: ((x << y) | (x >> (32 - y))) if y else x,
        'bseti': lambda x, y: x | (1 << y), 'bclri': lambda x, y: x & ~(1 << y),
    }
    if mn in ALU:
        fn = ALU[mn]
        imm = mn.endswith('i') and mn not in ('rotl',) and mn not in ('mulsh',)
        if len(o) == 2:
            z = x = rn(o[0])
            y = o[1]
        else:
            z, x, y = rn(o[0]), rn(o[1]), o[2]
        if y.startswith('r') or y in ('sp', 'lr'):
            yy = rn(y)
            def f(c):
                r[z] = fn(r[x], r[yy]) & M32
                return nxt
            return f
        v = num(y)
        def f(c):
            r[z] = fn(r[x], v) & M32
            return nxt
        return f
    if mn in ('addc', 'subc'):
        if len(o) == 2:
            z = x = rn(o[0])
            y = rn(o[1])
        else:
            z, x, y = rn(o[0]), rn(o[1]), rn(o[2])
        if mn == 'addc':
            def f(c):
                s = r[x] + r[y] + c.c
                r[z] = s & M32
                c.c = s >> 32
                return nxt
            return f
        def f(c):
            s = r[x] - r[y] - (1 - c.c)
            r[z] = s & M32
            c.c = int(s >= 0)
            return nxt
        return f

    # ── Vergleiche und Bedingungen ──
    if mn in ('cmphs', 'cmplt', 'cmpne', 'tst'):
        x, y = rn(o[0]), rn(o[1])
        fn = {'cmphs': lambda a_, b_: a_ >= b_, 'cmplt': lambda a_, b_: s32(a_) < s32(b_),
              'cmpne': lambda a_, b_: a_ != b_, 'tst': lambda a_, b_: (a_ & b_) != 0}[mn]
        def f(c):
            c.c = int(fn(r[x], r[y]))
            return nxt
        return f
    if mn in ('cmphsi', 'cmplti', 'cmpnei', 'btsti'):
        x, v = rn(o[0]), num(o[1])
        fn = {'cmphsi': lambda a_: a_ >= v, 'cmplti': lambda a_: s32(a_) < v, 'cmpnei': lambda a_: a_ != v,
              'btsti': lambda a_: (a_ >> v) & 1}[mn]
        def f(c):
            c.c = int(bool(fn(r[x])))
            return nxt
        return f
    if mn == 'tstnbz':
        x = rn(o[0])
        def f(c):
            v = r[x]
            c.c = int(all((v >> s) & 0xFF for s in (0, 8, 16, 24)))
            return nxt
        return f
    if mn in ('mvc', 'mvcv'):
        z = rn(o[0])
        inv = mn == 'mvcv'
        def f(c):
            r[z] = c.c ^ inv
            return nxt
        return f
    if mn in ('incf', 'inct', 'decf', 'dect'):
        z, x, v = rn(o[0]), rn(o[1]), num(o[2])
        want = 1 if mn.endswith('t') else 0
        sg = 1 if mn.startswith('inc') else -1
        def f(c):
            if c.c == want:
                r[z] = (r[x] + sg * v) & M32
            return nxt
        return f
    if mn in ('decne', 'decgt', 'declt'):
        z, x, v = rn(o[0]), rn(o[1]), num(o[2])
        def f(c):
            t = (r[x] - v) & M32
            r[z] = t
            c.c = int({'decne': t != 0, 'decgt': s32(t) > 0, 'declt': s32(t) < 0}[mn])
            return nxt
        return f
    # DSP-Erweiterung des CK803 (im DMR-Codec): Akkumulator HI:LO, hier als eine Python-Ganzzahl c.acc
    if mn in ('muls', 'mulsa', 'mulss', 'mulsha', 'mulshs'):
        x, y = rn(o[0]), rn(o[1])
        half = mn.startswith('mulsh')
        sg = -1 if mn.endswith('s') and mn != 'muls' else 1
        keep = mn != 'muls'
        def f(c):
            p = s16(r[x]) * s16(r[y]) if half else s32(r[x]) * s32(r[y])
            c.acc = (c.acc if keep else 0) + sg * p
            return nxt
        return f
    if mn in ('mfhi', 'mflo', 'mflos', 'mthi', 'mtlo'):
        z = rn(o[0])
        def f(c):
            a = c.acc
            if mn == 'mfhi':
                r[z] = (a >> 32) & M32
            elif mn == 'mflo':
                r[z] = a & M32
            elif mn == 'mflos':
                r[z] = max(-0x80000000, min(0x7FFFFFFF, a)) & M32
            elif mn == 'mtlo':
                c.acc = s32(r[z])
            else:
                c.acc = (s32(r[z]) << 32) | (c.acc & M32)
            return nxt
        return f
    if mn in ('bkpt', '.long:', 'bpop', 'bpush'):
        return bad('Datenwort ausgeführt')
    if mn in ('sync', 'idly', 'wait', 'doze', 'stop', 'nop'):
        return lambda c: nxt
    return bad()


def s16(v):
    v &= 0xFFFF
    return v - 0x10000 if v & 0x8000 else v


# ───────────────────────── Ablauf ─────────────────────────

def wfile(path, data):
    with open(path, 'wb' if isinstance(data, (bytes, bytearray)) else 'w') as fh:
        fh.write(data)


def disassemble(img_path, workdir, cross):
    """Abbild in eine ELF-Datei packen und mit objdump zerlegen (Flash ab 0x0301A000, RAM-Teil ab 0x10000)."""
    img = open(img_path, 'rb').read()
    out = []
    elfs = disassemble.elfs = []
    parts = [('fw', img, APP), ('ram', img[0x47B00:0x47B00 + 0x2170C], 0x10000)]
    stub = os.path.join(workdir, 'stub.o')
    subprocess.run([cross + 'as', '-mcpu=ck803ef', '-o', stub, '/dev/null'], check=True)
    for name, data, base in parts:
        b = os.path.join(workdir, name + '.bin')
        wfile(b, data)
        o = os.path.join(workdir, name + '.o')
        subprocess.run([cross + 'objcopy', '--add-section', '.fw=' + b, '--set-section-flags',
                        '.fw=alloc,code,load,contents', stub, o], check=True)
        ld = os.path.join(workdir, name + '.ld')
        wfile(ld, f'SECTIONS {{ . = {base:#x}; .fw : {{ *(.fw) }} }}\n')
        e = os.path.join(workdir, name + '.elf')
        subprocess.run([cross + 'ld', '-T', ld, o, '-o', e, '--no-warn-rwx-segments'], check=True)
        d = os.path.join(workdir, name + '.dis')
        with open(d, 'w') as fh:
            subprocess.run([cross + 'objdump', '-d', e], check=True, stdout=fh)
        out.append(d)
        elfs.append((base, base + len(data), e))
    return out


def apply_patch(base, patch):
    assert patch[:8] == b'N8OPTIK1'
    fmt, ver, baddr, blen, n, _, _ = struct.unpack('<7I', patch[8:36])
    assert patch[36:68] == hashlib.sha256(base).digest(), 'Patch passt nicht auf diese Datei'
    img = bytearray(base)
    o = 68
    for _ in range(n):
        a, l = struct.unpack('<II', patch[o:o + 8])
        o += 8
        img[a - APP:a - APP + l] = patch[o:o + l]
        o += l + (-l % 4)
    img += b'\xff' * (baddr - APP - len(img))
    img += patch[o:o + blen]
    return bytes(img)


def png(path, pages, scale=4, fg=(16, 24, 32), bg=(196, 216, 168)):
    w, h = 128, 64
    raw = bytearray()
    for y in range(h * scale):
        raw.append(0)
        yy = y // scale
        for x in range(w * scale):
            on = pages[yy // 8][x // scale] >> (yy % 8) & 1
            raw += bytes(fg if on else bg)
    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    data = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w * scale, h * scale, 8, 2, 0, 0, 0))
    data += chunk(b'IDAT', zlib.compress(bytes(raw), 9)) + chunk(b'IEND', b'')
    wfile(path, data)


class Sim:
    def __init__(self, image, cross, dataflash=None, log=print):
        self.log = log
        self.work = tempfile.mkdtemp(prefix='gd73emu-')
        p = os.path.join(self.work, 'image.bin')
        wfile(p, image)
        self.board = Board(image, dataflash, log)
        self.cpu = Cpu(self.board)
        for d in disassemble(p, self.work, cross):
            self.cpu.load_dis(d)
        elfs = disassemble.elfs

        def redis(a):
            for lo, hi, e in elfs:
                if lo <= a < hi:
                    r = subprocess.run([cross + 'objdump', '-d', f'--start-address={a:#x}',
                                        f'--stop-address={min(a + 0x200, hi):#x}', e],
                                       check=True, capture_output=True, text=True)
                    return r.stdout.splitlines()
            return []
        self.cpu.redis = redis
        self.hist = {}
        # Sicherheitschip (I2C 0x7A über GPIO A5/A6) ist nicht nachgebildet. Im echten Gerät antwortet er; hier
        # liefert die Prüfroutine (RAM 0x16EB0) direkt "echt" (0) und setzt den Merker wie nach erfolgreicher Prüfung.
        # Sonst springt v1.06 nach drei Fehlschlägen in eine zufällige Strafroutine (u. a. Endlosschleife).
        self.stub(0x16EB0, 0, pokes={0x3248C: 1})

    def stub(self, addr, ret, pokes=None):
        """Funktion ersetzen: Rückgabewert setzen, Bytes schreiben, sofort zurückkehren."""
        b = self.board

        def f(cpu):
            for a, v in (pokes or {}).items():
                b.sram[a] = v
            cpu.r[0] = ret
            return cpu.r[15]
        self.cpu.code[addr] = f

    def run_ms(self, ms, chunk=64):
        cpu, b = self.cpu, self.board
        code = cpu.code
        target = b.cycles + int(ms * 168000)
        pc = cpu.pc
        while b.cycles < target:
            for _ in range(chunk):
                f = code.get(pc) or cpu.compile(pc)
                cpu.pc = pc
                pc = f(cpu)
            cpu.pc = pc
            b.tick(chunk)
            if cpu.psr & 0x40 and cpu.psr & 0x100:
                v = b.irq()
                if v is not None:
                    cpu.exception(v)
                    pc = cpu.pc
        cpu.pc = pc

    def screen(self):
        return self.board.lcd.image()

    # Zustand sichern/laden (z. B. nach dem 7-s-Start), damit nicht jeder Lauf neu bootet. Übersetzter Code bleibt,
    # weil er nur vom Abbild abhängt; Listen und Puffer werden an Ort und Stelle ersetzt (Code hält Verweise darauf).
    def save(self, path):
        c, b = self.cpu, self.board
        st = dict(cpu={k: getattr(c, k) for k in ('c', 'psr', 'vbr', 'epsr', 'epc', 'cr', 'pc', 'acc')}, r=list(c.r),
                  board={k: v for k, v in b.__dict__.items() if k not in ('log', 'lcd', 'df')},
                  lcd=dict(b.lcd.__dict__), df={k: v for k, v in b.df.__dict__.items() if k != 'path'})
        wfile(path, pickle.dumps(st))

    def load(self, path):
        c, b = self.cpu, self.board
        st = pickle.loads(open(path, 'rb').read())
        c.r[:] = st['r']
        for k, v in st['cpu'].items():
            setattr(c, k, v)
        for obj, d in ((b, st['board']), (b.lcd, st['lcd']), (b.df, st['df'])):
            for k, v in d.items():
                cur = getattr(obj, k, None)
                if isinstance(cur, (bytearray, list)) and type(cur) is type(v) and len(cur) == len(v):
                    cur[:] = v
                else:
                    setattr(obj, k, v)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('stock')
    ap.add_argument('--patch')
    ap.add_argument('--cross', default=os.environ.get('CROSS', 'csky-elf-'))
    ap.add_argument('--skript', help='Ablauf: Zeilen "warte MS", "taste NAME|PIN MS", "bild NAME", "sichern DATEI", "datenflash ADR HEX…"')
    ap.add_argument('--laden', help='gesicherten Zustand laden (Skriptbefehl "sichern DATEI" legt ihn an)')
    ap.add_argument('-o', '--out', default='emu-bilder')
    a = ap.parse_args()
    base = open(a.stock, 'rb').read()
    img = apply_patch(base, open(a.patch, 'rb').read()) if a.patch else base
    os.makedirs(a.out, exist_ok=True)
    sim = Sim(img, a.cross)
    b = sim.board
    if a.laden:
        sim.load(a.laden)
    script = open(a.skript).read().splitlines() if a.skript else ['taste EIN 2050', 'warte 6000', 'bild start']
    try:
        for line in script:
            p = line.split('#')[0].split()
            if not p:
                continue
            if p[0] == 'warte':
                sim.run_ms(int(p[1]))
            elif p[0] == 'taste':
                b.key(p[1], True)
                sim.run_ms(int(p[2]) if len(p) > 2 else 150)
                b.key(p[1], False)
            elif p[0] == 'datenflash':  # datenflash ADRESSE BYTES…: Inhalt des Datenflash vorgeben (vor dem Start)
                a0 = int(p[1], 0)
                for i, v in enumerate(p[2:]):
                    b.df.mem[a0 + i] = int(v, 16)
            elif p[0] == 'sichern':
                sim.save(p[1])
            elif p[0] == 'bild':
                png(os.path.join(a.out, p[1] + '.png'), sim.screen())
                print('Bild', p[1], 'LCD an' if b.lcd.on else 'LCD aus', f'{b.cycles / 168e6:.2f} s')
    except Stop as e:
        print('Halt:', e, f'nach {b.cycles / 168e6:.3f} s', file=sys.stderr)
        png(os.path.join(a.out, 'halt.png'), sim.screen())
        raise SystemExit(1)


if __name__ == '__main__':
    main()
