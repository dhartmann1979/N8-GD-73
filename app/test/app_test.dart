// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:n8_gd73_app/main.dart';
import 'package:n8_gd73_app/src/state.dart';

void main() {
  testWidgets('Startet mit Übersicht, Menübaum zugeklappt, Seiten öffnen sich', (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    final dir = Directory.systemTemp.createTempSync('n8gd73');
    final s = AppState(dir.path);
    await t.pumpWidget(N8App(state: s));
    expect(find.text('GD-73 Flasher'), findsOneWidget);
    expect(find.text('Firmware flashen'), findsNothing); // Gruppe zugeklappt
    await t.tap(find.text('Firmware').first);
    await t.pump();
    await t.tap(find.text('Firmware flashen'));
    await t.pump();
    expect(find.text('Datei wählen …'), findsOneWidget);
    await t.tap(find.text('System').first);
    await t.pump();
    await t.tap(find.text('Über & Impressum'));
    await t.pump();
    expect(find.textContaining('Dennis Prohl'), findsWidgets);
  });

  test('Datei laden und prüfen', () {
    final dir = Directory.systemTemp.createTempSync('n8gd73');
    final f = File('${dir.path}/x.bin')..writeAsBytesSync(List.filled(5000, 1));
    final s = AppState(dir.path)..loadFile(f.path);
    expect(s.firmware!.bytes.length, 5000);
    expect(s.firmware!.isStock, isFalse);
    expect(s.firmware!.startsLikeOriginal, isFalse);
  });
}
