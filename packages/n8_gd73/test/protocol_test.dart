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
    final img = Uint8List(stock105.size);
    final s = plan(img);
    expect(s.first.opt, Pkt.soh);
    final data = s.skip(1).toList();
    expect(data.length, (stock105.size + 52) ~/ 53);
    expect(data.take(data.length - 1).every((x) => x.opt == Pkt.stx), isTrue);
    expect(data.last.opt, Pkt.eot);
    expect(data.last.count, data.length);
    expect(data.last.data.length, stock105.size % 53);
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

    test('falsch bestätigter Zähler: weiter wie das Original, aber gemeldet', () async {
      final r = SimRadio()..corruptCounterAt = 5;
      final f = Gd73Flasher(r, pause: Duration.zero);
      await f.enterUpgrade();
      final log = <String>[];
      await f.writeImage(Uint8List(1000), debug: log.add);
      expect(log.any((l) => l.contains('bestätigt Zähler 12')), isTrue);
      expect(r.received.where((c) => c == 5).length, 2); // Zähler 5 nicht erhöht, nächstes Stück mit 5
    });

    test('nachlaufendes „h!C“ nach dem Kopf löst keine doppelten Pakete aus', () async {
      final r = SimRadio()..strayC = true;
      final f = Gd73Flasher(r, pause: Duration.zero);
      await f.enterUpgrade();
      final img = Uint8List.fromList(List.generate(500, (i) => i & 0xFF));
      final log = <String>[];
      await f.writeImage(img, debug: log.add);
      expect(r.errors, isEmpty);
      expect(r.received, List.generate(10, (i) => i + 1)); // jedes Paket genau einmal
      expect(r.image.toBytes(), img);
      expect(log.first, contains('Antwort ohne ACK 68 21 43'));
      expect(log.where((l) => l.contains('Antwort ohne ACK')).length, 1);
    });

    test('Funkgerät löscht Flash (lange Pause): warten, nicht vorzeitig wiederholen', () async {
      final r = SimRadio()
        ..busyAt = 2
        ..busyReads = 90; // 5,4 s ohne Antwort
      final f = Gd73Flasher(r, pause: Duration.zero);
      await f.enterUpgrade();
      final img = Uint8List(300);
      await f.writeImage(img);
      expect(r.errors, isEmpty);
      expect(r.received, [1, 2, 3, 4, 5, 6]);
    });

    test('ohne Antwort nach resendAfter dasselbe Paket noch einmal', () async {
      final r = SimRadio()
        ..busyAt = 1
        ..busyFor = const Duration(milliseconds: 120);
      final f = Gd73Flasher(r, pause: Duration.zero, resendAfter: const Duration(milliseconds: 50));
      await f.enterUpgrade();
      final log = <String>[];
      await f.writeImage(Uint8List(53), debug: log.add);
      expect(r.received.first, 1);
      expect(r.received.length, greaterThanOrEqualTo(2));
      expect(log.any((l) => l.contains('sende erneut')), isTrue);
    });

    test('Nullbytes beim Schreiben einer Flash-Seite (GD-73, Paket 5): warten statt abbrechen', () async {
      final r = SimRadio()
        ..zerosAt = 5
        ..zeroCount = 500; // mehr als die 100 fremden Antworten, an denen 0.3.2 scheiterte
      final f = Gd73Flasher(r, pause: Duration.zero, resendAfter: const Duration(seconds: 10));
      await f.enterUpgrade();
      final img = Uint8List.fromList(List.generate(800, (i) => i & 0xFF));
      final log = <String>[];
      await f.writeImage(img, debug: log.add);
      expect(r.errors, isEmpty);
      expect(r.received, List.generate(16, (i) => i + 1)); // nichts doppelt
      expect(r.image.toBytes(), img);
      expect(log.any((l) => l.contains('Antwort ohne ACK')), isFalse);
    });

    test('ACK hinten an Null-Paketen in einer Lesung (GD-73 unter Linux) wird erkannt, ohne zu wiederholen', () async {
      for (var pk = 1; pk <= 5; pk++) {
        final r = SimRadio()
          ..zerosAt = pk
          ..zeroCount = 3
          ..zerosGlued = true;
        final f = Gd73Flasher(r, pause: Duration.zero, resendAfter: const Duration(seconds: 2));
        await f.enterUpgrade();
        final sw = Stopwatch()..start();
        await f.writeImage(Uint8List(53 * 5));
        expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
        expect(r.received, [1, 2, 3, 4, 5]);
      }
      expect(antwortAus(Uint8List.fromList([0, 0, 0x68, 0x21, 0, 6])).toList(), [0x68, 0x21, 0, 6]);
    });

    test('verlorene Pakete (GD-73-Muster): früh wiederholen, nichts doppelt speichern', () async {
      final r = SimRadio()..dropFirst.addAll([1, 6, 8, 11, 20, 21, 28]);
      final f = Gd73Flasher(r, pause: Duration.zero, resendAfter: const Duration(milliseconds: 30));
      await f.enterUpgrade();
      final img = Uint8List.fromList(List.generate(53 * 40, (i) => (i * 7) & 0xFF));
      final log = <String>[];
      final sw = Stopwatch()..start();
      await f.writeImage(img, debug: log.add);
      expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
      expect(r.errors, isEmpty);
      expect(r.image.toBytes(), img);
      expect(log.firstWhere((l) => l.startsWith('Fertig')), contains('7 davon mit Wiederholung'));
      expect(log.last, contains('1×: 7'));
    });

    test('späte Bestätigung des vorigen Pakets wird übersprungen', () async {
      final r = SimRadio()..dropFirst.add(3);
      final f = Gd73Flasher(r, pause: Duration.zero, resendAfter: const Duration(milliseconds: 20));
      await f.enterUpgrade();
      final img = Uint8List.fromList(List.generate(53 * 6, (i) => i & 0xFF));
      await f.writeImage(img);
      expect(r.image.toBytes(), img);
      expect(r.errors, isEmpty);
    });

    test('Abbruch nach giveUpAfter', () async {
      final r = SimRadio()
        ..busyAt = 2
        ..busyFor = const Duration(seconds: 10);
      final f = Gd73Flasher(r,
          pause: Duration.zero, resendAfter: const Duration(milliseconds: 40), giveUpAfter: const Duration(milliseconds: 150));
      await f.enterUpgrade();
      expect(() => f.writeImage(Uint8List(200)), throwsA(isA<FlashException>()));
    });

    test('Startbefehl 0x33: Funkgerät springt, keine Antwort', () async {
      final r = SimRadio();
      final f = Gd73Flasher(r, pause: Duration.zero);
      expect(await f.runApp(listenMs: 50), isEmpty);
      expect(r.started, isTrue);
    });
  });
}
