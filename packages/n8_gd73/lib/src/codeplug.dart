// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Codeplug der N8-Firmware (docs/spec/codeplug.md): Abbild „N8CP“ mit Grundeinstellungen (N8S1), Kanalliste (N8C1)
// und Kontakten (N8K1). Lesen und Schreiben über USB mit den Befehlen 7–11 der N8-Firmware (gleicher Weg wie die
// Sonde, USB 1209:0001).

import 'dart:convert';
import 'dart:typed_data';

import 'freifunk.dart';
import 'plans.dart';
import 'settings.dart';
import 'sonde.dart';

const int codeplugMax = 24576, codeplugHeader = 32, channelEntry = 36, channelMax = 200;

abstract final class CodeplugCmd {
  static const info = 7, read = 8, write = 9, commit = 10, flashRead = 11;
}

const Map<int, String> codeplugFehler = {
  1: 'Kennung oder Version des Abbilds falsch',
  2: 'Länge oder Abschnitt außerhalb',
  3: 'Prüfsumme des Abbilds falsch',
  4: 'Grundeinstellungen (N8S1) kaputt',
  5: 'Kanalliste (N8C1) kaputt',
  6: 'Kontakte (N8K1) kaputt',
  7: 'Datenflash antwortet nicht oder Größe unbekannt',
  8: 'Im vorgesehenen Bereich des Datenflash liegen fremde Daten – nichts gelöscht, nichts geschrieben',
  9: 'Zurücklesen nach dem Schreiben stimmt nicht',
};

class CodeplugException implements Exception {
  final String message;
  CodeplugException(this.message);
  @override
  String toString() => message;
}

class Codeplug {
  Grundeinstellungen? einstellungen;
  List<Kanal> kanaele;
  Uint8List? kontakte; // N8K1 roh (das CPS bearbeitet ihn noch nicht)
  Codeplug({this.einstellungen, List<Kanal>? kanaele, this.kontakte}) : kanaele = kanaele ?? [];

  Uint8List toImage() {
    if (kanaele.length > channelMax) throw CodeplugException('Höchstens $channelMax Kanäle (${kanaele.length})');
    final parts = <Uint8List?>[einstellungen?.toBlock(), kanaeleBlock(kanaele), kontakte];
    var len = codeplugHeader;
    for (final p in parts) {
      len += p?.length ?? 0;
    }
    if (len > codeplugMax) throw CodeplugException('Codeplug zu groß: $len Byte (höchstens $codeplugMax)');
    final b = Uint8List(len);
    final bd = ByteData.sublistView(b);
    b.setAll(0, ascii.encode('N8CP'));
    b[4] = 1;
    bd.setUint16(6, codeplugHeader, Endian.little);
    bd.setUint32(8, len, Endian.little);
    var o = codeplugHeader;
    for (var i = 0; i < parts.length; i++) {
      final p = parts[i];
      if (p == null || p.isEmpty) continue;
      bd.setUint16(12 + 4 * i, o, Endian.little);
      bd.setUint16(14 + 4 * i, p.length, Endian.little);
      b.setAll(o, p);
      o += p.length;
    }
    bd.setUint16(28, codeplugCrc(b), Endian.little);
    return b;
  }

  factory Codeplug.fromImage(Uint8List b) {
    if (b.length < codeplugHeader || ascii.decode(b.sublist(0, 4), allowInvalid: true) != 'N8CP' || b[4] != 1) {
      throw CodeplugException('Kein N8-Codeplug (Kennung N8CP, Version 1)');
    }
    final bd = ByteData.sublistView(b);
    final len = bd.getUint32(8, Endian.little);
    if (len != b.length) throw CodeplugException('Länge passt nicht ($len statt ${b.length})');
    if (bd.getUint16(28, Endian.little) != codeplugCrc(b)) throw CodeplugException('Prüfsumme des Codeplugs falsch');
    Uint8List? part(int i) {
      final o = bd.getUint16(12 + 4 * i, Endian.little), l = bd.getUint16(14 + 4 * i, Endian.little);
      if (o == 0 && l == 0) return null;
      if (o < codeplugHeader || o + l > len) throw CodeplugException('Abschnitt $i außerhalb');
      return Uint8List.sublistView(b, o, o + l);
    }

    final s = part(0), c = part(1), k = part(2);
    return Codeplug(
      einstellungen: s == null ? null : Grundeinstellungen.fromBlock(Uint8List.fromList(s)),
      kanaele: c == null ? [] : kanaeleAusBlock(c),
      kontakte: k == null ? null : Uint8List.fromList(k),
    );
  }
}

/// CRC-16/CCITT-FALSE über das Abbild, das Prüfsummenfeld (Byte 28/29) zählt als 0.
int codeplugCrc(Uint8List b) {
  final c = Uint8List.fromList(b);
  c[28] = 0;
  c[29] = 0;
  return crc16Ccitt(c);
}

String _ascii(String s, int max) {
  const ersatz = {'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'Ä': 'AE', 'Ö': 'OE', 'Ü': 'UE', 'ß': 'ss'};
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    b.write(ersatz[ch] ?? (r >= 0x20 && r <= 0x7E ? ch : '?'));
  }
  final t = b.toString();
  return t.length > max ? t.substring(0, max) : t;
}

int _ctcssZehntel(String s) {
  final v = double.tryParse(s.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), ''));
  return v == null || v <= 0 ? 0 : (v * 10).round();
}

/// Kanalliste als Block N8C1.
Uint8List kanaeleBlock(List<Kanal> k) {
  final b = Uint8List(8 + channelEntry * k.length + 2);
  final bd = ByteData.sublistView(b);
  b.setAll(0, ascii.encode('N8C1'));
  b[4] = 1;
  bd.setUint16(6, k.length, Endian.little);
  for (var i = 0; i < k.length; i++) {
    final o = 8 + channelEntry * i, c = k[i];
    bd.setUint32(o, c.rxHz, Endian.little);
    bd.setUint32(o + 4, c.txHz, Endian.little);
    final n = ascii.encode(_ascii(c.name, 16));
    b.setAll(o + 8, n);
    b[o + 24] = c.mode == Modulation.dmr ? 1 : 0;
    b[o + 25] = c.farbcode.clamp(0, 15);
    b[o + 26] = c.zeitschlitz.clamp(0, 2);
    bd.setUint16(o + 28, c.leistungMw.clamp(0, 65535), Endian.little);
    bd.setUint16(o + 30, _ctcssZehntel(c.ctcss), Endian.little);
    bd.setUint32(o + 32, c.sprechgruppe, Endian.little);
  }
  bd.setUint16(b.length - 2, crc16Ccitt(b, b.length - 2), Endian.little);
  return b;
}

List<Kanal> kanaeleAusBlock(Uint8List b) {
  if (b.length < 10 || ascii.decode(b.sublist(0, 4), allowInvalid: true) != 'N8C1' || b[4] != 1) {
    throw CodeplugException('Kanalliste: Kennung N8C1 fehlt');
  }
  final bd = ByteData.sublistView(b);
  final n = bd.getUint16(6, Endian.little);
  if (b.length != 8 + channelEntry * n + 2) throw CodeplugException('Kanalliste: Länge passt nicht');
  if (bd.getUint16(b.length - 2, Endian.little) != crc16Ccitt(b, b.length - 2)) {
    throw CodeplugException('Kanalliste: Prüfsumme falsch');
  }
  return [
    for (var i = 0; i < n; i++)
      () {
        final o = 8 + channelEntry * i;
        var e = o + 8;
        while (e < o + 24 && b[e] != 0) {
          e++;
        }
        final ct = bd.getUint16(o + 30, Endian.little);
        return Kanal(ascii.decode(b.sublist(o + 8, e), allowInvalid: true), bd.getUint32(o, Endian.little),
            bd.getUint32(o + 4, Endian.little),
            mode: b[o + 24] & 1 != 0 ? Modulation.dmr : Modulation.fm,
            farbcode: b[o + 25],
            zeitschlitz: b[o + 26],
            leistungMw: bd.getUint16(o + 28, Endian.little) == 0 ? 500 : bd.getUint16(o + 28, Endian.little),
            ctcss: ct == 0 ? '' : (ct / 10).toStringAsFixed(1),
            sprechgruppe: bd.getUint32(o + 32, Endian.little),
            quelle: 'Gerät');
      }(),
  ];
}

/// Zustand des Codeplugs im Gerät (Befehl 7).
class CodeplugInfo {
  final int jedec, flashSize, base, length, source, area, max, lastError;
  CodeplugInfo(this.jedec, this.flashSize, this.base, this.length, this.source, this.area, this.max, this.lastError);
  String get areaText => switch (area) {
        0 => 'eigener Bereich',
        1 => 'Bereich frei',
        2 => 'fremde Daten im Bereich',
        _ => 'Datenflash unbekannt',
      };
  String text() => 'Datenflash ${jedec.toRadixString(16).toUpperCase().padLeft(6, '0')} '
      '(${flashSize ~/ 1024} KB), Codeplug ab 0x${base.toRadixString(16).toUpperCase()}, $areaText, '
      '${source == 1 ? 'gespeicherter' : 'eingebauter'} Codeplug, $length Byte';
}

/// Codeplug-Befehle der N8-Firmware über eine [Sonde]-Verbindung.
class CodeplugLink {
  final Sonde s;
  CodeplugLink(this.s);

  static List<int> _u32(int v) => [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];
  static int _get32(List<int> b, int o) => b[o] | b[o + 1] << 8 | b[o + 2] << 16 | b[o + 3] << 24;

  Future<CodeplugInfo> info() async {
    final r = await s.command(CodeplugCmd.info, const []);
    if (r.length < 24) throw CodeplugException('Die Firmware kennt keine Codeplug-Befehle (ab N8-Firmware 1.7.0)');
    return CodeplugInfo(_get32(r, 0), _get32(r, 4), _get32(r, 8), _get32(r, 12), r[16], r[17], r[18] | r[19] << 8, r[20]);
  }

  Future<Uint8List> readImage({void Function(double)? progress}) async {
    final i = await info();
    if (i.length < codeplugHeader) throw CodeplugException('Kein Codeplug im Gerät');
    final b = BytesBuilder();
    while (b.length < i.length) {
      final n = (i.length - b.length).clamp(1, 56);
      b.add(await s.command(CodeplugCmd.read, [..._u32(b.length), n]));
      progress?.call(b.length / i.length);
    }
    return b.toBytes();
  }

  Future<Codeplug> read({void Function(double)? progress}) async =>
      Codeplug.fromImage(await readImage(progress: progress));

  Future<void> writeImage(Uint8List img, {void Function(double)? progress}) async {
    await info(); // prüft, ob die Firmware die Befehle kennt
    for (var o = 0; o < img.length; o += 48) {
      final n = (img.length - o).clamp(1, 48);
      await s.command(CodeplugCmd.write, [..._u32(o), n, 0, 0, 0, ...img.sublist(o, o + n)]);
      progress?.call(o / img.length);
    }
    final r = await s.command(CodeplugCmd.commit, _u32(img.length), timeoutMs: 15000);
    if (r.isEmpty) throw CodeplugException('Antwort zu kurz');
    if (r[0] != 0) throw CodeplugException('Gerät meldet: ${codeplugFehler[r[0]] ?? 'Fehler ${r[0]}'}');
    progress?.call(1);
  }

  Future<void> write(Codeplug c, {void Function(double)? progress}) => writeImage(c.toImage(), progress: progress);

  /// Datenflash roh lesen (nur lesen, zur Sicherung).
  Future<Uint8List> readFlash(int addr, int count) async {
    final b = BytesBuilder();
    while (b.length < count) {
      final n = (count - b.length).clamp(1, 56);
      b.add(await s.command(CodeplugCmd.flashRead, [..._u32(addr + b.length), n]));
    }
    return b.toBytes();
  }
}
