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

  /// Abbild schreiben, mit demselben Zeitverhalten wie UsbWriteFileHeader/UsbWriteFlash des Herstellers:
  ///
  /// - Dateikopf: Antwort kurz abfragen (bis ~500 leere Lesungen), sonst Kopf erneut senden (höchstens 5-mal).
  /// - Datenpaket: Antwort mit 60 ms Zeitlimit abfragen. Eine Antwort ohne ACK (z. B. ein nachlaufendes „h!C“) wird
  ///   nur gezählt, das Paket **nicht** erneut gesendet. Nur nach je 100 leeren Lesungen (~6 s, das Funkgerät löscht
  ///   dann Flash) geht dasselbe Paket noch einmal raus. Nach 500 leeren oder 100 fremden Antworten: Abbruch.
  /// - Der Paketzähler steigt nur, wenn das Funkgerät ihn bestätigt; die Daten gehen trotzdem weiter (wie das
  ///   Original). Abweichungen meldet [debug].
  Future<void> writeImage(Uint8List image, {Progress? progress, void Function(String)? debug}) async {
    if (image.isEmpty) throw FlashException('Abbild ist leer');
    if (image.length > maxImageSize) {
      throw FlashException('Abbild zu groß (${image.length} > $maxImageSize Byte)');
    }
    String hex(List<int> r) => r.take(12).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    final pb = PacketBuilder();

    // Dateikopf
    final head = pb.build(Pkt.soh, 0, ascii.encode('${image.length}'));
    var headOk = false;
    for (var a = 0; a < 5 && !headOk; a++) {
      await t.send(head);
      var empty = 0;
      while (true) {
        final r = await t.receive(timeoutMs: 5);
        if (r.isEmpty) {
          if (++empty >= 500) break;
          continue;
        }
        if (isMagic(r) && r[2] == Pkt.soh) {
          headOk = true;
        } else if (isMagic(r) && r[2] == Pkt.cancel) {
          throw FlashException('Funkgerät hat den Dateikopf abgelehnt (CANCEL)');
        } else {
          debug?.call('Kopf: unerwartete Antwort ${hex(r)}');
        }
        break;
      }
    }
    if (!headOk) throw FlashException('Funkgerät bestätigt den Dateikopf nicht');

    // Daten
    var total = image.length;
    if (total % chunkSize != 0) total += chunkSize - total % chunkSize;
    final packets = total ~/ chunkSize;
    var count = 1;
    for (var n = 0; n < packets; n++) {
      final off = n * chunkSize;
      final end = off + chunkSize > image.length ? image.length : off + chunkSize;
      final opt = n == packets - 1 ? Pkt.eot : Pkt.stx;
      final pkt = pb.build(opt, count, Uint8List.sublistView(image, off, end));
      await t.send(pkt);
      var tries = 0;
      Uint8List r;
      while (true) {
        r = await t.receive(timeoutMs: 60);
        if (r.isEmpty) {
          if (++tries >= 500) throw FlashException('Keine Bestätigung für Paket $count (Zeitüberschreitung)');
          if (tries % 100 == 0) {
            debug?.call('Paket $count: keine Antwort seit ${tries * 60 ~/ 1000} s, sende erneut');
            await t.send(pkt);
          }
          continue;
        }
        if (isMagic(r) && r.length > 3 && r[3] == Pkt.ack) break;
        if (isMagic(r) && r.length > 3 && r[3] == Pkt.eot) {
          throw FlashException('Funkgerät hat bei Paket $count abgebrochen (EOT)');
        }
        debug?.call('Paket $count: Antwort ohne ACK ${hex(r)}');
        if (++tries >= 100) throw FlashException('Keine Bestätigung für Paket $count');
      }
      final echo = r.length > 9 ? r[8] | (r[9] << 8) : -1;
      if (n == 0) debug?.call('Paket 1 bestätigt: ${hex(r)}');
      if (echo == count) {
        count++;
      } else {
        debug?.call('Paket $count: Funkgerät bestätigt Zähler $echo');
      }
      progress?.call(n + 2, packets + 1);
    }
  }

  /// Firmware starten (Befehl 0x33, ungetestet).
  Future<void> runApp() => t.send([Cmd.executeApp]);
}
