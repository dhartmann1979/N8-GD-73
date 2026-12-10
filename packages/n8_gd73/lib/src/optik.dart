// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// N8-Optik für die Originalfirmware (docs/optik.md).
//
// Der Patch (Datei *.n8p, gebaut aus firmware/optik) enthält nur eigenen Code, eigene Daten (N8-Schrift) und die
// Sprungbefehle an den Einsprungstellen. Beim Flashen wendet die App ihn auf die Originalfirmware v1.06 an, die der
// Nutzer selbst geladen hat (Prüfung per SHA-256). Das Ergebnis wird nur geschrieben, nie gespeichert oder
// veröffentlicht: Im Repository und in den Releases steht kein Byte der Originalfirmware.
//
// Aufbau der Patch-Datei (alle Zahlen Little Endian):
//   0  "N8OPTIK1"
//   8  Formatversion (1), Optik-Version (Haupt << 16 | Neben << 8 | Fehler), Codeadresse, Codelänge,
//      Anzahl Einträge, 0, 0
//  36  SHA-256 der Originalfirmware, auf die der Patch passt (32 Byte)
//  68  Einträge: Adresse, Länge, Bytes (auf 4 Byte aufgefüllt)
//      Code (auf 4 Byte aufgefüllt)
//      CRC-32 über alles davor

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:crypto/crypto.dart' show sha256;

import 'protocol.dart';
import 'stock.dart';

class OptikException implements Exception {
  final String message;
  OptikException(this.message);
  @override
  String toString() => message;
}

class OptikPatchEntry {
  final int address;
  final Uint8List bytes;
  OptikPatchEntry(this.address, this.bytes);
}

class OptikPatch {
  final int format, versionCode, codeAddress;
  final Uint8List code;
  final String baseSha256Hex;
  final List<OptikPatchEntry> entries;

  OptikPatch._(this.format, this.versionCode, this.codeAddress, this.code, this.baseSha256Hex, this.entries);

  String get version => '${versionCode >> 16}.${(versionCode >> 8) & 0xFF}.${versionCode & 0xFF}';

  /// Liest und prüft eine Patch-Datei. Wirft [OptikException] bei Fehlern.
  factory OptikPatch.parse(Uint8List b) {
    if (b.length < 72 || ascii.decode(b.sublist(0, 8), allowInvalid: true) != 'N8OPTIK1') {
      throw OptikException('keine N8-Optik-Datei');
    }
    final h = ByteData.sublistView(b);
    if (getCrc32(Uint8List.sublistView(b, 0, b.length - 4)) != h.getUint32(b.length - 4, Endian.little)) {
      throw OptikException('Patch-Datei beschädigt (CRC-32)');
    }
    final format = h.getUint32(8, Endian.little);
    if (format != 1) throw OptikException('Patch-Format $format unbekannt, bitte App aktualisieren');
    final ver = h.getUint32(12, Endian.little);
    final addr = h.getUint32(16, Endian.little), len = h.getUint32(20, Endian.little);
    final n = h.getUint32(24, Endian.little);
    final sha = b.sublist(36, 68).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    var o = 68;
    final entries = <OptikPatchEntry>[];
    for (var i = 0; i < n; i++) {
      if (o + 8 > b.length - 4) throw OptikException('Patch-Datei zu kurz');
      final a = h.getUint32(o, Endian.little), l = h.getUint32(o + 4, Endian.little);
      o += 8;
      if (o + l > b.length - 4) throw OptikException('Patch-Datei zu kurz');
      entries.add(OptikPatchEntry(a, Uint8List.fromList(b.sublist(o, o + l))));
      o += (l + 3) & ~3;
    }
    if (o + len > b.length - 4) throw OptikException('Patch-Datei zu kurz');
    return OptikPatch._(format, ver, addr, Uint8List.fromList(b.sublist(o, o + len)), sha, entries);
  }

  /// Wendet den Patch auf die Originalfirmware an und gibt das fertige Abbild zurück (nur zum Schreiben).
  Uint8List apply(Uint8List base) {
    final sha = sha256.convert(base).toString();
    if (sha != baseSha256Hex) {
      final r = stockReleaseOf(sha);
      throw OptikException(r == null
          ? 'Die Datei ist nicht die Originalfirmware v1.06 (SHA-256 weicht ab)'
          : 'Der Patch passt nur auf v1.06, nicht auf ${r.label}');
    }
    final codeOff = codeAddress - appBase;
    if (codeOff < base.length || codeOff + code.length > maxImageSize) {
      throw OptikException('Code-Adresse ${codeAddress.toRadixString(16)} passt nicht');
    }
    final out = Uint8List(codeOff + code.length)..fillRange(base.length, codeOff, 0xFF);
    out.setRange(0, base.length, base);
    for (final e in entries) {
      final off = e.address - appBase;
      if (off < 0 || off + e.bytes.length > base.length) {
        throw OptikException('Eintrag bei 0x${e.address.toRadixString(16)} liegt außerhalb der Originalfirmware');
      }
      out.setRange(off, off + e.bytes.length, e.bytes);
    }
    out.setRange(codeOff, codeOff + code.length, code);
    return out;
  }
}
