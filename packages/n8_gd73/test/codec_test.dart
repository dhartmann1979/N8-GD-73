// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Codec-Slot: Aufbau und Einhängen hinter das N8-Abbild. Mit echter v1.06 nur, wenn die Datei lokal liegt
// (N8_STOCK_DIR oder stock/), sonst nur die Teile ohne Herstellerdatei.
import 'dart:io';
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

Uint8List? _donor() {
  for (final d in [Platform.environment['N8_STOCK_DIR'], '../../stock', '/tmp/stock']) {
    if (d == null) continue;
    for (final n in ['GD-73_v1.06.bin', 'fw.bin']) {
      final f = File('$d/$n');
      if (f.existsSync() && f.lengthSync() == stock106.size) return f.readAsBytesSync();
    }
  }
  return null;
}

void main() {
  test('falscher Spender wird abgelehnt', () {
    expect(() => buildCodecSlot(Uint8List(1000)), throwsA(isA<CodecException>()));
  });

  test('Abbild ohne Slot bleibt beim Entfernen gleich', () {
    final img = Uint8List.fromList(List.generate(5000, (i) => i & 0xFF));
    expect(findCodecSlot(img), isNull);
    expect(stripCodecSlot(img).length, 5000);
  });

  final donor = _donor();
  test('Slot aus v1.06 hinter dem Abbild', () {
    final img = Uint8List.fromList(List.generate(31472, (i) => i * 7 & 0xFF));
    final out = withCodecSlot(img, donor!);
    expect(findCodecSlot(out), 0x8000);
    expect(out.sublist(0, img.length), img);
    // Kopf, Code, Tabellen, dann die Blockliste ("N8BLK1", Anzahl, 91 × CRC-32)
    expect(out.length, 0x8000 + codecSlotHeader + 81040 + 11492 + 8 + 4 * 91);
    // zweimal einhängen ergibt dasselbe
    expect(withCodecSlot(out, donor), out);
    expect(stripCodecSlot(out).length, 0x8000);
  }, skip: donor == null ? 'GD-73_v1.06.bin nicht lokal vorhanden' : false);
}
