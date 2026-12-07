// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_gd73/n8_gd73.dart';
import 'package:n8_gd73_app/main.dart';
import 'package:n8_gd73_app/src/db.dart';
import 'package:n8_gd73_app/src/state.dart';

Future<void> _open(WidgetTester t, String group, String item) async {
  await t.tap(find.text(group).first);
  await t.pump();
  await t.tap(find.text(item).first);
  await t.pumpAndSettle();
}

void main() {
  setUp(() {});

  testWidgets('Menübaum zugeklappt, Seiten öffnen sich, Impressum', (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    final dir = Directory.systemTemp.createTempSync('n8gd73');
    await t.pumpWidget(N8App(dataDir: dir.path, state: AppState(dir.path)));
    expect(find.text('GD-73 Flasher'), findsOneWidget);
    expect(find.text('Firmware flashen'), findsNothing);
    await _open(t, 'Firmware', 'Firmware flashen');
    expect(find.text('Datei wählen …'), findsOneWidget);
    await _open(t, 'System', 'Über & Impressum');
    expect(find.textContaining('Dennis Prohl'), findsWidgets);
  });

  testWidgets('Sonde: Seite öffnet sich, Sonde aus der App wählen', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    final dir = Directory.systemTemp.createTempSync('n8gd73');
    final s = AppState(dir.path);
    await t.pumpWidget(N8App(dataDir: dir.path, state: s));
    await _open(t, 'Firmware', 'Sonde: am Gerät messen');
    expect(find.text('1. Sonde aufs Funkgerät'), findsOneWidget);
    expect(find.text('Verbinden'), findsOneWidget);
    await t.runAsync(s.useSonde);
    await t.pumpAndSettle();
    expect(s.firmware?.name, 'n8-gd73-sonde.bin');
    expect(s.firmware!.loaderStarts, isTrue);
    expect(s.firmware!.isSonde, isTrue);
  });

  testWidgets('Betriebsart umschalten: Kopfzeile zeigt AFU / FREI', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    final dir = Directory.systemTemp.createTempSync('n8gd73');
    final s = AppState(dir.path);
    s.kanaeleHinzufuegen(builtinFrequenzplaene().firstWhere((p) => p.id == '70cm-simplex').kanaele, 'Test');
    await t.pumpWidget(N8App(dataDir: dir.path, state: s));
    await _open(t, 'Gerät', 'Betriebsart AFU / Freifunk');
    expect(s.g.betriebsart, Betriebsart.amateurfunk);
    await t.tap(find.text('Freifunk').first);
    await t.pumpAndSettle();
    expect(s.g.betriebsart, Betriebsart.freifunk);
    expect(find.text('FREI'), findsWidgets);
    expect(find.text('Senden gesperrt'), findsOneWidget);
  });

  test('Datei laden und prüfen', () {
    final dir = Directory.systemTemp.createTempSync('n8gd73');
    final f = File('${dir.path}/x.bin')..writeAsBytesSync(List.filled(5000, 1));
    final s = AppState(dir.path)..loadFile(f.path);
    expect(s.firmware!.bytes.length, 5000);
    expect(s.firmware!.isStock, isFalse);
  });

  test('Verschlüsselte Datenbank: Daten bleiben, falsches Passwort scheitert, Datei ohne SQLite-Kopf', () {
    final dir = Directory.systemTemp.createTempSync('n8gd73').path;
    final cfg = DbConfig(newSalt(), true);
    N8Db.saveConfig(dir, cfg);
    final db = N8Db.open(dir, cfg, 'geheim1');
    final s = AppState(dir, db: db, dbConfig: cfg);
    s.setBetriebsart(Betriebsart.freifunk);
    s.aendern((g) => g.rufzeichen = 'DL1ABC');
    s.profilSpeichern('Wandern');
    s.kanaeleHinzufuegen(builtinFrequenzplaene().first.kanaele, 'Test');
    db.close();
    expect(N8Db.encryptedOnDisk(dir), isTrue);
    expect(() => N8Db.open(dir, cfg, 'falsch'), throwsStateError);
    final db2 = N8Db.open(dir, cfg, 'geheim1');
    final s2 = AppState(dir, db: db2, dbConfig: cfg);
    expect(s2.g.betriebsart, Betriebsart.freifunk);
    expect(s2.g.rufzeichen, 'DL1ABC');
    expect(s2.kanaele.length, 16);
    expect(s2.profile.single.name, 'Wandern');
    if (!Platform.isWindows) {
      expect(File(N8Db.configPath(dir)).statSync().modeString(), 'rw-------');
    }
    db2.close();
  });
}
