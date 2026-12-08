// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Selbst-Update der App wie beim N8-Client: neues Paket aus dem GitHub-Release laden, entpacken, nach dem Beenden
// über ein kleines Skript an die Stelle der laufenden App kopieren und neu starten.

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Wo die laufende App liegt und was beim Update ersetzt wird.
class InstallPlace {
  final String os;
  /// Linux/Windows: Ordner mit der ausführbaren Datei; macOS: das .app-Paket
  final String target;
  final String executable;
  const InstallPlace(this.os, this.target, this.executable);

  static InstallPlace current() {
    final exe = Platform.resolvedExecutable;
    if (Platform.isMacOS) {
      // …/N8-GD-73.app/Contents/MacOS/N8-GD-73
      final app = p.dirname(p.dirname(p.dirname(exe)));
      return InstallPlace('macos', app, exe);
    }
    return InstallPlace(Platform.operatingSystem, p.dirname(exe), exe);
  }

  /// Darf die App ihren eigenen Ordner überschreiben? (z. B. nicht unter /opt ohne Rechte)
  bool get writable {
    try {
      final dir = Platform.isMacOS ? p.dirname(target) : target;
      final f = File(p.join(dir, '.n8-update-test'));
      f.writeAsStringSync('x');
      f.deleteSync();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Läuft die App aus einem Entwicklungsbau (flutter run)? Dann kein Selbst-Update.
  bool get isDevBuild {
    final t = target.replaceAll('\\', '/');
    return t.contains('/build/linux/') || t.contains('/build/windows/') || t.contains('/Build/Products/');
  }
}

/// Paket entpacken (Werkzeuge des Systems), Ergebnis: Ordner mit den neuen Dateien bzw. das neue .app-Paket.
Future<String> unpackUpdate(Uint8List archive, String assetName, String workDir) async {
  final dir = Directory(workDir);
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync(recursive: true);
  final file = File(p.join(workDir, assetName))..writeAsBytesSync(archive);
  final out = Directory(p.join(workDir, 'neu'))..createSync();
  ProcessResult r;
  if (assetName.endsWith('.tar.gz')) {
    r = await Process.run('tar', ['-xzf', file.path, '-C', out.path]);
  } else if (Platform.isMacOS) {
    r = await Process.run('ditto', ['-x', '-k', file.path, out.path]);
  } else if (Platform.isWindows) {
    r = await Process.run('tar', ['-xf', file.path, '-C', out.path]); // tar.exe gehört zu Windows 10/11
  } else {
    r = await Process.run('unzip', ['-q', file.path, '-d', out.path]);
  }
  if (r.exitCode != 0) throw StateError('Entpacken fehlgeschlagen: ${r.stderr}');
  // Linux: Inhalt liegt in N8-GD-73-linux-x64/, macOS: N8-GD-73.app, Windows: direkt
  final entries = out.listSync();
  if (Platform.isMacOS) {
    final app = entries.whereType<Directory>().firstWhere((d) => d.path.endsWith('.app'),
        orElse: () => throw StateError('Kein .app im Paket'));
    return app.path;
  }
  if (entries.length == 1 && entries.first is Directory) return entries.first.path;
  return out.path;
}

/// Skript schreiben und losgelöst starten. Es wartet, bis diese App beendet ist, kopiert die neuen Dateien und
/// startet die App neu. Danach muss die App sich selbst beenden (exit).
Future<void> startReplace(InstallPlace place, String newPath, String workDir) async {
  final me = '$pid';
  if (Platform.isWindows) {
    final s = File(p.join(workDir, 'aktualisieren.cmd'));
    s.writeAsStringSync('@echo off\r\n'
        ':warten\r\n'
        'tasklist /FI "PID eq $me" 2>NUL | find "$me" >NUL && (timeout /t 1 /nobreak >NUL & goto warten)\r\n'
        'xcopy /E /Y /Q /I "$newPath\\*" "${place.target}\\" >NUL\r\n'
        'start "" "${place.executable}"\r\n');
    await Process.start('cmd', ['/c', s.path], mode: ProcessStartMode.detached);
    return;
  }
  final s = File(p.join(workDir, 'aktualisieren.sh'));
  final copy = Platform.isMacOS
      // .app tauschen: altes beiseite, neues an seinen Platz, altes weg
      ? 'mv "${place.target}" "${place.target}.alt" && mv "$newPath" "${place.target}" && '
          'rm -r "${place.target}.alt"\n'
          'open "${place.target}"\n'
      : 'cp -a "$newPath"/. "${place.target}"/\n'
          'chmod 755 "${place.executable}"\n'
          'cd "${place.target}" && nohup "${place.executable}" >/dev/null 2>&1 &\n';
  s.writeAsStringSync('#!/bin/sh\n'
      'while kill -0 $me 2>/dev/null; do sleep 0.3; done\n'
      '$copy');
  await Process.run('chmod', ['755', s.path]);
  await Process.start('/bin/sh', [s.path], mode: ProcessStartMode.detached);
}
