// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

/// Testcodeplug wie im Simulator (tools/emu): eine Zone „PMR446“ mit Kanal 1, Kanal „PMR1“ 446,00625 MHz.
Uint8List testImage() {
  final img = Uint8List(stockCpSize);
  img[stockZoneCountAt] = 1;
  stockNameEncode(img, stockZoneAt, 'PMR446');
  img[stockZoneAt + 16] = 1;
  img[stockZoneAt + 17] = 1;
  for (var j = 1; j < 16; j++) {
    img[stockZoneAt + 17 + 2 * j] = 0xFF;
    img[stockZoneAt + 18 + 2 * j] = 0xFF;
  }
  img[stockChannelCountAt] = 1;
  stockNameEncode(img, stockChannelAt, 'PMR1');
  final bd = ByteData.sublistView(img);
  bd.setUint32(stockChannelAt + 0x27, 446006250, Endian.little);
  bd.setUint32(stockChannelAt + 0x2B, 446006250, Endian.little);
  img[stockChannelAt + 0x50 - 0x10] = 0x42; // ein unbekanntes Byte, muss erhalten bleiben
  return img;
}

void main() {
  test('Zonen und Kanäle lesen', () {
    final cp = StockCodeplug.parse(testImage());
    expect(cp.zonen.single.name, 'PMR446');
    expect(cp.zonen.single.kanaele, [1]);
    final k = cp.kanaele.single;
    expect(k.name, 'PMR1');
    expect(k.rxHz, 446006250);
    expect(k.txHz, 446006250);
    expect(k.leer, isFalse);
  });

  test('ohne Änderung bytegleich zurück', () {
    final img = testImage();
    expect(StockCodeplug.parse(img).toBytes(), img);
  });

  test('bearbeiten, Kanal anhängen, unbekannte Bytes bleiben', () {
    final cp = StockCodeplug.parse(testImage());
    cp.kanaele.first.name = 'N8 TEST';
    final n = cp.kanalNeu();
    n.name = 'PMR2';
    n.rxHz = n.txHz = 446018750;
    cp.zonen.first.kanaele.add(2);
    final out = cp.toBytes();
    final again = StockCodeplug.parse(out);
    expect(again.kanaele.map((c) => c.name), ['N8 TEST', 'PMR2']);
    expect(again.kanaele[1].rxHz, 446018750);
    expect(again.kanaele[1].raw[0x40], 0x42);
    expect(again.zonen.first.kanaele, [1, 2]);
    expect(out[stockZoneAt + 17 + 2 * 2], 0xFF);
  });

  test('Prüfung', () {
    final cp = StockCodeplug.parse(testImage());
    cp.zonen.first.kanaele.add(7);
    expect(cp.pruefen(), contains('Zone 1: Kanal 7 gibt es nicht'));
    expect(() => cp.kanaele.first.name = 'VIEL ZU LANG', throwsFormatException);
  });
}
