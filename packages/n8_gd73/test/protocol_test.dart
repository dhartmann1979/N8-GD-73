// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

import 'sim_radio.dart';

void main() {
  test('Prüfsumme nach RFC 1071', () {
    expect(checksum([0x00, 0x01, 0xf2, 0x03, 0xf4, 0xf5, 0xf6, 0xf7]), 0x220D);
  });

  test('Datenpaket: Aufbau und Prüfsumme', () {
    final p = PacketBuilder().build(Pkt.stx, 7, List.generate(53, (i) => i));
    expect(p.length, 64);
    expect(p.sublist(0, 3), [0x68, 0x21, Pkt.stx]);
    expect(p[6] | p[7] << 8, 55);
    expect(p[8] | p[9] << 8, 7);
    expect(p.sublist(10, 63), List.generate(53, (i) => i));
    expect(p[63], 0x10);
    expect(checksum(p), 0);
  });

  test('Dateikopf und Reste im Puffer wie beim Original', () {
    final pb = PacketBuilder();
    pb.build(Pkt.stx, 1, List.filled(53, 0xAA));
    final h = pb.build(Pkt.soh, 0, '436668'.codeUnits);
    expect(h[6], 8);
    expect(String.fromCharCodes(h.sublist(10, 16)), '436668');
    expect(h[16], 0x10);
    expect(h[17], 0xAA); // Rest des vorigen Pakets
    expect(checksum(h, 17), 0);
  });

  test('Aufteilung eines Abbilds in Originalgröße', () {
    final img = Uint8List(stockSize);
    final s = plan(img);
    expect(s.first.opt, Pkt.soh);
    final data = s.skip(1).toList();
    expect(data.length, (stockSize + 52) ~/ 53);
    expect(data.take(data.length - 1).every((x) => x.opt == Pkt.stx), isTrue);
    expect(data.last.opt, Pkt.eot);
    expect(data.last.count, data.length);
    expect(data.last.data.length, stockSize % 53);
    expect(buildAllPackets(img).length, s.length * 64);
  });

  test('Abbild, dessen Länge durch 53 teilbar ist, endet mit vollem EOT', () {
    final s = plan(Uint8List(53 * 3));
    expect(s.length, 4);
    expect(s.last.opt, Pkt.eot);
    expect(s.last.data.length, 53);
  });

  group('Flasher gegen simuliertes Funkgerät', () {
    test('ID lesen, Update, Abbild kommt unverändert an', () async {
      final r = SimRadio();
      final f = Gd73Flasher(r, pause: Duration.zero);
      expect(await f.readId(), '0X0200F2B2');
      await f.enterUpgrade();
      final img = Uint8List.fromList(List.generate(10000, (i) => (i * 31 + 7) & 0xFF));
      var last = 0;
      await f.writeImage(img, progress: (i, n) => last = i);
      expect(r.errors, isEmpty);
      expect(r.announced, img.length);
      expect(r.finished, isTrue);
      expect(r.image.toBytes(), img);
      expect(last, plan(img).length);
    });

    test('falscher Paketzähler bricht ab', () async {
      final r = SimRadio()..corruptCounterAt = 5;
      final f = Gd73Flasher(r, pause: Duration.zero);
      await f.enterUpgrade();
      expect(() => f.writeImage(Uint8List(1000)), throwsA(isA<FlashException>()));
    });

    test('zu großes Abbild wird abgelehnt', () async {
      final f = Gd73Flasher(SimRadio(), pause: Duration.zero);
      expect(() => f.writeImage(Uint8List(maxImageSize + 1)), throwsA(isA<FlashException>()));
    });
  });
}
