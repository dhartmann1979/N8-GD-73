// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Tasten-Assistent: findet mit der Sonde heraus, an welchem Pin jede Taste und Buchse des GD-73 hängt.
//
// Direkte Tasten ziehen einen Eingang auf 0 (Pull-up, Taste gegen Masse). Die Fronttasten liest die Originalfirmware
// als Matrix: Sie legt nacheinander eine Spalte (Ausgang) auf 0 und liest die Eingänge. Die Spalten-Pins stammen aus
// der Analyse der Originalfirmware (docs/originalfirmware-analyse.md, Schritt 6): B7, B13, B24, B27. Der Assistent
// macht dasselbe über die Sonde: Spalte für Spalte als Ausgang mit 0, alle Eingänge lesen, dann zurück.

import 'sonde.dart';

/// Wo ein Bedienelement am Gerät sitzt (für die Skizze).
enum Ort { front, links, rechts, oben, unten }

class Bedienelement {
  final String id, name, hinweis;
  final Ort ort;
  final bool stecker; // Buchse statt Taste: einstecken und wieder ziehen
  const Bedienelement(this.id, this.name, this.ort, {this.hinweis = '', this.stecker = false});
}

/// Alle Bedienelemente des GD-73 nach dem Handbuch (Seite 7 und 9), in der Reihenfolge des Assistenten.
const List<Bedienelement> gd73Bedienelemente = [
  Bedienelement('ptt', 'PTT', Ort.links, hinweis: 'große Taste auf der linken Seite'),
  Bedienelement('seite', 'Seitentaste', Ort.links, hinweis: 'kleine Taste links unter der PTT'),
  Bedienelement('lauter', 'Lauter', Ort.rechts, hinweis: 'obere Taste auf der rechten Seite'),
  Bedienelement('leiser', 'Leiser', Ort.rechts, hinweis: 'mittlere Taste auf der rechten Seite'),
  Bedienelement('ein', 'Ein/Aus', Ort.rechts, hinweis: 'untere Taste rechts, nur KURZ drücken (lang schaltet aus)'),
  Bedienelement('menu', 'MENU', Ort.front, hinweis: 'Fronttaste oben links'),
  Bedienelement('auf', 'Pfeil auf', Ort.front, hinweis: 'Fronttaste oben Mitte'),
  Bedienelement('esc', 'ESC', Ort.front, hinweis: 'Fronttaste oben rechts'),
  Bedienelement('p1', 'P1', Ort.front, hinweis: 'Fronttaste unten links'),
  Bedienelement('ab', 'Pfeil ab', Ort.front, hinweis: 'Fronttaste unten Mitte'),
  Bedienelement('p2', 'P2', Ort.front, hinweis: 'Fronttaste unten rechts'),
  Bedienelement('kopfhoerer', 'Kopfhörer', Ort.oben, hinweis: 'Stecker in die Buchse oben stecken und wieder ziehen', stecker: true),
];

/// Spalten der Tastenmatrix (Pin-Index 0–95), aus der Analyse der Originalfirmware.
const List<int> matrixSpalten = [39, 45, 56, 59];

/// Pin-Index als Name, etwa 45 → „PTB13 (45)“.
String pinName(int pin) => 'PT${'ABC'[pin ~/ 32]}${pin % 32} ($pin)';

/// Eine Abtastung: für „keine Spalte“ (Schlüssel -1) und jede Spalte die Pegel aller 96 Pins (3 Wörter A, B, C).
class Abtastung {
  final Map<int, List<int>> pegel;
  const Abtastung(this.pegel);

  bool gleich(Abtastung o) {
    for (final k in pegel.keys) {
      final a = pegel[k]!, b = o.pegel[k];
      if (b == null) return false;
      for (var i = 0; i < 3; i++) {
        if (a[i] != b[i]) return false;
      }
    }
    return true;
  }
}

/// Ergebnis für ein Bedienelement.
class Treffer {
  final int pin; // Eingang, der sich ändert
  final int? spalte; // Matrix-Spalte, null = direkt
  final bool aufNull; // Pegel 1 → 0 (Taste gegen Masse)
  const Treffer(this.pin, this.spalte, this.aufNull);

  String get text => spalte == null
      ? '${pinName(pin)} direkt, ${aufNull ? 'gedrückt = 0' : 'gedrückt = 1'}'
      : 'Matrix: Spalte ${pinName(spalte!)} × Zeile ${pinName(pin)}';

  @override
  bool operator ==(Object other) =>
      other is Treffer && other.pin == pin && other.spalte == spalte && other.aufNull == aufNull;
  @override
  int get hashCode => Object.hash(pin, spalte, aufNull);
}

/// Vergleicht eine Abtastung mit der Ruhelage. Eine direkte Taste ändert ihren Pin schon ohne Spalte; eine
/// Matrix-Taste nur, wenn ihre Spalte auf 0 liegt. Die Spalten-Pins selbst zählen nicht.
List<Treffer> erkenne(Abtastung ruhe, Abtastung jetzt) {
  final direkt = <int, bool>{};
  final r0 = ruhe.pegel[-1], j0 = jetzt.pegel[-1];
  if (r0 != null && j0 != null) {
    for (var pin = 0; pin < 96; pin++) {
      final a = (r0[pin ~/ 32] >> (pin % 32)) & 1, b = (j0[pin ~/ 32] >> (pin % 32)) & 1;
      if (a != b) direkt[pin] = a == 1;
    }
  }
  final out = <Treffer>[for (final e in direkt.entries) Treffer(e.key, null, e.value)];
  for (final sp in ruhe.pegel.keys) {
    if (sp < 0) continue;
    final r = ruhe.pegel[sp]!, j = jetzt.pegel[sp];
    if (j == null) continue;
    for (var pin = 0; pin < 96; pin++) {
      if (pin == sp || matrixSpalten.contains(pin) || direkt.containsKey(pin)) continue;
      final a = (r[pin ~/ 32] >> (pin % 32)) & 1, b = (j[pin ~/ 32] >> (pin % 32)) & 1;
      if (a == 1 && b == 0) out.add(Treffer(pin, sp, true));
    }
  }
  // Eine Matrix-Taste verbindet Zeile und Spalte: Die nicht getriebene Spalte liest dann schon ohne Abtastung den
  // Pegel der Zeile (gemessen am GD-73: B13/B24 gehen auf 1). Gibt es einen Matrix-Treffer, ist diese Änderung an
  // der Spalte nur eine Folge davon und wird nicht als eigene, direkt angeschlossene Taste gemeldet.
  if (out.any((t) => t.spalte != null)) {
    out.removeWhere((t) => t.spalte == null && matrixSpalten.contains(t.pin));
  }
  return out;
}

/// Ergebnis-Tabelle als Text zum Kopieren.
String tastenTabelle(Map<String, List<Treffer>> zuordnung) {
  final b = StringBuffer('GD-73 Tastenbelegung (N8-GD-73 Tasten-Assistent)\n');
  for (final e in gd73Bedienelemente) {
    final t = zuordnung[e.id];
    b.writeln('${e.name.padRight(12)} ${t == null ? '– nicht gemessen' : t.isEmpty ? '– keine Änderung' : t.map((x) => x.text).join('; ')}');
  }
  return b.toString();
}

/// Bank-B-Adressen für die Spalten (alle Spalten liegen in GPIO B).
const int _gpioB = 0x14100000;
int get _spaltenMaske => matrixSpalten.fold(0, (m, p) => m | (1 << (p - 32)));

/// Spalten über die Sonde durchschalten. [vorbereiten] merkt sich DR/DDR und legt die Spalten-Ausgangswerte auf 0,
/// [abtasten] liest alle Konfigurationen, [aufraeumen] stellt DR/DDR wieder her.
class MatrixAbtaster {
  final Sonde s;
  int? _dr, _ddr;
  MatrixAbtaster(this.s);

  Future<void> vorbereiten() async {
    final w = await s.read32(_gpioB, 2);
    _dr = w[0];
    _ddr = w[1];
    await s.write32(_gpioB, 0, mask: _spaltenMaske); // Ausgangswert 0, Richtung bleibt Eingang
    await s.write32(_gpioB + 4, 0, mask: _spaltenMaske);
  }

  Future<List<int>> _pegel() async => [
        for (final base in gpioBanks.values) (await s.read32(base + 0x50))[0],
      ];

  Future<Abtastung> abtasten() async {
    final m = <int, List<int>>{-1: await _pegel()};
    for (final sp in matrixSpalten) {
      final bit = 1 << (sp - 32);
      await s.write32(_gpioB + 4, bit, mask: _spaltenMaske); // nur diese Spalte als Ausgang (0)
      m[sp] = await _pegel();
    }
    await s.write32(_gpioB + 4, 0, mask: _spaltenMaske);
    return Abtastung(m);
  }

  Future<void> aufraeumen() async {
    if (_dr == null || _ddr == null) return;
    await s.write32(_gpioB + 4, _ddr!, mask: _spaltenMaske);
    await s.write32(_gpioB, _dr!, mask: _spaltenMaske);
  }
}
