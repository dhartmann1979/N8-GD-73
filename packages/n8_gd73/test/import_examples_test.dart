// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Die Beispieldateien aus docs/import müssen sich importieren lassen.
import 'dart:io';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

void main() {
  String f(String n) => File('../../docs/import/$n').readAsStringSync();
  test('bandplan-beispiel.csv', () {
    final b = parseBandplan(f('bandplan-beispiel.csv'), fallbackName: 'Beispiel');
    expect(b.segmente.length, 4);
    expect(b.segmente[2].tx, isFalse);
  });
  test('frequenzplan-beispiel.csv', () {
    final p = parseFrequenzplan(f('frequenzplan-beispiel.csv'), fallbackName: 'Beispiel');
    expect(p.kanaele.length, 4);
    expect(p.kanaele[2].txHz, 431075000);
    expect(p.kanaele[3].nurHoeren, isTrue);
  });
  test('frequenzplan-beispiel.json', () {
    final p = parseFrequenzplan(f('frequenzplan-beispiel.json'));
    expect(p.name, 'Wanderung PMR');
    final g = Grundeinstellungen(betriebsart: Betriebsart.freifunk);
    expect(p.kanaele.every((k) => k.pruefen(g).allowed), isTrue);
  });
}
