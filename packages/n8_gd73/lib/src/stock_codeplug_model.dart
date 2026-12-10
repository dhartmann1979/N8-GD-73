// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Inhalt des Codeplugs der Originalfirmware v1.06: Zonen und Kanäle (docs/spec/original-codeplug.md, „Zonen“ und
// „Kanäle“). Erschlossen im Simulator (tools/emu) durch Vorgeben von Testdaten und Nachsehen, was die
// Originalfirmware daraus liest und anzeigt. Nur die bestätigten Felder sind bearbeitbar; alle anderen Bytes eines
// Datensatzes bleiben beim Schreiben unverändert.

import 'dart:convert';
import 'dart:typed_data';

import 'stock_codeplug.dart';

/// Lage im Abbild (Datenflash-Adresse minus [stockCpFlashBase]).
const int stockZoneCountAt = 0x637 - stockCpFlashBase;
const int stockZoneAt = 0x638 - stockCpFlashBase, stockZoneSize = 49, stockZoneMax = 64, stockZoneChannels = 16;
const int stockChannelCountAt = 0x1278 - stockCpFlashBase;
const int stockChannelAt = 0x127A - stockCpFlashBase, stockChannelSize = 70, stockChannelMax = 1024;

/// Namen: 16 Byte UTF-16 (klein zuerst), also höchstens 8 Zeichen, Rest mit 0 aufgefüllt.
const int stockNameBytes = 16, stockNameChars = 8;

String stockNameDecode(Uint8List b, int at) {
  final c = <int>[];
  for (var i = 0; i < stockNameChars; i++) {
    final v = b[at + 2 * i] | b[at + 2 * i + 1] << 8;
    if (v == 0 || v == 0xFFFF) break;
    c.add(v);
  }
  return String.fromCharCodes(c);
}

void stockNameEncode(Uint8List b, int at, String s) {
  final u = s.codeUnits;
  if (u.length > stockNameChars) throw FormatException('Name „$s“ ist länger als $stockNameChars Zeichen');
  for (var i = 0; i < stockNameChars; i++) {
    final v = i < u.length ? u[i] : 0;
    b[at + 2 * i] = v & 0xFF;
    b[at + 2 * i + 1] = v >> 8;
  }
}

/// Ein Kanal (70 Byte). Bestätigt: Name (Byte 0–15), Art (Byte 0x22; mehr als 1 = Kanal leer),
/// Empfangs- und Sendefrequenz in Hz (Byte 0x27 / 0x2B, je 4 Byte, klein zuerst).
class StockChannel {
  final int nr; // 1 …
  final Uint8List raw;
  StockChannel(this.nr, this.raw) : assert(raw.length == stockChannelSize);

  static const int artAt = 0x22, rxAt = 0x27, txAt = 0x2B;

  String get name => stockNameDecode(raw, 0);
  set name(String v) => stockNameEncode(raw, 0, v);
  int get art => raw[artAt];
  set art(int v) => raw[artAt] = v;
  bool get leer => art > 1;
  int get rxHz => _u32(rxAt);
  set rxHz(int v) => _p32(rxAt, v);
  int get txHz => _u32(txAt);
  set txHz(int v) => _p32(txAt, v);

  int _u32(int a) => raw[a] | raw[a + 1] << 8 | raw[a + 2] << 16 | raw[a + 3] << 24;
  void _p32(int a, int v) {
    if (v < 0 || v > 0xFFFFFFFF) throw FormatException('Frequenz $v Hz außerhalb');
    for (var i = 0; i < 4; i++) {
      raw[a + i] = (v >> (8 * i)) & 0xFF;
    }
  }

  Map<String, Object> toJson() => {'nr': nr, 'name': name, 'art': art, 'rxHz': rxHz, 'txHz': txHz};
}

/// Eine Zone (49 Byte): Name (16), Anzahl (1), 16 Kanalnummern (je 2 Byte, klein zuerst, ab 1).
class StockZone {
  final int nr;
  String name;
  List<int> kanaele;
  StockZone(this.nr, this.name, this.kanaele);

  Map<String, Object> toJson() => {'nr': nr, 'name': name, 'kanaele': kanaele};
}

/// Zonen und Kanäle aus einem Codeplug-Abbild lesen und zurückschreiben.
class StockCodeplug {
  final Uint8List img;
  final List<StockZone> zonen;
  final List<StockChannel> kanaele;

  StockCodeplug._(this.img, this.zonen, this.kanaele);

  factory StockCodeplug.parse(Uint8List image) {
    if (image.length != stockCpSize) throw FormatException('Codeplug muss $stockCpSize Byte haben, nicht ${image.length}');
    final img = Uint8List.fromList(image);
    var nz = img[stockZoneCountAt];
    if (nz > stockZoneMax) nz = 0; // gelöscht (0xFF) oder unbekannt
    final zonen = <StockZone>[];
    for (var i = 0; i < nz; i++) {
      final a = stockZoneAt + stockZoneSize * i;
      var n = img[a + 16];
      if (n > stockZoneChannels) n = 0;
      final k = [for (var j = 0; j < n; j++) img[a + 17 + 2 * j] | img[a + 18 + 2 * j] << 8];
      zonen.add(StockZone(i + 1, stockNameDecode(img, a), k));
    }
    var nk = img[stockChannelCountAt] | img[stockChannelCountAt + 1] << 8;
    if (nk > stockChannelMax) nk = 0;
    final kanaele = [
      for (var i = 0; i < nk; i++)
        StockChannel(i + 1, Uint8List.fromList(img.sublist(stockChannelAt + stockChannelSize * i, stockChannelAt + stockChannelSize * (i + 1))))
    ];
    return StockCodeplug._(img, zonen, kanaele);
  }

  /// Neuen Kanal anhängen: Kopie von [vorlage] (sonst vom letzten Kanal; ohne Kanäle alles 0).
  StockChannel kanalNeu({StockChannel? vorlage}) {
    if (kanaele.length >= stockChannelMax) throw const FormatException('Alle 1024 Kanäle belegt');
    final src = vorlage ?? (kanaele.isEmpty ? null : kanaele.last);
    final c = StockChannel(kanaele.length + 1, src == null ? Uint8List(stockChannelSize) : Uint8List.fromList(src.raw));
    if (src == null) c.art = 0;
    kanaele.add(c);
    return c;
  }

  StockZone zoneNeu(String name) {
    if (zonen.length >= stockZoneMax) throw const FormatException('Alle 64 Zonen belegt');
    final z = StockZone(zonen.length + 1, name, []);
    zonen.add(z);
    return z;
  }

  /// Prüfen, bevor geschrieben wird: Liste der Fehler (leer = in Ordnung).
  List<String> pruefen() {
    final f = <String>[];
    for (final z in zonen) {
      if (z.name.length > stockNameChars) f.add('Zone ${z.nr}: Name zu lang');
      if (z.kanaele.length > stockZoneChannels) f.add('Zone ${z.nr}: mehr als $stockZoneChannels Kanäle');
      for (final k in z.kanaele) {
        if (k < 1 || k > kanaele.length) f.add('Zone ${z.nr}: Kanal $k gibt es nicht');
      }
    }
    for (final c in kanaele) {
      if (!c.leer && (c.rxHz < 100000000 || c.rxHz > 1000000000)) f.add('Kanal ${c.nr}: Empfangsfrequenz ${c.rxHz} Hz unplausibel');
    }
    return f;
  }

  /// Abbild mit den Änderungen (alle übrigen Bytes wie gelesen).
  Uint8List toBytes() {
    final f = pruefen();
    if (f.isNotEmpty) throw FormatException(f.join('\n'));
    final out = Uint8List.fromList(img);
    out[stockZoneCountAt] = zonen.length;
    for (var i = 0; i < zonen.length; i++) {
      final a = stockZoneAt + stockZoneSize * i, z = zonen[i];
      stockNameEncode(out, a, z.name);
      out[a + 16] = z.kanaele.length;
      for (var j = 0; j < stockZoneChannels; j++) {
        final v = j < z.kanaele.length ? z.kanaele[j] : 0xFFFF;
        out[a + 17 + 2 * j] = v & 0xFF;
        out[a + 18 + 2 * j] = v >> 8;
      }
    }
    out[stockChannelCountAt] = kanaele.length & 0xFF;
    out[stockChannelCountAt + 1] = kanaele.length >> 8;
    for (var i = 0; i < kanaele.length; i++) {
      out.setRange(stockChannelAt + stockChannelSize * i, stockChannelAt + stockChannelSize * (i + 1), kanaele[i].raw);
    }
    return out;
  }

  String toJsonString() => const JsonEncoder.withIndent(' ').convert({
        'zonen': [for (final z in zonen) z.toJson()],
        'kanaele': [for (final c in kanaele) c.toJson()],
      });
}
