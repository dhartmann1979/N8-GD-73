// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Codeplug N8CP: Abbild bauen/lesen, Abbild der Firmware (firmware/n8/test/cp_test.c) lesen, USB-Befehle 7–10 gegen
// ein simuliertes Gerät.
import 'dart:io';
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

class SimN8 implements SondeLink {
  Uint8List img;
  final Uint8List stage = Uint8List(codeplugMax);
  final List<Uint8List> _out = [];
  int commits = 0;
  SimN8(this.img);
  int g32(List<int> b, int o) => b[o] | b[o + 1] << 8 | b[o + 2] << 16 | b[o + 3] << 24;
  List<int> u32(int v) => [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];

  @override
  Future<void> send(Uint8List d) async {
    final r = <int>[d[0], d[1], 0, 0];
    switch (d[0]) {
      case CodeplugCmd.info:
        r.addAll([...u32(0xC84015), ...u32(0x200000), ...u32(0x1F0000), ...u32(img.length), 1, 0, 0, 0x60, 0, 0, 0, 0]);
      case CodeplugCmd.read:
        final a = g32(d, 4), n = d[8];
        r.addAll(img.sublist(a, a + n));
      case CodeplugCmd.write:
        final a = g32(d, 4), n = d[8];
        stage.setRange(a, a + n, d.sublist(12, 12 + n));
      case CodeplugCmd.commit:
        final l = g32(d, 4);
        try {
          Codeplug.fromImage(Uint8List.fromList(stage.sublist(0, l)));
          img = Uint8List.fromList(stage.sublist(0, l));
          commits++;
          r.addAll([0, 0, 0, 0]);
        } catch (_) {
          r.addAll([3, 0, 0, 0]);
        }
      default:
        r[2] = 1;
    }
    _out.add(Uint8List.fromList(r));
  }

  @override
  Future<Uint8List> receive({int timeoutMs = 1000}) async => _out.isEmpty ? Uint8List(0) : _out.removeAt(0);
  @override
  Future<void> close() async {}
}

void main() {
  final kanaele = [
    Kanal('Anruf 70cm', 433500000, 433500000),
    Kanal('DB0XYZ Düsseldorf lang', 439100000, 431500000, mode: Modulation.dmr, farbcode: 3, zeitschlitz: 2, sprechgruppe: 262),
    Kanal('PMR 1', 446006250, 446006250, ctcss: '88.5'),
  ];

  test('Abbild hin und zurück', () {
    final g = Grundeinstellungen(rufzeichen: 'DL1ABC', dmrId: 2621234, squelch: 6);
    final img = Codeplug(einstellungen: g, kanaele: kanaele).toImage();
    final c = Codeplug.fromImage(img);
    expect(c.einstellungen!.rufzeichen, 'DL1ABC');
    expect(c.einstellungen!.squelch, 6);
    expect(c.kanaele.length, 3);
    expect(c.kanaele[1].name, 'DB0XYZ Duesseldo');
    expect(c.kanaele[1].txHz, 431500000);
    expect(c.kanaele[1].mode, Modulation.dmr);
    expect(c.kanaele[1].farbcode, 3);
    expect(c.kanaele[1].sprechgruppe, 262);
    expect(c.kanaele[2].ctcss, '88.5');
    img[40] ^= 1;
    expect(() => Codeplug.fromImage(img), throwsA(isA<CodeplugException>()));
  });

  test('Abbild der Firmware lesen', () {
    final c = Codeplug.fromImage(File('test/data/cp_default.bin').readAsBytesSync());
    expect(c.kanaele.length, 6);
    expect(c.kanaele.first.name, 'ANRUF 70CM');
    expect(c.kanaele.first.rxHz, 433500000);
    expect(c.kanaele[4].nurHoeren, isTrue);
    expect(c.einstellungen!.startzeile1, 'Die N8schicht');
  });

  test('über USB lesen und schreiben', () async {
    final sim = SimN8(File('test/data/cp_default.bin').readAsBytesSync());
    final l = CodeplugLink(Sonde(sim));
    expect((await l.info()).flashSize, 0x200000);
    final c = await l.read();
    c.kanaele = kanaele;
    await l.write(c);
    expect(sim.commits, 1);
    final d = await l.read();
    expect(d.kanaele.map((k) => k.name), ['Anruf 70cm', 'DB0XYZ Duesseldo', 'PMR 1']);
  });

  test('Kontakte: CSV, Block, Firmware-Format', () {
    const csv = 'RADIO_ID,CALLSIGN,FIRST_NAME,LAST_NAME,CITY\n2621234,dl1abc,Jörg,X,Y\n3101111,K1ABC,Al,B,C\n'
        '2621111,"DO1XY",Anna,,\n';
    final k = kontakteAusCsv(csv, praefixe: ['DL', 'DO']);
    expect(k.map((c) => c.rufzeichen), ['DL1ABC', 'DO1XY']);
    final b = kontakteBlock(k, standardSprechgruppen());
    final r = kontakteAusBlock(b);
    expect(r.kontakte.first.id, 2621111); // sortiert
    expect(r.kontakte[1].name, 'Joerg');
    expect(r.gruppen.length, 5);
    final img = Codeplug(kanaele: [], kontakte: b).toImage();
    expect(Codeplug.fromImage(img).kontakte, b);
  });
}
