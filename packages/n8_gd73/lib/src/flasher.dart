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
  // Höchstens ein USB-Paket (64 Byte) je Lesung: Mit 1024 Byte wartet libusb bei vollen Null-Paketen auf weitere
  // Pakete, und die kurze Bestätigung landet hinten an den Nullen
  Future<Uint8List> receive({int timeoutMs = 1000}) async => _dev.read(epIn, max: packetSize, timeoutMs: timeoutMs);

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

  /// Ohne gültige Antwort: Paket nach [resendAfter] noch einmal senden, nach [giveUpAfter] aufgeben.
  /// [packetGap]: Pause nach jeder Bestätigung, bevor das nächste Paket rausgeht.
  ///
  /// Am GD-73 gemessen (12/2026): Die meisten Pakete sind nach 2–3 ms bestätigt. Rund ein Drittel beantwortet das
  /// Funkgerät nie, solange man nur liest – schickt man dasselbe Paket noch einmal, kommt die Bestätigung sofort,
  /// manchmal erst nach mehreren Wiederholungen. Ein voller Lauf mit 300 ms (v0.3.6) brauchte 49 min für 8240 Pakete,
  /// davon 2571 mit Wiederholung, und die Firmware startete danach normal: Wiederholungen schaden also nicht, das
  /// Funkgerät übernimmt jedes Paket nur einmal. Mit 50 ms (v0.4.0) waren es 428 s, im Mittel drei Wiederholungen je
  /// betroffenes Paket – fast so viele wie mit 300 ms (3,7). Das Funkgerät braucht also offenbar eine Anzahl weiterer
  /// Sendungen, keine Wartezeit. Deshalb wird nach 10 ms nachgeschickt.
  final Duration resendAfter, giveUpAfter, packetGap;
  Gd73Flasher(this.t,
      {this.pause = const Duration(milliseconds: 30),
      this.resendAfter = const Duration(milliseconds: 10),
      this.giveUpAfter = const Duration(seconds: 30),
      this.packetGap = const Duration(milliseconds: 3)});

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
      final r = antwortAus(await t.receive(timeoutMs: 200));
      if (isMagic(r) && r[2] == Pkt.charC) return;
    }
    throw FlashException('Funkgerät meldet sich nicht zum Update (kein „C“)');
  }

  /// Abbild schreiben, mit dem Zeitverhalten von UsbWriteFileHeader/UsbWriteFlash des Herstellers:
  ///
  /// - Dateikopf: Antwort kurz abfragen, sonst Kopf erneut senden (höchstens 5-mal).
  /// - Datenpaket: Antwort mit 60 ms Zeitlimit abfragen. Eine Antwort ohne ACK wird nicht mit einer Wiederholung
  ///   beantwortet. Nullbytes (das Funkgerät meldet sich so, während es eine Flash-Seite schreibt) und leere Lesungen
  ///   zählen als „beschäftigt“: kurz warten, nach [resendAfter] ohne gültige Antwort dasselbe Paket noch einmal,
  ///   nach [giveUpAfter] Abbruch. Andere fremde Antworten: Abbruch nach 100.
  /// - Der Paketzähler steigt nur, wenn das Funkgerät ihn bestätigt; die Daten gehen trotzdem weiter (wie das
  ///   Original). Abweichungen meldet [debug].
  Future<void> writeImage(Uint8List image, {Progress? progress, void Function(String)? debug}) async {
    if (image.isEmpty) throw FlashException('Abbild ist leer');
    if (image.length > maxImageSize) {
      throw FlashException('Abbild zu groß (${image.length} > $maxImageSize Byte)');
    }
    String hex(List<int> r) => r.take(12).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    bool allZero(List<int> r) => r.every((b) => b == 0);
    final pb = PacketBuilder();

    // Dateikopf
    final head = pb.build(Pkt.soh, 0, ascii.encode('${image.length}'));
    var headOk = false;
    for (var a = 0; a < 5 && !headOk; a++) {
      await t.send(head);
      final sw = Stopwatch()..start();
      while (sw.elapsed < const Duration(seconds: 3)) {
        final r = antwortAus(await t.receive(timeoutMs: 20));
        if (r.isEmpty || allZero(r)) continue;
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
    var allResends = 0, slow = 0, waitMs = 0;
    final hist = <int, int>{};
    final total0 = Stopwatch()..start();
    for (var n = 0; n < packets; n++) {
      if (n > 0 && packetGap > Duration.zero) await Future<void>.delayed(packetGap);
      final off = n * chunkSize;
      final end = off + chunkSize > image.length ? image.length : off + chunkSize;
      final opt = n == packets - 1 ? Pkt.eot : Pkt.stx;
      final pkt = pb.build(opt, count, Uint8List.sublistView(image, off, end));
      await t.send(pkt);
      final sw = Stopwatch()..start();
      var lastSend = Duration.zero;
      var foreign = 0, zeros = 0, resends = 0;
      Uint8List r;
      while (true) {
        r = antwortAus(await t.receive(timeoutMs: 60));
        if (isMagic(r) && r.length > 3 && r[3] == Pkt.ack) {
          // Eine späte Bestätigung eines früheren Pakets (nach einer Wiederholung) überspringen
          final e = r.length > 9 ? r[8] | (r[9] << 8) : -1;
          if (e >= 0 && e < count) continue;
          break;
        }
        if (isMagic(r) && r.length > 3 && r[3] == Pkt.eot) {
          throw FlashException('Funkgerät hat bei Paket $count abgebrochen (EOT)');
        }
        if (r.isNotEmpty && !allZero(r)) {
          debug?.call('Paket $count: Antwort ohne ACK ${hex(r)}');
          if (++foreign >= 100) throw FlashException('Keine Bestätigung für Paket $count');
          continue;
        }
        if (r.isNotEmpty) {
          zeros++;
          await Future<void>.delayed(const Duration(milliseconds: 2)); // beschäftigt: nicht im Kreis fragen
        }
        final now = sw.elapsed;
        if (now >= giveUpAfter) {
          throw FlashException('Keine Bestätigung für Paket $count nach ${now.inSeconds} s'
              '${zeros > 0 ? ' ($zeros Null-Antworten)' : ''}');
        }
        if (now - lastSend >= resendAfter) {
          lastSend = now;
          resends++;
          allResends++;
          if (allResends <= 30) {
            debug?.call('Paket $count: ${now.inMilliseconds} ms ohne Bestätigung'
                '${zeros > 0 ? ' ($zeros Null-Antworten)' : ''}, sende erneut');
          }
          await t.send(pkt);
        }
      }
      if (resends > 0) {
        slow++;
        waitMs += sw.elapsedMilliseconds;
        final k = resends >= 5 ? 5 : resends;
        hist[k] = (hist[k] ?? 0) + 1;
      }
      if (resends > 0 && allResends <= 30) {
        debug?.call('Paket $count: bestätigt nach ${sw.elapsedMilliseconds} ms, $resends× wiederholt');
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
    debug?.call('Fertig: $packets Pakete in ${(total0.elapsedMilliseconds / 1000).toStringAsFixed(1)} s, '
        '$slow davon mit Wiederholung ($allResends Wiederholungen)');
    if (slow > 0) {
      final h = [for (final k in hist.keys.toList()..sort()) '${k == 5 ? '5+' : k}×: ${hist[k]}'].join(', ');
      debug?.call('Wiederholungen je Paket: $h; Wartezeit dafür ${(waitMs / 1000).toStringAsFixed(1)} s '
          '(Nachschicken nach ${resendAfter.inMilliseconds} ms, Pause ${packetGap.inMilliseconds} ms)');
    }
  }

  /// Anwendung starten (Befehl 0x33, am Gerät noch ungetestet). Liefert, was das Funkgerät binnen [listenMs]
  /// antwortet (Nullpakete und leere Lesungen weggelassen); meist nichts, weil der Bootloader sofort springt und
  /// USB verschwindet. Ein USB-Fehler beim Lesen heißt dasselbe und wird nicht weitergereicht.
  Future<Uint8List> runApp({int listenMs = 300}) async {
    await t.send([Cmd.executeApp]);
    final b = BytesBuilder();
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < listenMs) {
      try {
        final r = await t.receive(timeoutMs: 50);
        if (r.isNotEmpty && r.any((x) => x != 0)) b.add(r);
      } on Exception {
        break;
      }
    }
    return b.toBytes();
  }
}
