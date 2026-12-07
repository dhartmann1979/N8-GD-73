// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// N8-GD-73 auf der Kommandozeile.
//   n8gd73 id                               Chip-ID lesen (schreibt nichts)
//   n8gd73 write <datei> [--start]          Firmware schreiben (--resend-ms, --gap-ms zum Feinabstimmen)
//   n8gd73 packets <datei> [-o pakete.bin]  Pakete ohne Gerät bauen
//   n8gd73 fetch [-o stock/] [--version v]  Originalfirmware von Radioddity laden (Standard: neueste)
//   n8gd73 analyze <datei> [--dm32re dir] [-o karte.json]

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:n8_gd73/n8_gd73.dart';

const updateHint = 'Update-Modus: Funkgerät aus, PTT halten und einschalten (rote LED), dann USB anstecken.';

Future<void> main(List<String> argv) async {
  final p = ArgParser()
    ..addFlag('help', abbr: 'h', negatable: false)
    ..addOption('libusb', help: 'Pfad zur libusb-Bibliothek');
  p.addCommand('id');
  p.addCommand('write', ArgParser()..addFlag('start', help: 'danach starten (0x33, ungetestet)', negatable: false)
    ..addFlag('force', help: 'auch ohne Original-Startcode schreiben', negatable: false)
    ..addOption('resend-ms', help: 'Paket ohne Bestätigung nach so vielen ms erneut senden', defaultsTo: '10')
    ..addOption('gap-ms', help: 'Pause nach jeder Bestätigung in ms', defaultsTo: '3'));
  p.addCommand('packets', ArgParser()..addOption('out', abbr: 'o'));
  p.addCommand('fetch', ArgParser()
    ..addOption('out', abbr: 'o', defaultsTo: 'stock')
    ..addOption('version', allowed: [for (final r in stockReleases) r.version], defaultsTo: stockLatest.version));
  p.addCommand('analyze', ArgParser()
    ..addOption('dm32re', help: 'Pfad zu awkaplan/dm32uv-re')
    ..addOption('out', abbr: 'o'));

  late ArgResults a;
  try {
    a = p.parse(argv);
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exit(64);
  }
  final c = a.command;
  if (a['help'] == true || c == null) {
    stdout.writeln('N8-GD-73 $n8Gd73Version – Flasher und Werkzeuge für das Radioddity GD-73\n');
    stdout.writeln('Befehle: id, write <datei>, packets <datei>, fetch, analyze <datei>\n${p.usage}\n$updateHint');
    return;
  }
  try {
    switch (c.name) {
      case 'id':
        await _withRadio(a['libusb'] as String?, (f) async => stdout.writeln(await f.readId()));
      case 'write':
        final img = _readArg(c);
        if (!startsLikeStock(img) && c['force'] != true) {
          stderr.writeln('Die Datei beginnt nicht wie die Originalfirmware. Mit --force trotzdem schreiben.');
          exit(2);
        }
        final resend = Duration(milliseconds: int.parse(c['resend-ms'] as String));
        final gap = Duration(milliseconds: int.parse(c['gap-ms'] as String));
        await _withRadio(a['libusb'] as String?, resendAfter: resend, packetGap: gap, (f) async {
          stdout.writeln('Chip-ID: ${await f.readId()}');
          await f.enterUpgrade();
          await f.writeImage(img, debug: (m) => stderr.writeln('\n$m'), progress: (i, n) => stdout.write('\r${(i * 100 ~/ n).toString().padLeft(3)} % ($i/$n)'));
          stdout.writeln('\nFertig.');
          if (c['start'] == true) await f.runApp();
        });
      case 'packets':
        final img = _readArg(c);
        final pk = buildAllPackets(img);
        stdout.writeln('${img.length} Byte → ${pk.length ~/ packetSize} Pakete');
        if (c['out'] != null) File(c['out'] as String).writeAsBytesSync(pk);
      case 'fetch':
        final rel = stockReleases.firstWhere((r) => r.version == c['version']);
        final fw = await downloadStock(release: rel, progress: (g, t) => stdout.write('\r${g ~/ 1024} KB${t != null ? ' / ${t ~/ 1024} KB' : ''}'));
        final dir = Directory(c['out'] as String)..createSync(recursive: true);
        final f = File('${dir.path}/${rel.fileName}')..writeAsBytesSync(fw.bytes);
        stdout.writeln('\n${f.path}  ${fw.bytes.length} Byte  ${fw.sha256Hex}  ${fw.verified ? 'OK' : 'ABWEICHEND!'}');
        if (!fw.verified) exit(3);
      case 'analyze':
        final img = _readArg(c);
        final r = findBase(img);
        stdout.writeln('Größe ${img.length} Byte, Ladeadresse 0x${r.base.toRadixString(16).toUpperCase().padLeft(8, '0')}, '
            '${r.pointersInside} von ${r.pointersTotal} Flash-Zeigern im Abbild (${(r.share * 100).toStringAsFixed(1)} %)');
        final re = c['dm32re'] as String?;
        if (re != null) {
          final m = functionMap(img, r.base, File('$re/data/firmware/DM32.00.01.048.bin').readAsBytesSync(),
              File('$re/meta/functions.json').readAsStringSync());
          stdout.writeln('${m.length} DM-32-Funktionen gefunden (${m.where((x) => x.diff == 0).length} exakt)');
          if (c['out'] != null) {
            File(c['out'] as String).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(m.map((x) => x.toJson()).toList()));
          }
        }
    }
  } on Exception catch (e) {
    stderr.writeln('Fehler: $e');
    exit(1);
  }
}

Uint8List _readArg(ArgResults c) {
  if (c.rest.isEmpty) {
    stderr.writeln('Datei fehlt.');
    exit(64);
  }
  return File(c.rest.first).readAsBytesSync();
}

Future<void> _withRadio(String? lib, Future<void> Function(Gd73Flasher) body,
    {Duration resendAfter = const Duration(milliseconds: 10), Duration packetGap = const Duration(milliseconds: 3)}) async {
  final t = UsbTransport.find(libusbPath: lib);
  if (t == null) {
    stderr.writeln('Kein GD-73 im Update-Modus gefunden (USB 1206:0227).\n$updateHint');
    exit(2);
  }
  try {
    await body(Gd73Flasher(t, resendAfter: resendAfter, packetGap: packetGap));
  } finally {
    await t.close();
  }
}
