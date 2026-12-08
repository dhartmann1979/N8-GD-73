// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Verbindung zur N8-GD-73-Sonde in einem eigenen Isolate: libusb blockiert, die Oberfläche bleibt flüssig. Ein Isolate
// je Sitzung; Befehle gehen hin, Antworten und GPIO-Änderungen kommen zurück.

import 'dart:async';
import 'dart:isolate';

import 'package:n8_gd73/n8_gd73.dart';

sealed class SondeEvent {}

class SReady extends SondeEvent {
  final String info;
  SReady(this.info);
}

class SLines extends SondeEvent {
  final List<String> lines;
  SLines(this.lines);
}

class SGpio extends SondeEvent {
  final String table;
  final List<String> changes;
  SGpio(this.table, this.changes);
}

/// Eine Abtastung des Tasten-Assistenten: Pegel aller Pins ohne und mit jeder Matrix-Spalte.
class SScan extends SondeEvent {
  final Map<int, List<int>> pegel;
  SScan(this.pegel);
}

class SError extends SondeEvent {
  final String message;
  final bool fatal;
  SError(this.message, {this.fatal = false});
}

class SClosed extends SondeEvent {}

String _hex(int v) => '0x${v.toRadixString(16).padLeft(8, '0').toUpperCase()}';

Future<void> _main(SendPort out) async {
  final inbox = ReceivePort();
  final link = UsbSondeLink.find();
  if (link == null) {
    final d = sondeDiagnose();
    out.send(SError('Keine Sonde gefunden (USB 1209:0001). ${d.isEmpty ? 'Sonde schreiben, dann das Funkgerät aus- und ohne PTT einschalten.' : d}',
        fatal: true));
    out.send(SClosed());
    inbox.close();
    return;
  }
  final s = Sonde(link);
  var watching = false, closing = false, scanning = false;
  MatrixAbtaster? abtaster;
  // Befehle der Reihe nach, auch während der GPIO-Beobachtung
  var queue = Future<void>.value();
  Future<void> serial(Future<void> Function() f) => queue = queue.then((_) => f()).catchError((Object e) {
        out.send(SError('$e'));
      });

  try {
    final i = await s.info();
    final f = i.faultText;
    out.send(SReady('${i.text} · USB-Kern ${_hex(i.usbId)}'
        '${i.version >= 3 ? ' · Schritt ${i.stage} (${sondeStages[i.stage] ?? '?'})' : ''}${f.isEmpty ? '' : ' · $f'}'));
    if (i.version >= 5) out.send(SLines((await s.takt()).text().split('\n')));
  } catch (e) {
    out.send(SError('Sonde antwortet nicht: $e', fatal: true));
    await link.close();
    out.send(SClosed());
    inbox.close();
    return;
  }
  out.send(inbox.sendPort);

  inbox.listen((m) {
    if (m is! List || m.isEmpty) return;
    final a = m[0] as String;
    switch (a) {
      case 'read':
        serial(() async {
          final addr = m[1] as int, n = m[2] as int;
          final w = await s.read32(addr, n);
          out.send(SLines([for (var i = 0; i < w.length; i++) '${_hex(addr + 4 * i)}: ${_hex(w[i])}']));
        });
      case 'write':
        serial(() async {
          final addr = m[1] as int;
          final r = await s.write32(addr, m[2] as int, mask: m[3] as int);
          out.send(SLines(['${_hex(addr)}: ${_hex(r.old)} → ${_hex(r.now)}']));
        });
      case 'watch':
        // Jede Abfrage einzeln in die Reihe: Lesen und Schreiben gehen auch während der Beobachtung
        if (watching) return;
        watching = true;
        GpioSnapshot? last;
        void tick() {
          if (!watching || closing) return;
          serial(() async {
            final now = await s.gpio();
            final prev = last;
            if (prev == null) {
              out.send(SGpio(now.table(), const []));
            } else {
              final ch = now.changes(prev);
              if (ch.isNotEmpty) out.send(SGpio(now.table(), ch));
            }
            last = now;
          }).then((_) => Future<void>.delayed(const Duration(milliseconds: 50), tick));
        }
        tick();
      case 'unwatch':
        watching = false;
      case 'scan':
        // Tasten-Assistent: Spalten durchschalten, bis 'unscan'
        if (scanning) return;
        scanning = true;
        final ab = abtaster = MatrixAbtaster(s);
        serial(ab.vorbereiten);
        void scanTick() {
          if (!scanning || closing) return;
          serial(() async {
            final a = await ab.abtasten();
            out.send(SScan(a.pegel));
          }).then((_) => Future<void>.delayed(const Duration(milliseconds: 20), scanTick));
        }
        scanTick();
      case 'unscan':
        scanning = false;
        final ab = abtaster;
        abtaster = null;
        if (ab != null) serial(ab.aufraeumen);
      case 'close':
        watching = false;
        scanning = false;
        closing = true;
        final ab = abtaster;
        abtaster = null;
        serial(() async {
          if (ab != null) await ab.aufraeumen();
          await link.close();
          out.send(SClosed());
          inbox.close();
        });
    }
  });
}

/// Eine Sitzung mit der Sonde. [events] endet mit [SClosed].
class SondeSession {
  final StreamController<SondeEvent> _ctrl = StreamController<SondeEvent>.broadcast();
  final ReceivePort _rp = ReceivePort();
  SendPort? _to;
  Stream<SondeEvent> get events => _ctrl.stream;

  SondeSession._();

  static SondeSession start() {
    final s = SondeSession._();
    s._rp.listen((m) {
      if (m is SendPort) {
        s._to = m;
        return;
      }
      if (m is List) m = SError('${m.isNotEmpty ? m.first : 'Isolate-Fehler'}', fatal: true);
      if (m is SondeEvent) {
        s._ctrl.add(m);
        if (m is SClosed) {
          s._rp.close();
          s._ctrl.close();
        }
      }
    });
    Isolate.spawn(_main, s._rp.sendPort, onError: s._rp.sendPort);
    return s;
  }

  void _send(List<Object> m) => _to?.send(m);
  void read(int addr, int n) => _send(['read', addr, n]);
  void write(int addr, int value, int mask) => _send(['write', addr, value, mask]);
  void watch(bool on) => _send([on ? 'watch' : 'unwatch']);
  void scan(bool on) => _send([on ? 'scan' : 'unscan']);
  void close() => _send(['close']);
}
