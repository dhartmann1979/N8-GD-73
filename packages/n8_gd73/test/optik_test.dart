// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// N8-Optik-Patch (docs/optik.md): Datei aus der App lesen und auf v1.06 anwenden. Mit echter v1.06 nur, wenn die
// Datei lokal liegt (N8_STOCK_DIR oder stock/), sonst nur die Teile ohne Herstellerdatei.
import 'dart:io';
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

Uint8List? _stock() {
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
  final file = File('../../app/assets/firmware/n8-gd73-optik.n8p');
  final patch = OptikPatch.parse(file.readAsBytesSync());

  test('Patch-Datei aus der App ist gültig', () {
    expect(patch.format, 1);
    expect(patch.baseSha256Hex, stock106.sha256Hex);
    expect(patch.codeAddress, 0x03085000);
    expect(patch.entries, isNotEmpty);
    // Einträge liegen in der Originalfirmware und überlappen nicht
    for (var i = 0; i < patch.entries.length; i++) {
      final e = patch.entries[i];
      expect(e.address, greaterThanOrEqualTo(appBase));
      expect(e.address + e.bytes.length, lessThanOrEqualTo(appBase + stock106.size));
      if (i > 0) {
        final p = patch.entries[i - 1];
        expect(p.address + p.bytes.length, lessThanOrEqualTo(e.address));
      }
    }
  });

  test('beschädigte Datei wird abgelehnt', () {
    final b = Uint8List.fromList(file.readAsBytesSync());
    b[100] ^= 1;
    expect(() => OptikPatch.parse(b), throwsA(isA<OptikException>()));
    expect(() => OptikPatch.parse(Uint8List(10)), throwsA(isA<OptikException>()));
  });

  test('falsche Grundlage wird abgelehnt', () {
    expect(() => patch.apply(Uint8List(stock106.size)), throwsA(isA<OptikException>()));
  });

  final base = _stock();
  test('auf v1.06 anwenden', () {
    final img = patch.apply(base!);
    expect(img.length, patch.codeAddress - appBase + patch.code.length);
    expect(hasLoaderSignature(img), isTrue);
    // außerhalb der Einträge bleibt v1.06 unverändert, dahinter 0xFF bis zum Code
    final changed = <int>{};
    for (final e in patch.entries) {
      for (var i = 0; i < e.bytes.length; i++) {
        changed.add(e.address - appBase + i);
      }
    }
    var same = true;
    for (var i = 0; i < base.length && same; i++) {
      if (!changed.contains(i)) same = img[i] == base[i];
    }
    expect(same, isTrue);
    expect(img.sublist(base.length, patch.codeAddress - appBase).every((x) => x == 0xFF), isTrue);
    expect(img.sublist(patch.codeAddress - appBase), patch.code);
  }, skip: base == null ? 'GD-73_v1.06.bin nicht vorhanden' : null);
}
