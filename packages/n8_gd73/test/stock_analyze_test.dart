// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Läuft nur, wenn die Originalfirmware in ../../stock/ liegt (n8gd73 fetch -o ../../stock).
import 'dart:io';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

void main() {
  final f = File('../../stock/$stockName');
  test('Originalfirmware: Prüfsumme, Startcode, Ladeadresse 0x0301A000', () {
    final b = f.readAsBytesSync();
    expect(b.length, stockSize);
    expect(sha256Of(b), stockSha256);
    expect(startsLikeStock(b), isTrue);
    final r = findBase(b);
    expect(r.base, appBase);
    expect(r.share, greaterThan(0.95));
    expect(r.anchors.length, 6);
  }, skip: f.existsSync() ? false : 'stock/$stockName fehlt');
}
