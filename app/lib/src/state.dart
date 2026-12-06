// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:n8_gd73/n8_gd73.dart';
import 'package:path/path.dart' as p;

import 'worker.dart';

class FirmwareFile {
  final String name;
  final Uint8List bytes;
  final String sha256Hex;
  FirmwareFile(this.name, this.bytes) : sha256Hex = sha256Of(bytes);
  bool get isStock => sha256Hex == stockSha256;
  bool get startsLikeOriginal => startsLikeStock(bytes);
  BaseResult get base => findBase(bytes);
}

class LogLine {
  final DateTime time;
  final String text;
  final bool error;
  LogLine(this.text, {this.error = false}) : time = DateTime.now();
}

class AppState extends ChangeNotifier {
  final String dataDir;
  AppState(this.dataDir) {
    final cached = File(p.join(dataDir, stockName));
    if (cached.existsSync()) {
      final f = FirmwareFile(stockName, cached.readAsBytesSync());
      if (f.isStock) stock = f;
    }
  }

  String? chipId;
  FirmwareFile? firmware;
  FirmwareFile? stock;
  bool busy = false;
  double? progress;
  String status = '';
  final List<LogLine> log = [];

  void say(String t, {bool error = false}) {
    log.add(LogLine(t, error: error));
    if (log.length > 500) log.removeAt(0);
    status = t;
    notifyListeners();
  }

  Future<bool> _job({Uint8List? image, bool start = false}) async {
    busy = true;
    progress = image == null ? null : 0;
    notifyListeners();
    var ok = false;
    try {
      await for (final e in runUsbJob(image: image, start: start)) {
        switch (e) {
          case WProgress(:final done, :final total):
            progress = done / total;
            status = 'Schreibe … ${(progress! * 100).toStringAsFixed(0)} %';
            notifyListeners();
          case WLog(:final text):
            say(text);
          case WDone(:final chipId):
            this.chipId = chipId;
            ok = true;
          case WError(:final message, :final noDevice):
            say(noDevice ? '$message Funkgerät aus, PTT halten und einschalten, dann USB anstecken.' : 'Fehler: $message',
                error: true);
        }
      }
    } finally {
      busy = false;
      notifyListeners();
    }
    return ok;
  }

  Future<bool> readId() => _job();

  Future<bool> flash({bool start = false}) async {
    final f = firmware;
    if (f == null) return false;
    say('Starte Update mit ${f.name} (${f.bytes.length} Byte).');
    final ok = await _job(image: f.bytes, start: start);
    if (ok) say('Fertig. Funkgerät aus- und wieder einschalten.');
    return ok;
  }

  void loadFile(String path) {
    final f = FirmwareFile(p.basename(path), File(path).readAsBytesSync());
    if (f.bytes.isEmpty || f.bytes.length > maxImageSize) {
      say('${f.name}: Größe ${f.bytes.length} Byte passt nicht.', error: true);
      return;
    }
    firmware = f;
    say('Datei geladen: ${f.name}, ${f.bytes.length} Byte${f.isStock ? ' (Originalfirmware v1.05, geprüft)' : ''}.');
  }

  Future<void> fetchStock() async {
    busy = true;
    progress = 0;
    notifyListeners();
    try {
      say('Lade Originalfirmware v1.05 von Radioddity …');
      final fw = await downloadStock(progress: (g, t) {
        progress = t == null || t == 0 ? null : g / t;
        status = 'Download ${g ~/ 1024} KB';
        notifyListeners();
      });
      if (!fw.verified) throw StateError('Prüfsumme weicht ab (${fw.sha256Hex})');
      File(p.join(dataDir, stockName)).writeAsBytesSync(fw.bytes);
      stock = FirmwareFile(stockName, fw.bytes);
      firmware = stock;
      say('Originalfirmware geladen und geprüft (SHA-256 stimmt).');
    } catch (e) {
      say('Download fehlgeschlagen: $e', error: true);
    } finally {
      busy = false;
      progress = null;
      notifyListeners();
    }
  }

  void useStock() {
    if (stock == null) return;
    firmware = stock;
    say('Originalfirmware v1.05 gewählt.');
  }
}
