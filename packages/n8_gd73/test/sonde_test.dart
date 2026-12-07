// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Sonde gegen ein simuliertes Gerät, das das Protokoll von firmware/sonde/sonde.c spricht.
import 'dart:io';
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

class SimSonde implements SondeLink {
  final Map<int, int> mem = {};
  final List<Uint8List> _out = [];
  int get32(List<int> b, int o) => b[o] | b[o + 1] << 8 | b[o + 2] << 16 | b[o + 3] << 24;
  List<int> u32(int v) => [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];
  bool stale = false; // schickt vor jeder Antwort eine alte
  int version = 12;
  int faults = 0, faultStage = 0, faultVec = 0, faultPc = 0;

  @override
  Future<void> send(Uint8List d) async {
    final r = <int>[d[0], d[1], 0, 0];
    switch (d[0]) {
      case SondeCmd.info:
        r.addAll([version, 0, 0, 0, ...u32(0x4F54270A), ...u32(0), ...u32(0x30000), if (version >= 2) ...u32(0x40080000),
          if (version >= 3) ...[...u32(faults | 7 << 16 | faultStage << 24), ...u32(faultVec), ...u32(faultPc)],
          if (version >= 4) ...u32(1),
          ...'N8-GD-73 Sonde 0.$version'.codeUnits, 0]);
      case SondeCmd.read32:
        final a = get32(d, 4), n = d[8];
        if (n < 1 || n > 14) {
          r[2] = 2;
        } else {
          for (var i = 0; i < n; i++) {
            r.addAll(u32(mem[a + 4 * i] ?? 0));
          }
        }
      case SondeCmd.write32:
        final a = get32(d, 4), v = get32(d, 8), m = get32(d, 12);
        final old = mem[a] ?? 0;
        mem[a] = (old & ~m) | (v & m);
        r.addAll([...u32(old), ...u32(mem[a]!)]);
      case SondeCmd.read8:
        final a = get32(d, 4), n = d[8];
        for (var i = 0; i < n; i++) {
          final w = mem[(a + i) & ~3] ?? 0;
          r.add((w >> (8 * ((a + i) & 3))) & 0xFF);
        }
      case SondeCmd.clocks:
        r.addAll([...u32(version >= 12 ? 0x101 : 3), ...u32(0x8000000C), ...u32((1 << 18) | (24 << 6) | 0x12), ...u32(2), ...u32(4), ...u32(0x30000),
          ...u32(0xC0000000), ...u32((1 << 18) | (28 << 6) | 0x12), ...u32(0x70006), ...u32(0x4), ...u32(1), ...u32(3), ...u32(0x09), ...u32(0x40060000), ...u32(version >= 12 ? 0x0C010000 : 0x010502)]);
      default:
        r[2] = 1;
    }
    if (stale) _out.add(Uint8List.fromList([d[0], (d[1] - 1) & 0xFF, 0, 0]));
    _out.add(Uint8List.fromList(r));
  }

  @override
  Future<Uint8List> receive({int timeoutMs = 1000}) async => _out.isEmpty ? Uint8List(0) : _out.removeAt(0);
  @override
  Future<void> close() async {}
}

String t0(SondeTakt t) => t.text();

void main() {
  test('Info, Lesen über mehrere Stücke, Schreiben mit Maske, Bytes', () async {
    final sim = SimSonde()..version = 11;
    final s = Sonde(sim);
    final i = await s.info();
    expect(i.text, 'N8-GD-73 Sonde 0.11');
    expect(i.versionText, '0.11');
    expect(t0(await s.takt()), contains('Takt-Suche (ab 0.10): Versuch 2 von 5, 1 gültige Anfragen'));
    expect(t0(await s.takt()), contains('GGPIO (USB-Pad) beim Start: 0x40060000 (Pad im Suspend!)'));
    expect(t0(await s.takt()), contains('Kern-Reset fertig (PHY-Takt läuft): ja, AHB'));
    final t = await s.takt();
    expect(t.text(), contains('USB-Takt 48.0 MHz'));
    expect(t.text(), contains('VCO 576 MHz'));
    expect(t.text(), contains('(globales NAK gesetzt!), globales NAK 1× gelöscht, 3 SETUP-Pakete'));
    expect(i.pcgcctlBoot, 1);
    expect(i.usbId, 0x4F54270A);
    expect(i.pad, 0x40080000);
    expect(i.stage, 7);
    expect(i.faults, 0);
    expect(i.faultText, 'Keine CPU-Ausnahme seit dem Start.');
    final alt = await Sonde(SimSonde()..version = 1).info();
    expect(alt.text, 'N8-GD-73 Sonde 0.1');
    expect(alt.pad, 0);
    expect(alt.faultText, '');
    final v2 = await Sonde(SimSonde()..version = 2).info();
    expect(v2.text, 'N8-GD-73 Sonde 0.2');
    expect(v2.pad, 0x40080000);
    final v3 = await Sonde(SimSonde()..version = 3).info();
    expect(v3.text, 'N8-GD-73 Sonde 0.3');
    expect(v3.pcgcctlBoot, -1);
    final kaputt = await Sonde(SimSonde()
          ..faults = 2
          ..faultStage = 3
          ..faultVec = 2
          ..faultPc = 0x00020134)
        .info();
    expect(kaputt.faults, 2);
    expect(kaputt.faultPc, 0x00020134);
    expect(kaputt.faultText, contains('Nummer 2 bei 0x00020134 (Schritt 3: USB-Pad eingestellt)'));
    for (var k = 0; k < 20; k++) {
      sim.mem[0x14100000 + 4 * k] = k * 3;
    }
    expect(await s.read32(0x14100000, 20), [for (var k = 0; k < 20; k++) k * 3]);
    sim.mem[0x14020000] = 0xF0F0;
    final w = await s.write32(0x14020000, 0x0001, mask: 0x000F);
    expect(w.old, 0xF0F0);
    expect(w.now, 0xF0F1);
    sim.mem[0x0301A000] = 0xC001112C;
    expect(await s.read8(0x0301A000, 4), [0x2C, 0x11, 0x01, 0xC0]);
  });

  test('Alte Antworten werden übersprungen', () async {
    final sim = SimSonde()..stale = true;
    sim.mem[0x100] = 42;
    expect(await Sonde(sim).read32(0x100), [42]);
  });

  test('Sonde 0.12: Takt wie die Originalfirmware, keine Takt-Suche', () async {
    final s = Sonde(SimSonde());
    final i = await s.info();
    expect(i.versionText, '0.12');
    final t = await s.takt();
    expect(t.wieOriginal, isTrue);
    expect(t.text(), contains('Sonde: Takt wie die Originalfirmware eingestellt (168 MHz, USB 48 MHz), alle Taktfreigaben an'));
    expect(t.text(), contains('Gültige Gerätebeschreibungs-Anfragen: 1'));
    expect(t.text(), isNot(contains('Takt-Suche')));
  });

  test('GPIO: Änderungen mit Pin-Namen und Index', () async {
    final sim = SimSonde();
    final s = Sonde(sim);
    final a = await s.gpio();
    sim.mem[0x14100000 + 0x50] = 1 << 13; // PTB13 wird high
    sim.mem[0x14110000 + 0x04] = 1 << 2; // PTC2 wird Ausgang
    final b = await s.gpio();
    final ch = b.changes(a);
    expect(ch, contains('PTB13 (45): 0 → 1, Eingang'));
    expect(ch, contains('PTC2 (66): 0 → 0, Ausgang, Richtung geändert'));
    expect(ch.length, 2);
    expect(b.table(), contains('GPIO B: DR 0x00000000  DDR 0x00000000  Pegel 0x00002000'));
  });

  test('Zahlen und Schreibschutz', () {
    expect(parseZahl('0x1410_0000'), 0x14100000);
    expect(parseZahl('42'), 42);
    expect(() => parseZahl('x'), throwsFormatException);
    expect(schreibenErlaubt(0x14100000), isTrue);
    expect(schreibenErlaubt(0x0301A000), isFalse);
    expect(schreibenErlaubt(0x00020000), isFalse);
  });

  test('Sonden-Abbild in der App startet beim Bootloader', () {
    final f = File('../../app/assets/firmware/n8-gd73-sonde.bin');
    final b = f.readAsBytesSync();
    expect(hasLoaderSignature(b), isTrue);
    expect(b.length, lessThan(16384));
    expect(startsLikeStock(b), isFalse);
  });

  test('Urteil der USB-Beobachtung nach dem Start', () {
    expect(UsbVerlauf().urteil, contains('blieb am USB'));
    expect((UsbVerlauf()..loaderGone = true).urteil, contains('Der Sprung fand statt'));
    expect((UsbVerlauf()
              ..loaderGone = true
              ..sondeSeen = true)
            .urteil,
        contains('Sonde hat sich gemeldet'));
  });

  test('Sonden-Abbild 0.12: Einsprung wie gefordert, Rest läuft aus dem RAM', () {
    final b = File('../../app/assets/firmware/n8-gd73-sonde.bin').readAsBytesSync();
    expect(b.sublist(0, 6), [0x2C, 0x11, 0x01, 0xC0, 0x20, 0x64]);
    expect(b.sublist(0xB0, 0xB4), [0x00, 0x01, 0x00, 0x80]);
    expect(String.fromCharCodes(b), contains('N8-GD-73 Sonde 0.12'));
  });
}
