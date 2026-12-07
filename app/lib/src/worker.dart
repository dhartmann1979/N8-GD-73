// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// USB-Arbeit in einem eigenen Isolate: libusb blockiert bei jeder Übertragung, die Oberfläche bleibt so flüssig.

import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';

/// Nachricht aus dem Isolate: Fortschritt, Text fürs Protokoll, Ergebnis oder Fehler.
sealed class WorkerEvent {}

class WProgress extends WorkerEvent {
  final int done, total;
  WProgress(this.done, this.total);
}

class WLog extends WorkerEvent {
  final String text;
  WLog(this.text);
}

class WDone extends WorkerEvent {
  final String? chipId;
  WDone(this.chipId);
}

class WError extends WorkerEvent {
  final String message;
  final bool noDevice;
  WError(this.message, {this.noDevice = false});
}

class _Job {
  final SendPort port;
  final Uint8List? image; // null: nur Chip-ID lesen (mit start: Anwendung starten)
  final bool start;
  _Job(this.port, this.image, this.start);
}

Future<void> _run(_Job j) async {
  final p = j.port;
  UsbTransport? t;
  try {
    t = UsbTransport.find();
    if (t == null) {
      p.send(WError('Kein GD-73 im Update-Modus gefunden.', noDevice: true));
      return;
    }
    final f = Gd73Flasher(t);
    final id = await f.readId();
    p.send(WLog('Chip-ID: $id'));
    final img = j.image;
    if (img != null) {
      await f.enterUpgrade();
      p.send(WLog('Update-Modus bestätigt, schreibe ${img.length} Byte …'));
      var last = -1;
      await f.writeImage(img, debug: (m) => p.send(WLog('USB: $m')), progress: (i, n) {
        final pct = i * 100 ~/ n;
        if (pct != last || i == n) {
          last = pct;
          p.send(WProgress(i, n));
        }
      });
      p.send(WLog('Firmware geschrieben.'));
    }
    if (j.start) {
      final r = await f.runApp();
      p.send(WLog(r.isEmpty
          ? 'Startbefehl 0x33 gesendet, keine Antwort.'
          : 'Startbefehl 0x33 gesendet, Antwort: ${r.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}'));
    }
    await t.close();
    t = null;
    if (j.start) {
      // Zusehen, was am USB passiert (Linux): springt der Bootloader, kommt die Sonde?
      final v = await beobachteUsb(const Duration(seconds: 15),
          onEvent: (at, what) => p.send(WLog('USB nach ${(at.inMilliseconds / 1000).toStringAsFixed(1)} s: $what')));
      if (v != null) p.send(WLog(v.urteil));
    }
    p.send(WDone(id));
  } catch (e) {
    p.send(WError('$e'));
  } finally {
    await t?.close();
  }
}

/// Startet einen USB-Auftrag und liefert seine Ereignisse; der Strom endet mit [WDone] oder [WError].
Stream<WorkerEvent> runUsbJob({Uint8List? image, bool start = false}) {
  final rp = ReceivePort();
  final ctrl = StreamController<WorkerEvent>();
  rp.listen((m) {
    // Isolate.spawn(onError:) schickt [Fehler, Stack] als Liste
    if (m is List) m = WError('${m.isNotEmpty ? m.first : 'Isolate-Fehler'}');
    if (m is WorkerEvent) {
      ctrl.add(m);
      if (m is WDone || m is WError) {
        rp.close();
        ctrl.close();
      }
    }
  });
  Isolate.spawn(_run, _Job(rp.sendPort, image, start), onError: rp.sendPort).catchError((Object e) {
    ctrl.add(WError('$e'));
    rp.close();
    ctrl.close();
    return Isolate.current;
  });
  return ctrl.stream;
}
