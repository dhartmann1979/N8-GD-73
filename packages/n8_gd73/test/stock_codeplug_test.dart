// SPDX-License-Identifier: MIT
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

void main() {
  test('Rahmen: Prüfsumme über ganzen Rahmen ist 0, Dekodieren erkennt Fehler', () {
    final f = StockCpFrame(StockCpCmd.next, [0x34, 0x12]).encode();
    expect(f.first, 0x68);
    expect(f.last, 0x10);
    expect(StockCpFrame.checksum(f), 0);
    expect(StockCpFrame.decode(f)!.block, 0x1234);
    final bad = Uint8List.fromList(f)..[8] ^= 1;
    expect(StockCpFrame.decode(bad), isNull);
    // ungerade Länge
    final g = StockCpFrame(0, [1, 2, 3]).encode();
    expect(StockCpFrame.decode(g)!.payload, [1, 2, 3]);
  });

  test('Lesen und Schreiben gegen nachgebildetes Gerät, auch mit verlorenen Antworten', () async {
    final dev = SimStockCpDevice();
    for (var i = 0; i < stockCpSize; i++) {
      dev.flash[i] = (i * 7 + (i >> 8)) & 0xFF;
    }
    final s = StockCpSession(dev);
    expect((await s.info()).text, startsWith('GD-73'));
    final img = await s.read();
    expect(img, dev.flash);

    final neu = Uint8List(stockCpSize)..fillRange(0, stockCpSize, 0x5A);
    dev.dropEvery = 7;
    await s.write(neu);
    expect(dev.flash, neu);
    expect(dev.rebooted, isTrue);
    dev.dropEvery = 5;
    expect(await s.read(), neu);
  });
}
