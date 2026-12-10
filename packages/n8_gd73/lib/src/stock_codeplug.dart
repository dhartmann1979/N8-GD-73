// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Codeplug der Originalfirmware v1.06 lesen und schreiben (docs/spec/original-codeplug.md). Die Originalfirmware
// meldet sich im Normalbetrieb wie der Bootloader als USB 1206:0227 und spricht auf Bulk 0x02 (hin) / 0x81
// (zurück) ein Rahmenprotokoll: 0x68, Art, 0, Befehl, Prüfsumme (2, groß zuerst), Länge (2, klein zuerst), Nutzdaten,
// 0x10. Der Codeplug ist ein zusammenhängender Bereich im Datenflash ab 0x52C, übertragen in 2628 Blöcken zu je
// 53 Byte. Alles hier ist aus der Firmware erschlossen (nur nachgesehen, nichts übernommen).

import 'dart:async';
import 'dart:typed_data';

import 'libusb.dart';

const int stockCpVid = 0x1206, stockCpPid = 0x0227;
const int stockCpEpOut = 0x02, stockCpEpIn = 0x81;

/// Blockgröße, Blockzahl und Lage des Codeplugs im Datenflash.
const int stockCpBlock = 53, stockCpBlocks = 2628, stockCpFlashBase = 0x52C;
const int stockCpSize = stockCpBlock * stockCpBlocks; // 139 284 Byte

/// Befehle im Rahmen (Byte 3) vom Rechner zum Gerät.
abstract final class StockCpCmd {
  /// Im Ruhezustand: Schreiben beginnen, der Rahmen trägt schon Block 0. Danach: Datenblock.
  static const write = 0;

  /// Lesen: nächsten Block nach dem genannten senden.
  static const next = 1;

  /// Lesen beginnen (Gerät antwortet mit Block 0).
  static const read = 2;

  /// Kennung abfragen, setzt außerdem Schreibpuffer und Blockzähler zurück.
  static const info = 4;

  /// Letzten Block nochmal (bei Übertragungsfehler).
  static const again = 0xFF;
}

/// Antwortcodes (Byte 3) vom Gerät.
abstract final class StockCpReply {
  static const data = 0, ack = 1, info = 2, nak = 0xF0, abort = 0xFF;
}

class StockCpException implements Exception {
  final String message;
  StockCpException(this.message);
  @override
  String toString() => message;
}

/// Ein Rahmen des Protokolls.
class StockCpFrame {
  final int kind, code;
  final Uint8List payload;
  StockCpFrame(this.code, List<int> payload, {this.kind = 0x0F}) : payload = Uint8List.fromList(payload);

  /// Prüfsumme wie die Firmware: Einerkomplement-Summe über 16-Bit-Worte (groß zuerst), ungerades Ende als
  /// oberes Byte, Ergebnis invertiert. Über einen ganzen gültigen Rahmen ergibt sie 0.
  static int checksum(List<int> b, [int? n]) {
    n ??= b.length;
    var s = 0;
    var i = 0;
    for (; i + 1 < n; i += 2) {
      s += (b[i] << 8) | b[i + 1];
    }
    if (i < n) s += b[i] << 8;
    while (s >> 16 != 0) {
      s = (s & 0xFFFF) + (s >> 16);
    }
    return ~s & 0xFFFF;
  }

  Uint8List encode() {
    final n = payload.length;
    final b = Uint8List(n + 9);
    b[0] = 0x68;
    b[1] = kind;
    b[2] = 0;
    b[3] = code;
    b[6] = n & 0xFF;
    b[7] = n >> 8;
    b.setAll(8, payload);
    b[8 + n] = 0x10;
    final c = checksum(b);
    b[4] = c >> 8;
    b[5] = c & 0xFF;
    return b;
  }

  /// Null, wenn [b] kein gültiger Rahmen ist (Kopf, Länge, Ende oder Prüfsumme falsch).
  static StockCpFrame? decode(List<int> b) {
    if (b.length < 9 || b[0] != 0x68) return null;
    final n = b[6] | (b[7] << 8);
    if (b.length < n + 9 || b[8 + n] != 0x10) return null;
    if (checksum(b, n + 9) != 0) return null;
    return StockCpFrame(b[3], b.sublist(8, 8 + n), kind: b[1]);
  }

  int get block => payload.length >= 2 ? payload[0] | (payload[1] << 8) : -1;

  @override
  String toString() => 'Rahmen(Art ${kind.toRadixString(16)}, Code ${code.toRadixString(16)}, ${payload.length} B)';
}

/// Übertragungsweg: ein USB-Paket hin, eines zurück. In Tests ein nachgebildetes Gerät.
abstract class StockCpLink {
  Future<void> send(Uint8List data);
  Future<Uint8List> receive({int timeoutMs = 1000});
  Future<void> close();
}

class UsbStockCpLink implements StockCpLink {
  final UsbDevice _dev;
  UsbStockCpLink._(this._dev);

  /// Sucht ein GD-73 im Normalbetrieb (oder im Bootloader, beide 1206:0227). Null, wenn keins angeschlossen ist.
  static UsbStockCpLink? find({String? libusbPath}) {
    final d = UsbDevice.open(LibUsb.open(libusbPath), stockCpVid, stockCpPid);
    return d == null ? null : UsbStockCpLink._(d);
  }

  @override
  Future<void> send(Uint8List data) async => _dev.write(stockCpEpOut, data);
  @override
  Future<Uint8List> receive({int timeoutMs = 1000}) async => _dev.read(stockCpEpIn, max: 64, timeoutMs: timeoutMs);
  @override
  Future<void> close() async => _dev.close();
}

/// Kennung, die das Gerät auf Befehl 4 meldet (16 Byte aus den Grundeinstellungen und ein Typbyte).
class StockCpInfo {
  final Uint8List raw;
  StockCpInfo(this.raw);
  String get text => String.fromCharCodes(raw.take(16).where((c) => c >= 0x20 && c < 0x7F)).trim();
  @override
  String toString() => 'Gerät meldet „$text“ (${raw.length} Byte)';
}

class StockCpSession {
  final StockCpLink link;
  final int retries;
  StockCpSession(this.link, {this.retries = 4});

  Future<StockCpFrame> _exchange(StockCpFrame f, {int timeoutMs = 1500}) async {
    Object? last;
    for (var i = 0; i <= retries; i++) {
      await link.send(f.encode());
      final r = await link.receive(timeoutMs: timeoutMs);
      if (r.isEmpty) {
        last = 'keine Antwort';
        continue;
      }
      final g = StockCpFrame.decode(r);
      if (g == null) {
        last = 'kaputter Rahmen (${r.length} B)';
        continue;
      }
      return g;
    }
    throw StockCpException('Originalfirmware antwortet nicht: $last. Läuft das Gerät normal (nicht im Update-Modus)?');
  }

  /// Kennung abfragen. Setzt im Gerät auch den Schreibpuffer zurück (wie das Hersteller-CPS vor dem Schreiben).
  Future<StockCpInfo> info() async {
    final r = await _exchange(StockCpFrame(StockCpCmd.info, const []));
    if (r.code != StockCpReply.info) throw StockCpException('Unerwartete Antwort auf Kennung: $r');
    return StockCpInfo(r.payload);
  }

  /// Ganzen Codeplug lesen (139 284 Byte, Abbild des Datenflash ab 0x52C).
  Future<Uint8List> read({void Function(double)? progress}) async {
    final img = Uint8List(stockCpSize);
    var want = 0;
    var req = StockCpFrame(StockCpCmd.read, const []);
    while (want < stockCpBlocks) {
      var r = await _exchange(req);
      var tries = 0;
      while (r.code != StockCpReply.data || r.block != want || r.payload.length < 2 + stockCpBlock) {
        if (r.code == StockCpReply.nak || r.code == StockCpReply.abort) {
          throw StockCpException('Gerät bricht das Lesen bei Block $want ab (Code ${r.code})');
        }
        if (++tries > retries) throw StockCpException('Block $want kommt nicht an (zuletzt $r, Block ${r.block})');
        r = await _exchange(StockCpFrame(StockCpCmd.again, const []));
      }
      img.setAll(want * stockCpBlock, r.payload.sublist(2, 2 + stockCpBlock));
      progress?.call((want + 1) / stockCpBlocks);
      req = StockCpFrame(StockCpCmd.next, [want & 0xFF, want >> 8]);
      want++;
    }
    return img;
  }

  /// Ganzen Codeplug schreiben. Das Gerät startet danach neu.
  Future<void> write(Uint8List img, {void Function(double)? progress}) async {
    if (img.length != stockCpSize) throw StockCpException('Codeplug muss $stockCpSize Byte haben, nicht ${img.length}');
    await info(); // Puffer und Blockzähler im Gerät zurücksetzen
    for (var n = 0; n < stockCpBlocks; n++) {
      final f = StockCpFrame(StockCpCmd.write, [n & 0xFF, n >> 8, ...img.sublist(n * stockCpBlock, (n + 1) * stockCpBlock)]);
      final StockCpFrame r;
      try {
        r = await _exchange(f, timeoutMs: 3000); // ein 4-KB-Sektor löschen/schreiben dauert
      } on StockCpException {
        // Nach dem letzten Block schreibt das Gerät den Rest weg und startet neu; geht die letzte Bestätigung
        // dabei verloren, ist das kein Fehler.
        if (n == stockCpBlocks - 1) break;
        rethrow;
      }
      if (r.code != StockCpReply.ack || r.block != n) {
        throw StockCpException('Block $n nicht bestätigt (Antwort $r, Block ${r.block})');
      }
      progress?.call((n + 1) / stockCpBlocks);
    }
  }
}

/// Nachbildung des Geräts für Tests: Zustandsmaschine wie die Originalfirmware (docs/spec/original-codeplug.md).
class SimStockCpDevice implements StockCpLink {
  final Uint8List flash = Uint8List(stockCpSize);
  final _out = <Uint8List>[];
  int _state = 0, _cur = 0, _last = 0xFFFF;
  bool rebooted = false;

  /// Zum Testen von Wiederholungen: jede n-te Antwort geht verloren (0 = nie).
  int dropEvery = 0;
  int _count = 0;

  void _reply(int code, List<int> payload) {
    if (dropEvery > 0 && ++_count % dropEvery == 0) return;
    _out.add(StockCpFrame(code, payload).encode());
  }

  void _sendBlock(int n) =>
      _reply(StockCpReply.data, [n & 0xFF, n >> 8, ...flash.sublist(n * stockCpBlock, (n + 1) * stockCpBlock)]);

  @override
  Future<void> send(Uint8List data) async {
    final f = StockCpFrame.decode(data);
    if (f == null) return;
    if (_state == 0) {
      switch (f.code) {
        case StockCpCmd.read:
          _state = 2;
          _cur = 0;
          _sendBlock(0);
          return;
        case StockCpCmd.info:
          _last = 0xFFFF;
          _reply(StockCpReply.info, [...'GD-73 N8SIM     '.codeUnits, 6]);
          return;
        case StockCpCmd.write:
          _state = 1;
        default:
          return;
      }
    }
    if (_state == 2) {
      if (f.code == StockCpCmd.next) {
        _cur = f.block + 1;
      } else if (f.code != StockCpCmd.again && f.code != StockCpCmd.read) {
        _state = 0;
        return;
      }
      if (_cur >= stockCpBlocks) {
        _state = 0;
        return;
      }
      _sendBlock(_cur);
      if (_cur == stockCpBlocks - 1) _state = 0;
      return;
    }
    if (_state == 1) {
      final n = f.block;
      if (n != _last) {
        _last = n;
        if (n < stockCpBlocks) flash.setAll(n * stockCpBlock, f.payload.sublist(2, 2 + stockCpBlock));
      }
      _reply(StockCpReply.ack, [n & 0xFF, n >> 8]);
      if (n > stockCpBlocks - 2) {
        _state = 0;
        rebooted = true;
      }
    }
  }

  @override
  Future<Uint8List> receive({int timeoutMs = 1000}) async => _out.isEmpty ? Uint8List(0) : _out.removeAt(0);
  @override
  Future<void> close() async {}
}
