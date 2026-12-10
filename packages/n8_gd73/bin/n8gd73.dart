// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// N8-GD-73 auf der Kommandozeile.
//   n8gd73 id                               Chip-ID lesen (schreibt nichts)
//   n8gd73 write <datei> [--start]          Firmware schreiben (--resend-ms, --gap-ms zum Feinabstimmen)
//   n8gd73 write GD-73_v1.06.bin --optik n8-gd73-optik.n8p
//                                           Originalfirmware mit N8-Optik schreiben (Patch wird nur angewendet)
//   n8gd73 optik <v1.06> <patch> [-o abbild.bin]  Patch prüfen und anwenden, ohne Gerät
//   n8gd73 start [--sekunden 15]            Bootloader: Anwendung starten (0x33) und zusehen, was am USB passiert
//   n8gd73 packets <datei> [-o pakete.bin]  Pakete ohne Gerät bauen
//   n8gd73 fetch [-o stock/] [--version v]  Originalfirmware von Radioddity laden (Standard: neueste)
//   n8gd73 analyze <datei> [--dm32re dir] [-o karte.json]
//   n8gd73 sonde info|lesen <adr> [n]|bytes <adr> [n]|schreiben <adr> <wert> [--maske m]|gpio
//                                           mit der N8-GD-73-Sonde Register lesen und schreiben (firmware/sonde)
//   n8gd73 original info|lesen <datei>|schreiben <datei>|inhalt <datei>
//                                           Codeplug der Originalfirmware v1.06 lesen/schreiben (Gerät normal an)

import 'dart:async';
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
  p.addCommand('start', ArgParser()..addOption('sekunden', help: 'so lange den USB beobachten (Linux)', defaultsTo: '15'));
  p.addCommand('write', ArgParser()..addFlag('start', help: 'danach starten (0x33) und den USB beobachten', negatable: false)
    ..addFlag('force', help: 'auch ohne Startsignatur 2C 11 01 C0 schreiben', negatable: false)
    ..addOption('codec', help: 'DMR-Codec aus dieser Originalfirmware v1.06 anhängen (GD-73_v1.06.bin)')
    ..addOption('optik', help: 'N8-Optik-Patch (*.n8p) auf die Originalfirmware v1.06 anwenden')
    ..addOption('resend-ms', help: 'Paket ohne Bestätigung nach so vielen ms erneut senden', defaultsTo: '10')
    ..addOption('gap-ms', help: 'Pause nach jeder Bestätigung in ms', defaultsTo: '3'));
  p.addCommand('packets', ArgParser()..addOption('out', abbr: 'o'));
  p.addCommand('optik', ArgParser()..addOption('out', abbr: 'o', help: 'gepatchtes Abbild speichern (nur für dich, nie weitergeben)'));
  p.addCommand('fetch', ArgParser()
    ..addOption('out', abbr: 'o', defaultsTo: 'stock')
    ..addOption('version', allowed: [for (final r in stockReleases) r.version], defaultsTo: stockLatest.version));
  p.addCommand('sonde', ArgParser()
    ..addOption('maske', help: 'schreiben: nur diese Bits ändern')
    ..addOption('ms', help: 'gpio: Abstand der Abfragen in ms', defaultsTo: '50')
    ..addFlag('force', help: 'schreiben: auch außerhalb der Peripherie', negatable: false));
  p.addCommand('original');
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
    stdout.writeln('Befehle: id, write <datei>, optik <v1.06> <patch>, start, packets <datei>, fetch, analyze <datei>, sonde …, original info|lesen|schreiben|inhalt\n${p.usage}\n$updateHint');
    return;
  }
  try {
    switch (c.name) {
      case 'id':
        await _withRadio(a['libusb'] as String?, (f) async => stdout.writeln(await f.readId()));
      case 'start':
        await _withRadio(a['libusb'] as String?, (f) async {
          stdout.writeln('Bootloader antwortet, Chip-ID ${await f.readId()}');
          await _start(f);
        });
        await _beobachten(int.parse(c['sekunden'] as String));
      case 'write':
        var img = _readArg(c);
        if (c['optik'] != null) {
          final patch = OptikPatch.parse(File(c['optik'] as String).readAsBytesSync());
          img = patch.apply(img);
          stdout.writeln('N8-Optik ${patch.version} angewendet: ${patch.entries.length} Stellen, ${img.length} Byte.');
        }
        if (c['codec'] != null) {
          img = withCodecSlot(img, File(c['codec'] as String).readAsBytesSync());
          stdout.writeln('Codec aus ${c['codec']} angehängt: ${img.length} Byte.');
        }
        if (!hasLoaderSignature(img) && c['force'] != true) {
          stderr.writeln('Die Datei beginnt nicht mit 2C 11 01 C0. Der Bootloader würde sie nicht starten, das Funkgerät '
              'bliebe im Update-Modus. Mit --force trotzdem schreiben.');
          exit(2);
        }
        final resend = Duration(milliseconds: int.parse(c['resend-ms'] as String));
        final gap = Duration(milliseconds: int.parse(c['gap-ms'] as String));
        await _withRadio(a['libusb'] as String?, resendAfter: resend, packetGap: gap, (f) async {
          stdout.writeln('Chip-ID: ${await f.readId()}');
          await f.enterUpgrade();
          await f.writeImage(img, debug: (m) => stderr.writeln('\n$m'), progress: (i, n) => stdout.write('\r${(i * 100 ~/ n).toString().padLeft(3)} % ($i/$n)'));
          stdout.writeln('\nFertig.');
          if (c['start'] == true) await _start(f);
        });
        if (c['start'] == true) await _beobachten(15);
      case 'packets':
        final img = _readArg(c);
        final pk = buildAllPackets(img);
        stdout.writeln('${img.length} Byte → ${pk.length ~/ packetSize} Pakete');
        if (c['out'] != null) File(c['out'] as String).writeAsBytesSync(pk);
      case 'optik':
        if (c.rest.length != 2) throw const FormatException('optik <GD-73_v1.06.bin> <n8-gd73-optik.n8p>');
        final patch = OptikPatch.parse(File(c.rest[1]).readAsBytesSync());
        final img = patch.apply(File(c.rest[0]).readAsBytesSync());
        stdout.writeln('N8-Optik ${patch.version}: ${patch.entries.length} Stellen, Code ${patch.code.length} Byte '
            'ab 0x${patch.codeAddress.toRadixString(16).toUpperCase()}, Abbild ${img.length} Byte.');
        for (final e in patch.entries) {
          stdout.writeln('  0x${e.address.toRadixString(16).toUpperCase()}  ${e.bytes.length} Byte');
        }
        if (c['out'] != null) File(c['out'] as String).writeAsBytesSync(img);
      case 'fetch':
        final rel = stockReleases.firstWhere((r) => r.version == c['version']);
        final fw = await downloadStock(release: rel, progress: (g, t) => stdout.write('\r${g ~/ 1024} KB${t != null ? ' / ${t ~/ 1024} KB' : ''}'));
        final dir = Directory(c['out'] as String)..createSync(recursive: true);
        final f = File('${dir.path}/${rel.fileName}')..writeAsBytesSync(fw.bytes);
        stdout.writeln('\n${f.path}  ${fw.bytes.length} Byte  ${fw.sha256Hex}  ${fw.verified ? 'OK' : 'ABWEICHEND!'}');
        if (!fw.verified) exit(3);
      case 'sonde':
        await _sonde(a['libusb'] as String?, c);
      case 'original':
        await _original(a['libusb'] as String?, c);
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

Future<void> _start(Gd73Flasher f) async {
  stdout.writeln('Sende 0x33 (Anwendung starten) …');
  final r = await f.runApp();
  stdout.writeln(r.isEmpty
      ? 'Keine Antwort auf 0x33 (erwartet, wenn der Bootloader sofort springt).'
      : 'Antwort auf 0x33: ${r.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
}

// Nach dem Startbefehl zusehen, wer am USB hängt (Linux), und ein Urteil sagen. Ergebnis bitte schicken.
Future<void> _beobachten(int sekunden) async {
  stdout.writeln('Beobachte den USB $sekunden s …');
  final v = await beobachteUsb(Duration(seconds: sekunden),
      onEvent: (at, what) => stdout.writeln('  ${(at.inMilliseconds / 1000).toStringAsFixed(1).padLeft(5)} s  $what'));
  if (v == null) {
    stdout.writeln('USB-Beobachtung gibt es nur unter Linux. Bitte selbst nachsehen, ob „N8-GD-73 Sonde“ erscheint.');
    return;
  }
  stdout.writeln(v.urteil);
  if (v.sondeSeen) stdout.writeln('Weiter mit: n8gd73 sonde info');
}

String _hex(int v) => '0x${v.toRadixString(16).padLeft(8, '0').toUpperCase()}';

Future<void> _original(String? lib, ArgResults c) async {
  final what = c.rest.isEmpty ? 'info' : c.rest[0];
  if (what != 'info' && c.rest.length != 2) {
    throw const FormatException('original info | lesen <datei> | schreiben <datei> | inhalt <datei>');
  }
  if (what == 'inhalt') {
    // ohne Gerät: Zonen und Kanäle einer Codeplug-Datei als JSON
    stdout.writeln(StockCodeplug.parse(File(c.rest[1]).readAsBytesSync()).toJsonString());
    return;
  }
  final link = UsbStockCpLink.find(libusbPath: lib);
  if (link == null) {
    throw const FormatException('Kein GD-73 (1206:0227) gefunden. Gerät normal einschalten (Originalfirmware v1.06) und anstecken.');
  }
  final s = StockCpSession(link);
  void bar(double f) => stdout.write('\r${(f * 100).toStringAsFixed(0).padLeft(3)} %');
  try {
    switch (what) {
      case 'info':
        stdout.writeln(await s.info());
      case 'lesen':
        stdout.writeln(await s.info());
        final img = await s.read(progress: bar);
        File(c.rest[1]).writeAsBytesSync(img);
        stdout.writeln('\nCodeplug ${img.length} Byte → ${c.rest[1]}');
      case 'schreiben':
        final img = File(c.rest[1]).readAsBytesSync();
        await s.write(img, progress: bar);
        stdout.writeln('\nCodeplug geschrieben, das Gerät startet neu.');
      default:
        throw FormatException('original: unbekannt „$what“');
    }
  } finally {
    await link.close();
  }
}

Future<void> _sonde(String? lib, ArgResults c) async {
  final args = c.rest;
  if (args.isEmpty) {
    stderr.writeln('sonde: info, lesen <adr> [n], bytes <adr> [n], schreiben <adr> <wert> [--maske m], gpio');
    exit(64);
  }
  final link = UsbSondeLink.find(libusbPath: lib);
  if (link == null) {
    stderr.writeln('Keine Sonde gefunden (USB ${sondeVid.toRadixString(16)}:${sondePid.toRadixString(16).padLeft(4, '0')}). '
        'Die Sonde mit „n8gd73 write n8-gd73-sonde.bin“ schreiben, dann das Funkgerät aus- und einschalten.');
    final d = sondeDiagnose();
    if (d.isNotEmpty) stderr.writeln(d);
    exit(2);
  }
  final s = Sonde(link);
  try {
    switch (args.first) {
      case 'info':
        final i = await s.info();
        stdout.writeln('${i.text} (Version ${i.versionText})');
        stdout.writeln('USB-Kern ${_hex(i.usbId)}, DSTS ${_hex(i.devStatus)}, Taktfreigaben ${_hex(i.clockGates)}, '
            'USB-Pad ${_hex(i.pad)}');
        if (i.version >= 3) stdout.writeln('Startschritt ${i.stage}: ${sondeStages[i.stage] ?? '?'}. ${i.faultText}');
        if (i.pcgcctlBoot >= 0) stdout.writeln('PCGCCTL beim Start (vom Bootloader): ${_hex(i.pcgcctlBoot)}');
        if (i.version >= 5) stdout.writeln((await s.takt()).text());
      case 'lesen':
        final a = parseZahl(args[1]);
        final n = args.length > 2 ? parseZahl(args[2]) : 1;
        final w = await s.read32(a, n);
        for (var i = 0; i < w.length; i++) {
          stdout.writeln('${_hex(a + 4 * i)}: ${_hex(w[i])}');
        }
      case 'bytes':
        final a = parseZahl(args[1]);
        final n = args.length > 2 ? parseZahl(args[2]) : 64;
        final b = await s.read8(a, n);
        for (var o = 0; o < b.length; o += 16) {
          final z = b.sublist(o, o + 16 > b.length ? b.length : o + 16);
          stdout.writeln('${_hex(a + o)}: ${z.map((x) => x.toRadixString(16).padLeft(2, '0')).join(' ')}');
        }
      case 'schreiben':
        final a = parseZahl(args[1]), v = parseZahl(args[2]);
        if (!schreibenErlaubt(a) && c['force'] != true) {
          stderr.writeln('${_hex(a)} liegt außerhalb der Peripherie (0x11000000–0x1415FFFF). Mit --force trotzdem.');
          exit(2);
        }
        final m = c['maske'] == null ? 0xFFFFFFFF : parseZahl(c['maske'] as String);
        final r = await s.write32(a, v, mask: m);
        stdout.writeln('${_hex(a)}: ${_hex(r.old)} → ${_hex(r.now)}');
      case 'gpio':
        final ms = int.parse(c['ms'] as String);
        var last = await s.gpio();
        stdout.writeln(last.table());
        stdout.writeln('\nTasten drücken, Regler drehen, Kabel stecken: Jede Änderung erscheint hier. Ende mit Strg+C.');
        final sw = Stopwatch()..start();
        while (true) {
          await Future<void>.delayed(Duration(milliseconds: ms));
          final now = await s.gpio();
          for (final l in now.changes(last)) {
            stdout.writeln('${(sw.elapsedMilliseconds / 1000).toStringAsFixed(2).padLeft(8)} s  $l');
          }
          last = now;
        }
      default:
        stderr.writeln('Unbekannt: sonde ${args.first}');
        exit(64);
    }
  } on RangeError {
    stderr.writeln('Zu wenige Angaben für sonde ${args.first}.');
    exit(64);
  } finally {
    await link.close();
  }
}
