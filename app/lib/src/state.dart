// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:n8_gd73/n8_gd73.dart';
import 'package:path/path.dart' as p;

import 'db.dart';
import 'sonde_worker.dart';
import 'worker.dart';

class FirmwareFile {
  final String name;
  final Uint8List bytes;
  final String sha256Hex;
  FirmwareFile(this.name, this.bytes) : sha256Hex = sha256Of(bytes);
  /// Originalfirmware von Radioddity, an der Prüfsumme erkannt. Null bei einer eigenen Datei.
  StockRelease? get stockRelease => stockReleaseOf(sha256Hex);
  bool get isStock => stockRelease != null;
  bool get startsLikeOriginal => startsLikeStock(bytes);
  bool get loaderStarts => hasLoaderSignature(bytes);
  bool get isSonde => !isStock && loaderStarts && bytes.length < 65536 && name.toLowerCase().contains('sonde');
  /// Die eigene N8-GD-73-Firmware aus der App (firmware/n8).
  bool get isN8 => !isStock && loaderStarts && name.toLowerCase().startsWith('n8-gd73') && !isSonde;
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
  final N8Db? db;
  final DbConfig? dbConfig;
  AppState(this.dataDir, {this.db, this.dbConfig}) {
    for (final r in stockReleases) {
      final cached = File(p.join(dataDir, r.fileName));
      if (!cached.existsSync()) continue;
      final f = FirmwareFile(r.fileName, cached.readAsBytesSync());
      if (f.stockRelease == r) stocks[r.version] = f;
    }
    _laden();
  }

  // ───────── CPS-Daten ─────────
  Grundeinstellungen g = Grundeinstellungen();
  List<Kanal> kanaele = [];
  List<Relais> relais = [];
  String relaisQuelle = '';
  String locator = '';
  double radiusKm = 50;

  void _laden() {
    final d = db;
    if (d == null) return;
    try {
      final j = d.setting('grundeinstellungen');
      if (j != null) g = Grundeinstellungen.fromJson((jsonDecode(j) as Map).cast());
      final k = d.setting('kanaele');
      if (k != null) kanaele = [for (final x in jsonDecode(k) as List) Kanal.fromJson(x as Map)];
      locator = d.setting('locator') ?? '';
      radiusKm = double.tryParse(d.setting('radiusKm') ?? '') ?? 50;
    } catch (e) {
      log.add(LogLine('Gespeicherte Daten unlesbar: $e', error: true));
    }
  }

  void _speichern() {
    db?.setSetting('grundeinstellungen', jsonEncode(g.toJson()));
    db?.setSetting('kanaele', jsonEncode([for (final k in kanaele) k.toJson()]));
    db?.setSetting('locator', locator);
    db?.setSetting('radiusKm', '$radiusKm');
  }

  /// Grundeinstellungen ändern und speichern
  void aendern(void Function(Grundeinstellungen g) f) {
    f(g);
    _speichern();
    notifyListeners();
  }

  void setBetriebsart(Betriebsart b) {
    if (g.betriebsart == b) return;
    aendern((g) => g.betriebsart = b);
    say('Betriebsart: ${b.label}.');
  }

  void voreinstellung(Voreinstellung v) {
    g = v.bauen();
    _speichern();
    say('Voreinstellung „${v.titel}“ übernommen.');
  }

  void einstellungenSichern(String path) {
    File(path).writeAsStringSync(g.toFile(name: p.basenameWithoutExtension(path)));
    say('Grundeinstellungen gesichert: $path');
  }

  void einstellungenLaden(String path) {
    final r = Grundeinstellungen.fromFile(File(path).readAsStringSync());
    g = r.settings;
    _speichern();
    say('Grundeinstellungen geladen${r.name.isEmpty ? '' : ' („${r.name}“)'}.');
  }

  void blockExportieren(String path) {
    File(path).writeAsBytesSync(g.toBlock());
    say('Einstellungsblock (128 Byte) geschrieben: $path');
  }

  List<Eintrag> get profile => db?.liste('profile') ?? const [];
  void profilSpeichern(String name) {
    db?.speichern('profile', name, jsonEncode(g.toJson()));
    say('Profil „$name“ gespeichert.');
  }

  void profilLaden(Eintrag e) {
    g = Grundeinstellungen.fromJson((jsonDecode(e.json) as Map).cast());
    _speichern();
    say('Profil „${e.name}“ geladen.');
  }

  void profilLoeschen(Eintrag e) {
    db?.loeschen('profile', e.id);
    say('Profil „${e.name}“ gelöscht.');
  }

  // Kanäle
  int kanaeleHinzufuegen(Iterable<Kanal> neu, String woher) {
    var n = 0;
    for (final k in neu) {
      if (kanaele.any((x) => x.name == k.name && x.rxHz == k.rxHz)) continue;
      kanaele.add(Kanal.fromJson(k.toJson()));
      n++;
    }
    _speichern();
    say('$n Kanäle aus $woher übernommen.');
    return n;
  }

  void kanalLoeschen(int i) {
    final k = kanaele.removeAt(i);
    _speichern();
    say('Kanal „${k.name}“ gelöscht.');
  }

  void kanaeleLeeren() {
    kanaele.clear();
    _speichern();
    say('Kanalliste geleert.');
  }

  void kanalAendern(int i, Kanal k) {
    kanaele[i] = k;
    _speichern();
    notifyListeners();
  }

  void kanaeleExportieren(String path) {
    final plan = Frequenzplan('export', p.basenameWithoutExtension(path), 'Kanalliste aus N8-GD-73', kanaele);
    File(path).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(plan.toJson()));
    say('Kanalliste als Frequenzplan gesichert: $path');
  }

  // Band- und Frequenzpläne
  List<Bandplan> get bandplaene => [
        bandplanN8,
        for (final e in db?.liste('bandplaene') ?? const <Eintrag>[]) parseBandplan(e.json, fallbackName: e.name),
      ];

  List<Frequenzplan> get frequenzplaene => [
        ...builtinFrequenzplaene(),
        for (final e in db?.liste('frequenzplaene') ?? const <Eintrag>[]) parseFrequenzplan(e.json, fallbackName: e.name),
      ];

  void bandplanImportieren(String path) {
    final b = parseBandplan(File(path).readAsStringSync(), fallbackName: p.basenameWithoutExtension(path));
    db?.speichern('bandplaene', b.name, jsonEncode(b.toJson()));
    say('Bandplan „${b.name}“ importiert (${b.segmente.length} Abschnitte).');
  }

  void frequenzplanImportieren(String path) {
    final f = parseFrequenzplan(File(path).readAsStringSync(), fallbackName: p.basenameWithoutExtension(path));
    db?.speichern('frequenzplaene', f.name, jsonEncode(f.toJson()));
    say('Frequenzplan „${f.name}“ importiert (${f.kanaele.length} Kanäle).');
  }

  void planLoeschen(String table, String name) {
    final e = (db?.liste(table) ?? const <Eintrag>[]).where((x) => x.name == name).firstOrNull;
    if (e != null) db?.loeschen(table, e.id);
    say('„$name“ gelöscht.');
  }

  // Relais
  void relaisAusText(String text, String quelle) {
    relais = parseRelaisDatei(text);
    relaisQuelle = quelle;
    say('${relais.length} Relais aus $quelle gelesen.');
  }

  Future<void> relaisLaden(String url, {String? quelle}) async {
    busy = true;
    notifyListeners();
    try {
      final u = Uri.parse(url);
      relaisAusText(await holeText(url),
          quelle ?? (u.host == 'repeatermap.de' && u.queryParameters['q'] != null ? 'repeatermap.de um ${u.queryParameters['q']}' : u.host));
    } catch (e) {
      say('Relaisliste nicht geladen: $e', error: true);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Umkreissuche von repeatermap.de um den eigenen Locator: FM und DMR auf 70 cm (das GD-73 kann nur UHF), Radius
  /// auf die nächste Stufe der Seite (25, 50, 100, 150 km) aufgerundet. Danach filtert die App auf den eingestellten
  /// Umkreis.
  Future<void> repeatermapUmkreis() async {
    final p = locatorToLatLon(locator);
    if (p == null) return;
    final km = repeatermapRadius(radiusKm);
    await relaisLaden(repeatermapUmkreisUrl(p.lat, p.lon, radiusKm: km),
        quelle: 'repeatermap.de, $km km um $locator');
  }

  void umkreis(String loc, double km) {
    locator = loc.trim().toUpperCase();
    radiusKm = km;
    _speichern();
    notifyListeners();
  }

  List<Relais> get relaisGefiltert =>
      filterRelais(relais, device: g.profile, locator: locator, radiusKm: locator.isEmpty ? null : radiusKm);

  String? chipId;
  FirmwareFile? firmware;
  /// Geladene und geprüfte Originalfirmwares, nach Version.
  final Map<String, FirmwareFile> stocks = {};
  bool busy = false;
  double? progress;
  String status = '';
  final List<LogLine> log = [];

  void say(String t, {bool error = false}) {
    log.add(LogLine(t, error: error));
    try {
      db?.addLog(error ? 'FEHLER: $t' : t);
    } catch (_) {}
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

  /// Bootloader: Anwendung starten (Befehl 0x33), dann 15 s zusehen, was am USB passiert (Linux).
  Future<bool> startApp() async {
    say('Sende den Startbefehl 0x33 an den Bootloader …');
    return _job(start: true);
  }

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
    say('Datei geladen: ${f.name}, ${f.bytes.length} Byte${f.isStock ? ' (Originalfirmware ${f.stockRelease!.label}, geprüft)' : ''}.');
  }

  Future<void> fetchStock([StockRelease rel = stockLatest]) async {
    busy = true;
    progress = 0;
    notifyListeners();
    try {
      say('Lade Originalfirmware ${rel.label} von Radioddity …');
      final fw = await downloadStock(
          release: rel,
          progress: (g, t) {
            progress = t == null || t == 0 ? null : g / t;
            status = 'Download ${g ~/ 1024} KB';
            notifyListeners();
          });
      if (!fw.verified) throw StateError('Prüfsumme weicht ab (${fw.sha256Hex})');
      File(p.join(dataDir, rel.fileName)).writeAsBytesSync(fw.bytes);
      final f = FirmwareFile(rel.fileName, fw.bytes);
      stocks[rel.version] = f;
      firmware = f;
      say('Originalfirmware ${rel.label} geladen und geprüft (SHA-256 stimmt).');
    } catch (e) {
      say('Download fehlgeschlagen: $e', error: true);
    } finally {
      busy = false;
      progress = null;
      notifyListeners();
    }
  }

  // ───────── Sonde ─────────
  SondeSession? sonde;
  String? sondeInfo;
  String gpioTabelle = '';
  final List<String> sondeZeilen = [];
  bool gpioLaeuft = false;

  /// Die N8-GD-73-Sonde aus der App laden und zum Schreiben wählen.
  Future<void> useSonde() async {
    try {
      final d = await rootBundle.load('assets/firmware/n8-gd73-sonde.bin');
      firmware = FirmwareFile('n8-gd73-sonde.bin', d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      say('N8-GD-73-Sonde gewählt (${firmware!.bytes.length} Byte).');
    } catch (e) {
      say('Sonde nicht in der App enthalten: $e', error: true);
    }
  }

  /// Die eigene N8-GD-73-Firmware aus der App laden und zum Schreiben wählen.
  Future<void> useN8() async {
    try {
      final d = await rootBundle.load('assets/firmware/n8-gd73.bin');
      firmware = FirmwareFile('n8-gd73.bin', d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      say('N8-GD-73-Firmware gewählt (${firmware!.bytes.length} Byte).');
      notifyListeners();
    } catch (e) {
      say('N8-Firmware nicht in der App enthalten: $e', error: true);
    }
  }

  void _sondeZeile(String z) {
    sondeZeilen.insert(0, z);
    if (sondeZeilen.length > 300) sondeZeilen.removeLast();
  }

  void sondeVerbinden() {
    if (sonde != null) return;
    final s = sonde = SondeSession.start();
    s.events.listen((e) {
      switch (e) {
        case SReady(:final info):
          sondeInfo = info;
          say('Sonde verbunden: $info');
        case SLines(:final lines):
          for (final l in lines) {
            _sondeZeile(l);
          }
        case SGpio(:final table, :final changes):
          gpioTabelle = table;
          final t = DateTime.now().toIso8601String().substring(11, 23);
          for (final c in changes) {
            _sondeZeile('$t  $c');
          }
        case SScan(:final pegel):
          _tastenAbtastung(Abtastung(pegel));
          return; // kein notifyListeners je Abtastung; der Assistent meldet selbst
        case SError(:final message, :final fatal):
          say('Sonde: $message', error: true);
          if (fatal) _sondeZeile('Fehler: $message');
        case SClosed():
          sonde = null;
          sondeInfo = null;
          gpioLaeuft = false;
          tastenLaeuft = false;
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void sondeTrennen() => sonde?.close();
  void sondeLesen(int addr, int n) => sonde?.read(addr, n);
  void sondeSchreiben(int addr, int value, int mask) => sonde?.write(addr, value, mask);
  void gpioBeobachten(bool an) {
    gpioLaeuft = an;
    sonde?.watch(an);
    notifyListeners();
  }

  // ───────── Tasten-Assistent ─────────
  bool tastenLaeuft = false;
  int tastenIndex = 0; // aktuelles Bedienelement in gd73Bedienelemente
  final Map<String, List<Treffer>> tastenZuordnung = {};
  String tastenStatus = 'Noch nicht gestartet.';
  Abtastung? _ruhe, _letzte;
  int _ruheStabil = 0, _trefferStabil = 0;
  List<Treffer> _kandidat = const [];
  bool _wartetLoslassen = false;

  Bedienelement? get tastenAktuell => tastenIndex < gd73Bedienelemente.length ? gd73Bedienelemente[tastenIndex] : null;

  void tastenStarten() {
    if (sonde == null) return;
    if (gpioLaeuft) gpioBeobachten(false);
    tastenLaeuft = true;
    _neueRuhe();
    sonde!.scan(true);
    say('Tasten-Assistent gestartet.');
    notifyListeners();
  }

  void tastenStoppen() {
    tastenLaeuft = false;
    sonde?.scan(false);
    tastenStatus = 'Angehalten.';
    notifyListeners();
  }

  void _neueRuhe() {
    _ruhe = null;
    _ruheStabil = 0;
    _trefferStabil = 0;
    _kandidat = const [];
    _wartetLoslassen = false;
    tastenStatus = 'Ruhelage wird gemessen, bitte nichts drücken …';
  }

  /// Zu einem anderen Bedienelement springen (Klick in der Skizze oder Liste).
  void tastenWaehlen(int i) {
    tastenIndex = i.clamp(0, gd73Bedienelemente.length);
    _neueRuhe();
    notifyListeners();
  }

  void tastenUeberspringen() {
    final e = tastenAktuell;
    if (e != null) tastenZuordnung.putIfAbsent(e.id, () => const []);
    tastenWaehlen(tastenIndex + 1);
  }

  void tastenZuruecksetzen() {
    tastenZuordnung.clear();
    tastenWaehlen(0);
  }

  String get tastenText => tastenTabelle(tastenZuordnung);

  void _tastenAbtastung(Abtastung a) {
    if (!tastenLaeuft) return;
    final e = tastenAktuell;
    final vorher = _letzte;
    _letzte = a;
    if (e == null) return;
    if (_ruhe == null) {
      // Ruhelage: drei gleiche Abtastungen hintereinander
      _ruheStabil = vorher != null && vorher.gleich(a) ? _ruheStabil + 1 : 0;
      if (_ruheStabil >= 3) {
        _ruhe = a;
        tastenStatus = e.stecker ? 'Bereit: ${e.name} einstecken.' : 'Bereit: jetzt „${e.name}“ drücken.';
        notifyListeners();
      }
      return;
    }
    final t = erkenne(_ruhe!, a);
    if (_wartetLoslassen) {
      if (t.isEmpty) {
        tastenWaehlen(tastenIndex + 1); // losgelassen bzw. Stecker gezogen: weiter
      }
      return;
    }
    if (t.isEmpty) {
      _trefferStabil = 0;
      return;
    }
    // Zweimal dasselbe Ergebnis, damit Prellen nicht zählt
    final gleich = t.length == _kandidat.length && t.every(_kandidat.contains);
    _kandidat = t;
    _trefferStabil = gleich ? _trefferStabil + 1 : 0;
    if (_trefferStabil >= 1) {
      tastenZuordnung[e.id] = t;
      _wartetLoslassen = true;
      tastenStatus = '${e.name}: ${t.map((x) => x.text).join('; ')}. ${e.stecker ? 'Jetzt wieder ziehen.' : 'Loslassen.'}';
      say('Tasten-Assistent: ${e.name} → ${t.map((x) => x.text).join('; ')}');
      notifyListeners();
    }
  }

  void useStock([StockRelease rel = stockLatest]) {
    final f = stocks[rel.version];
    if (f == null) return;
    firmware = f;
    say('Originalfirmware ${rel.label} gewählt.');
  }
}
