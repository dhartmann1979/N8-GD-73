// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Ablauf des Firmware-Updates (UsbReadChipID, UsbStepIntoChipMode, UsbWriteFileHeader, UsbWriteFlash).

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'libusb.dart';
import 'protocol.dart';

/// Übertragungsweg zum Funkgerät. [UsbTransport] für echte Geräte, in Tests ein Simulator.
abstract class Transport {
  Future<void> send(List<int> data);
  Future<Uint8List> receive({int timeoutMs = 1000});
  Future<void> close();
}

class UsbTransport implements Transport {
  final UsbDevice _dev;
  UsbTransport._(this._dev);

  /// Sucht das GD-73 im Update-Modus. Null, wenn keins angeschlossen ist.
  static UsbTransport? find({String? libusbPath}) {
    final dev = UsbDevice.open(LibUsb.open(libusbPath), gd73Vid, gd73Pid);
    return dev == null ? null : UsbTransport._(dev);
  }

  @override
  Future<void> send(List<int> data) async => _dev.write(epOut, data);

  @override
  Future<Uint8List> receive({int timeoutMs = 1000}) async => _dev.read(epIn, timeoutMs: timeoutMs);

  @override
  Future<void> close() async => _dev.close();
}

class FlashException implements Exception {
  final String message;
  FlashException(this.message);
  @override
  String toString() => message;
}

typedef Progress = void Function(int done, int total);

class Gd73Flasher {
  final Transport t;
  final Duration pause;
  Gd73Flasher(this.t, {this.pause = const Duration(milliseconds: 30)});

  Future<void> _wait() => pause == Duration.zero ? Future.value() : Future.delayed(pause);

  /// Chip-ID lesen (Befehl 0x32). Antwort ist ASCII und beginnt mit „0x“.
  Future<String> readId({int tries = 5}) async {
    for (var i = 0; i < tries; i++) {
      await _wait();
      await t.send([Cmd.readId]);
      await _wait();
      final r = await t.receive(timeoutMs: 200);
      final z = r.indexOf(0);
      final s = ascii.decode(z < 0 ? r : r.sublist(0, z), allowInvalid: true).trim();
      if (s.toLowerCase().startsWith('0x')) {
        var id = s.toUpperCase();
        if (id.endsWith('0X')) id = id.substring(0, id.length - 2);
        return id;
      }
    }
    throw FlashException('Chip-ID nicht lesbar');
  }

  /// In den Update-Modus wechseln (Befehl 0x31), Antwort „h!C“.
  Future<void> enterUpgrade({int tries = 5}) async {
    for (var i = 0; i < tries; i++) {
      await _wait();
      await t.send([Cmd.upgrade]);
      await _wait();
      final r = await t.receive(timeoutMs: 200);
      if (isMagic(r) && r[2] == Pkt.charC) return;
    }
    throw FlashException('Funkgerät meldet sich nicht zum Update (kein „C“)');
  }

  /// Abbild schreiben. Bricht ab, wenn der bestätigte Paketzähler nicht stimmt.
  Future<void> writeImage(Uint8List image, {Progress? progress, int tries = 5}) async {
    if (image.isEmpty) throw FlashException('Abbild ist leer');
    if (image.length > maxImageSize) {
      throw FlashException('Abbild zu groß (${image.length} > $maxImageSize Byte)');
    }
    final pb = PacketBuilder();
    final steps = plan(image);
    for (var n = 0; n < steps.length; n++) {
      final s = steps[n];
      final pkt = pb.build(s.opt, s.count, s.data);
      var ok = false;
      for (var a = 0; a < tries && !ok; a++) {
        await t.send(pkt);
        final r = await t.receive(timeoutMs: 3000);
        if (!isMagic(r)) continue;
        if (s.opt == Pkt.soh) {
          if (r[2] == Pkt.soh) ok = true;
          if (r[2] == Pkt.cancel) throw FlashException('Funkgerät hat den Dateikopf abgelehnt (CANCEL)');
        } else if (r.length > 3 && r[3] == Pkt.ack) {
          final echo = r.length > 9 ? r[8] | (r[9] << 8) : -1;
          if (echo != s.count) {
            throw FlashException('Paketzähler stimmt nicht: gesendet ${s.count}, bestätigt $echo');
          }
          ok = true;
        } else if (r.length > 3 && r[3] == Pkt.eot) {
          throw FlashException('Funkgerät hat abgebrochen (EOT)');
        }
      }
      if (!ok) throw FlashException('Keine Bestätigung für Paket ${s.count}');
      progress?.call(n + 1, steps.length);
    }
  }

  /// Firmware starten (Befehl 0x33, ungetestet).
  Future<void> runApp() => t.send([Cmd.executeApp]);
}
