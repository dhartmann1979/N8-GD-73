// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

List<int> pins(Set<int> nullPins) {
  final w = [0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF];
  for (final p in nullPins) {
    w[p ~/ 32] &= ~(1 << (p % 32));
  }
  return w;
}

/// Simuliert eine Matrix: Spalte 39 verbindet mit Zeile 42 (gedrückte Taste), direkte Taste an 43.
Abtastung lage({bool matrix = false, bool direkt = false}) => Abtastung({
      -1: pins({if (direkt) 43}),
      for (final sp in matrixSpalten) sp: pins({sp, if (direkt) 43, if (matrix && sp == 39) 42}),
    });

void main() {
  test('Ruhelage: nichts erkannt', () {
    expect(erkenne(lage(), lage()), isEmpty);
  });
  test('Direkte Taste: Pin ohne Spalte, gedrückt = 0', () {
    final t = erkenne(lage(), lage(direkt: true));
    expect(t, [const Treffer(43, null, true)]);
    expect(t.first.text, 'PTB11 (43) direkt, gedrückt = 0');
  });
  test('Matrix-Taste: nur mit ihrer Spalte', () {
    final t = erkenne(lage(), lage(matrix: true));
    expect(t, [const Treffer(42, 39, true)]);
    expect(t.first.text, 'Matrix: Spalte PTB7 (39) × Zeile PTB10 (42)');
  });
  test('Tabelle zum Kopieren', () {
    final txt = tastenTabelle({'ptt': [const Treffer(43, null, true)], 'menu': []});
    expect(txt, contains('PTT          PTB11 (43) direkt, gedrückt = 0'));
    expect(txt, contains('MENU         – keine Änderung'));
    expect(txt, contains('ESC          – nicht gemessen'));
    expect(gd73Bedienelemente.length, 12);
  });
}
