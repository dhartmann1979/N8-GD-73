// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Läuft nur, wenn die Originalfirmware in ../../stock/ liegt (n8gd73 fetch -o ../../stock, dazu --version 1.05).
import 'dart:io';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

void main() {
  test('Liste der Originalfirmwares: neueste zuerst, Prüfsummen eindeutig', () {
    expect(stockReleases.first, stockLatest);
    expect(stockReleases.map((r) => r.sha256Hex).toSet().length, stockReleases.length);
    expect(stockReleaseOf(stock105.sha256Hex), stock105);
    expect(stockReleaseOf('00'), isNull);
  });
  for (final rel in stockReleases) {
    final f = File('../../stock/${rel.fileName}');
    test('Originalfirmware ${rel.label}: Prüfsumme, Startcode, Ladeadresse 0x0301A000', () {
      final b = f.readAsBytesSync();
      expect(b.length, rel.size);
      expect(sha256Of(b), rel.sha256Hex);
      expect(startsLikeStock(b), isTrue);
      final r = findBase(b);
      expect(r.base, appBase);
      expect(r.share, greaterThan(0.95));
      expect(r.anchors.length, 6);
    }, skip: f.existsSync() ? false : 'stock/${rel.fileName} fehlt');
  }
}
