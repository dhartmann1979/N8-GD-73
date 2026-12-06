// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Die Datenbank des N8-GD-73: SQLite, verschlüsselt mit SQLite3MultipleCiphers (ChaCha20-Poly1305), wie beim
// N8-GD-88-CPS. Der Schlüssel kommt aus PBKDF2-HMAC-SHA256 über ein Salz aus dem Einrichtungs-Assistenten und ein
// optionales Passwort. Ohne Passwort ist die Datei trotzdem verschlüsselt; der Schlüssel hängt dann am Salz in der
// Konfigurationsdatei neben der Datenbank.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

const int pbkdf2Rounds = 120000;
const String _pepper = 'N8-GD-73';

Uint8List pbkdf2(List<int> password, List<int> salt, int rounds, int length) {
  final hmac = Hmac(sha256, password);
  final out = BytesBuilder();
  for (var block = 1; out.length < length; block++) {
    var u = hmac.convert([...salt, block >> 24 & 0xFF, block >> 16 & 0xFF, block >> 8 & 0xFF, block & 0xFF]).bytes;
    final t = List<int>.from(u);
    for (var i = 1; i < rounds; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    out.add(t);
  }
  return Uint8List.fromList(out.toBytes().sublist(0, length));
}

String newSalt() {
  final r = Random.secure();
  return base64Encode(List<int>.generate(32, (_) => r.nextInt(256)));
}

class DbConfig {
  String salt;
  bool password; // ein Passwort ist gesetzt (muss beim Start eingegeben werden)
  DbConfig(this.salt, this.password);
  Map<String, dynamic> toJson() => {'salt': salt, 'password': password, 'kdf': 'pbkdf2-sha256', 'rounds': pbkdf2Rounds};
  factory DbConfig.fromJson(Map<String, dynamic> j) => DbConfig(j['salt'], j['password'] == true);
}

class Eintrag {
  final int id;
  final String name;
  final DateTime geaendert;
  final String json;
  Eintrag(this.id, this.name, this.geaendert, this.json);
}

class N8Db {
  final Database db;
  N8Db._(this.db);

  static String configPath(String dir) => p.join(dir, 'n8-gd73.json');
  static String dbPath(String dir) => p.join(dir, 'n8-gd73.db');

  static DbConfig? loadConfig(String dir) {
    final f = File(configPath(dir));
    if (!f.existsSync()) return null;
    return DbConfig.fromJson(jsonDecode(f.readAsStringSync()));
  }

  static void saveConfig(String dir, DbConfig c) {
    Directory(dir).createSync(recursive: true);
    final f = File(configPath(dir))..writeAsStringSync(const JsonEncoder.withIndent('  ').convert(c.toJson()));
    // Rechte prüfen und korrigieren: Salz nur für den Nutzer lesbar
    if (!Platform.isWindows) Process.runSync('chmod', ['600', f.path]);
  }

  static String keyHex(DbConfig c, String password) {
    final key = pbkdf2(utf8.encode(password.isEmpty ? _pepper : '$_pepper:$password'), base64Decode(c.salt), pbkdf2Rounds, 32);
    return key.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Öffnet (oder legt an) die verschlüsselte Datenbank. Falsches Passwort: StateError
  static N8Db open(String dir, DbConfig c, String password) {
    final db = sqlite3.open(dbPath(dir));
    db.execute("PRAGMA cipher = 'chacha20'");
    db.execute("PRAGMA hexkey = '${keyHex(c, password)}'");
    try {
      db.select('SELECT count(*) FROM sqlite_master');
    } catch (_) {
      db.close();
      throw StateError('Die Datenbank lässt sich mit diesem Passwort nicht öffnen.');
    }
    db.execute('''
      CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS profile (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE, geaendert TEXT NOT NULL, json TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS bandplaene (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE, geaendert TEXT NOT NULL, json TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS frequenzplaene (id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE, geaendert TEXT NOT NULL, json TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS log (id INTEGER PRIMARY KEY, at TEXT NOT NULL, text TEXT NOT NULL);
    ''');
    if (!Platform.isWindows) Process.runSync('chmod', ['600', dbPath(dir)]);
    return N8Db._(db);
  }

  /// Ob die Datei verschlüsselt ist (SQLite-Kopf fehlt)
  static bool encryptedOnDisk(String dir) {
    final f = File(dbPath(dir));
    if (!f.existsSync() || f.lengthSync() < 16) return true;
    final raf = f.openSync();
    final head = raf.readSync(16);
    raf.closeSync();
    return String.fromCharCodes(head.take(15)) != 'SQLite format 3';
  }

  /// Passwort ändern (neuer Schlüssel, gleiche Daten)
  void rekey(DbConfig c, String password) => db.execute("PRAGMA hexrekey = '${keyHex(c, password)}'");

  String? setting(String key) {
    final r = db.select('SELECT value FROM settings WHERE key = ?', [key]);
    return r.isEmpty ? null : r.first['value'] as String;
  }

  void setSetting(String key, String value) =>
      db.execute('INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)', [key, value]);

  List<Eintrag> liste(String table) => db
      .select('SELECT id, name, geaendert, json FROM $table ORDER BY name')
      .map((r) => Eintrag(r['id'] as int, r['name'] as String, DateTime.parse(r['geaendert'] as String), r['json'] as String))
      .toList();

  void speichern(String table, String name, String json) => db.execute(
      'INSERT INTO $table (name, geaendert, json) VALUES (?, ?, ?) '
      'ON CONFLICT(name) DO UPDATE SET geaendert = excluded.geaendert, json = excluded.json',
      [name, DateTime.now().toIso8601String(), json]);

  void loeschen(String table, int id) => db.execute('DELETE FROM $table WHERE id = ?', [id]);

  void addLog(String text) {
    db.execute('INSERT INTO log (at, text) VALUES (?, ?)', [DateTime.now().toIso8601String(), text]);
    db.execute('DELETE FROM log WHERE id NOT IN (SELECT id FROM log ORDER BY id DESC LIMIT 500)');
  }

  void close() => db.close();
}
