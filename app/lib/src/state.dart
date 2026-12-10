// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:n8_gd73/n8_gd73.dart';
import 'package:path/path.dart' as p;

import 'db.dart';
import 'sonde_worker.dart';
import 'updater.dart';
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
  /// Erkannt am Text "N8-GD-73 Firmware" im Abbild (nicht am Dateinamen: umbenannte Dateien bekamen bis 1.3.0 keinen
  /// Codec).
  bool get isN8 => !isStock && loaderStarts && !isSonde && _contains(bytes, _n8Text);
  static final _n8Text = 'N8-GD-73 Firmware '.codeUnits;
  static bool _contains(Uint8List b, List<int> pat) {
    outer:
    for (var i = 0; i + pat.length <= b.length; i++) {
      for (var j = 0; j < pat.length; j++) {
        if (b[i + j] != pat[j]) continue outer;
      }
      return true;
    }
    return false;
  }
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
    _ghFirmwareAusCache();
  }

  // ───────── CPS-Daten ─────────
  Grundeinstellungen g = Grundeinstellungen();
  List<Kanal> kanaele = [];
  List<Kontakt> kontakte = [];
  List<Sprechgruppe> sprechgruppen = standardSprechgruppen();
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
      final kt = d.setting('kontakte');
      if (kt != null) kontakte = [for (final x in jsonDecode(kt) as List) Kontakt.fromJson(x as Map)];
      final sg = d.setting('sprechgruppen');
      if (sg != null) sprechgruppen = [for (final x in jsonDecode(sg) as List) Sprechgruppe.fromJson(x as Map)];
      locator = d.setting('locator') ?? '';
      radiusKm = double.tryParse(d.setting('radiusKm') ?? '') ?? 50;
    } catch (e) {
      log.add(LogLine('Gespeicherte Daten unlesbar: $e', error: true));
    }
  }

  void _speichern() {
    db?.setSetting('grundeinstellungen', jsonEncode(g.toJson()));
    db?.setSetting('kanaele', jsonEncode([for (final k in kanaele) k.toJson()]));
    db?.setSetting('kontakte', jsonEncode([for (final k in kontakte) k.toJson()]));
    db?.setSetting('sprechgruppen', jsonEncode([for (final g in sprechgruppen) g.toJson()]));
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

  // ───────── Codeplug der Originalfirmware v1.06 (USB 1206:0227, docs/spec/original-codeplug.md) ─────────
  Uint8List? originalCp;
  String? originalCpInfo;

  /// Zonen und Kanäle aus [originalCp] zum Bearbeiten (null, wenn kein Codeplug geladen ist)
  StockCodeplug? originalInhalt;

  void _originalSetzen(Uint8List img, String info) {
    originalCp = img;
    originalCpInfo = info;
    try {
      originalInhalt = StockCodeplug.parse(img);
    } on FormatException {
      originalInhalt = null;
    }
  }

  /// Zonen/Kanäle ändern; das Abbild wird erst beim Speichern oder Schreiben daraus erzeugt.
  void originalAendern(void Function(StockCodeplug cp) f) {
    final cp = originalInhalt;
    if (cp == null) return;
    try {
      f(cp);
    } on FormatException catch (e) {
      say(e.message, error: true);
    }
    notifyListeners();
  }

  /// Abbild mit allen Änderungen; wirft bei Fehlern in Zonen/Kanälen.
  Uint8List? get _originalAbbild => originalInhalt?.toBytes() ?? originalCp;

  /// Ordner für automatische Sicherungen: vor jedem Schreiben und nach jedem Lesen eine Datei mit Zeitstempel.
  String get originalSicherungen => p.join(dataDir, 'original-codeplug');

  static Future<T> _mitOriginal<T>(Future<T> Function(StockCpSession s) f) => Isolate.run(() async {
        final link = UsbStockCpLink.find();
        if (link == null) {
          throw StockCpException('GD-73 mit Originalfirmware nicht per USB gefunden (1206:0227). Funkgerät normal '
              'einschalten (ohne PTT) und USB-Kabel stecken.');
        }
        try {
          return await f(StockCpSession(link));
        } finally {
          await link.close();
        }
      });

  String _sichern(Uint8List img, String anlass) {
    final d = Directory(originalSicherungen)..createSync(recursive: true);
    final t = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final f = File(p.join(d.path, 'gd73-original-$t-$anlass.bin'))..writeAsBytesSync(img);
    return f.path;
  }

  Future<void> originalVomGeraet() async {
    if (busy) return;
    _vorUsb();
    busy = true;
    progress = 0;
    notifyListeners();
    try {
      final r = await _mitOriginal((s) async {
        final i = await s.info();
        return (info: i.text, img: await s.read());
      });
      _originalSetzen(r.img, r.info);
      final f = _sichern(r.img, 'gelesen');
      say('Original-Codeplug gelesen (${r.img.length} Byte, Gerät „${r.info}“), gesichert: $f');
    } catch (e) {
      say('Original-Codeplug nicht gelesen: $e', error: true);
    } finally {
      busy = false;
      progress = null;
      notifyListeners();
    }
  }

  Future<void> originalZumGeraet() async {
    if (busy || originalCp == null) return;
    final Uint8List img;
    try {
      img = _originalAbbild!;
    } on FormatException catch (e) {
      say('Original-Codeplug nicht geschrieben: ${e.message}', error: true);
      return;
    }
    _vorUsb();
    busy = true;
    notifyListeners();
    try {
      // Vorher den Stand im Gerät sichern, damit nichts verloren geht
      final alt = await _mitOriginal((s) => s.read());
      final f = _sichern(alt, 'vor-schreiben');
      await _mitOriginal((s) => s.write(img));
      say('Original-Codeplug geschrieben, das Gerät startet neu. Vorheriger Stand gesichert: $f');
    } catch (e) {
      say('Original-Codeplug nicht geschrieben: $e', error: true);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void originalAusDatei(String path) {
    final b = File(path).readAsBytesSync();
    if (b.length != stockCpSize) {
      throw StockCpException('Keine Codeplug-Datei der Originalfirmware: ${b.length} Byte statt $stockCpSize');
    }
    _originalSetzen(b, p.basename(path));
    say('Original-Codeplug aus Datei geladen: ${p.basename(path)}');
    notifyListeners();
  }

  void originalInDatei(String path) {
    if (originalCp == null) return;
    File(path).writeAsBytesSync(_originalAbbild!);
    say('Original-Codeplug gespeichert: $path');
  }

  // ───────── Codeplug mit dem Gerät (N8-Firmware ab 1.7.0, USB 1209:0001) ─────────
  String? codeplugInfo;

  static Future<T> _mitN8<T>(Future<T> Function(CodeplugLink l) f) => Isolate.run(() async {
        final link = UsbSondeLink.find();
        if (link == null) {
          throw CodeplugException('N8-Firmware nicht per USB gefunden (1209:0001). Funkgerät normal einschalten '
              '(ohne PTT) und USB-Kabel stecken. ${sondeDiagnose()}');
        }
        try {
          return await f(CodeplugLink(Sonde(link)));
        } finally {
          await link.close();
        }
      });

  static Future<({String info, Uint8List img})> _lesenN8(CodeplugLink l) async {
    final i = await l.info();
    return (info: i.text(), img: await l.readImage());
  }

  static Future<String> _schreibenN8(Uint8List img) => _mitN8((l) async {
        await l.writeImage(img);
        return (await l.info()).text();
      });

  void _vorUsb() {
    if (sonde != null) {
      sonde!.close(); // Sonden-Sitzung belegt dieselbe USB-Schnittstelle
      sonde = null;
    }
  }

  Future<void> codeplugVomGeraet() async {
    if (busy) return;
    _vorUsb();
    busy = true;
    notifyListeners();
    try {
      final r = await _mitN8(_lesenN8);
      final c = Codeplug.fromImage(r.img);
      if (c.einstellungen != null) g = c.einstellungen!;
      kanaele = c.kanaele;
      if (c.kontakte != null) {
        final k = kontakteAusBlock(c.kontakte!);
        kontakte = k.kontakte;
        sprechgruppen = k.gruppen;
      }
      codeplugInfo = r.info;
      _speichern();
      say('Codeplug vom Gerät geladen: ${kanaele.length} Kanäle${c.einstellungen == null ? '' : ', Grundeinstellungen'}'
          '${c.kontakte == null ? '' : ', Kontakte'} (${r.img.length} Byte).');
    } catch (e) {
      say('Codeplug nicht geladen: $e', error: true);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> codeplugZumGeraet() async {
    if (busy) return;
    final Uint8List img;
    try {
      img = Codeplug(
              einstellungen: g,
              kanaele: kanaele,
              kontakte: kontakteBlock(kontakte, sprechgruppen.isEmpty ? standardSprechgruppen() : sprechgruppen))
          .toImage();
    } catch (e) {
      say('Codeplug nicht geschrieben: $e', error: true);
      return;
    }
    _vorUsb();
    busy = true;
    notifyListeners();
    try {
      final info = await _schreibenN8(img);
      codeplugInfo = info;
      say('Codeplug zum Gerät geschrieben: ${kanaele.length} Kanäle, ${kontakte.length} Kontakte, '
          '${sprechgruppen.length} Sprechgruppen und Grundeinstellungen (${img.length} Byte). '
          'Das Gerät hat ihn sofort übernommen.');
    } catch (e) {
      say('Codeplug nicht geschrieben: $e', error: true);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  // Kontakte und Sprechgruppen
  void kontakteImportieren(String text, String praefixe, {bool ersetzen = false}) {
    final neu = kontakteAusCsv(text, praefixe: praefixe.split(RegExp(r'[ ,;]+')));
    final m = <int, Kontakt>{if (!ersetzen) for (final k in kontakte) k.id: k, for (final k in neu) k.id: k};
    var l = m.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    final zuViel = l.length > kontakteMax;
    if (zuViel) l = l.sublist(0, kontakteMax);
    kontakte = l;
    _speichern();
    say('${neu.length} Kontakte gelesen, jetzt ${kontakte.length}'
        '${zuViel ? ' (auf $kontakteMax gekürzt – Präfix-Filter enger fassen)' : ''}.', error: zuViel);
  }

  void kontaktLoeschen(int i) {
    kontakte.removeAt(i);
    _speichern();
    notifyListeners();
  }

  void kontakteLeeren() {
    kontakte = [];
    _speichern();
    notifyListeners();
  }

  void sprechgruppeSetzen(Sprechgruppe g) {
    sprechgruppen.removeWhere((x) => x.tg == g.tg);
    if (sprechgruppen.length >= sprechgruppenMax) {
      say('Höchstens $sprechgruppenMax Sprechgruppen.', error: true);
      return;
    }
    sprechgruppen.add(g);
    sprechgruppen.sort((a, b) => a.tg.compareTo(b.tg));
    _speichern();
    notifyListeners();
  }

  void sprechgruppeLoeschen(int i) {
    sprechgruppen.removeAt(i);
    _speichern();
    notifyListeners();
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

  /// N8-Optik: Beim Schreiben der Originalfirmware v1.06 den Patch aus der App anwenden (docs/optik.md).
  bool optik = true;
  OptikPatch? optikPatch;

  /// Wird die gewählte Datei mit N8-Optik geschrieben?
  bool get withOptik => optik && firmware?.stockRelease == stock106 && optikPatch != null;

  Future<OptikPatch?> loadOptik() async {
    if (optikPatch != null) return optikPatch;
    try {
      final d = await rootBundle.load('assets/firmware/n8-gd73-optik.n8p');
      optikPatch = OptikPatch.parse(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
    } catch (e) {
      say('N8-Optik nicht in der App enthalten: $e', error: true);
    }
    notifyListeners();
    return optikPatch;
  }

  void setOptik(bool on) {
    optik = on;
    say(on ? 'N8-Optik wird beim Schreiben der v1.06 eingebaut.' : 'v1.06 wird unverändert geschrieben (Originaloptik).');
    notifyListeners();
  }

  /// Originalfirmware v1.06 mit N8-Optik wählen (lädt v1.06 bei Bedarf von Radioddity).
  Future<void> useOptik() async {
    await loadOptik();
    if (stocks[stock106.version] == null) await fetchStock(stock106);
    if (stocks[stock106.version] == null) return;
    optik = true;
    firmware = stocks[stock106.version];
    flashPhase = FlashPhase.idle;
    say('Originalfirmware v1.06 mit N8-Optik ${optikPatch?.version ?? ''} gewählt.');
    notifyListeners();
  }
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

  /// Zustand des letzten Schreibens für das Funkdisplay der Flash-Seite
  FlashPhase flashPhase = FlashPhase.idle;

  Future<bool> flash({bool start = false}) async {
    final f = firmware;
    if (f == null) return false;
    flashPhase = FlashPhase.writing;
    var image = f.bytes;
    if (f.isN8 && stocks[stock106.version] == null) {
      // Spender fehlt: v1.06 von Radioddity laden (Prüfsumme wird geprüft), sonst ginge der Codec verloren
      say('Für den DMR-Codec fehlt die Originalfirmware v1.06 – lade sie jetzt als Spender …');
      await fetchStock(stock106);
      busy = false;
    }
    final donor = stocks[stock106.version];
    if (f.isN8 && donor != null) {
      // DMR-Codec aus der Spenderfirmware v1.06 anhängen (docs/codec.md)
      try {
        image = withCodecSlot(f.bytes, donor.bytes);
        say('Codec aus ${donor.name} angehängt (${image.length - stripCodecSlot(image).length} Byte, geprüft).');
      } catch (e) {
        say('Codec nicht angehängt: $e', error: true);
      }
    } else if (f.isN8) {
      say('Ohne Spender v1.06: Firmware wird ohne DMR-Codec geschrieben (FM geht).');
    }
    if (f.stockRelease == stock106 && optik) {
      final patch = await loadOptik();
      if (patch != null) {
        try {
          image = patch.apply(f.bytes);
          say('N8-Optik ${patch.version} eingebaut (${patch.entries.length} Stellen, ${patch.code.length} Byte eigener Code).');
        } catch (e) {
          say('N8-Optik nicht eingebaut: $e', error: true);
          flashPhase = FlashPhase.error;
          notifyListeners();
          return false;
        }
      }
    }
    say('Starte Update mit ${f.name} (${image.length} Byte).');
    final ok = await _job(image: image, start: start);
    flashPhase = ok ? FlashPhase.done : FlashPhase.error;
    if (ok) say('Fertig. Funkgerät aus- und wieder einschalten.');
    notifyListeners();
    return ok;
  }

  void loadFile(String path) {
    final f = FirmwareFile(p.basename(path), File(path).readAsBytesSync());
    if (f.bytes.isEmpty || f.bytes.length > maxImageSize) {
      say('${f.name}: Größe ${f.bytes.length} Byte passt nicht.', error: true);
      return;
    }
    if (f.isStock) {
      // eigene Originaldatei: im Datenordner merken, v1.06 dient dann als Codec-Spender
      stocks[f.stockRelease!.version] = f;
      try {
        File(p.join(dataDir, f.stockRelease!.fileName)).writeAsBytesSync(f.bytes);
      } catch (_) {}
      if (firmware?.isN8 == true) {
        say('${f.name}: Originalfirmware ${f.stockRelease!.label} erkannt, dient als Codec-Spender. N8-Firmware bleibt gewählt.');
        notifyListeners();
        return;
      }
    }
    firmware = f;
    flashPhase = FlashPhase.idle;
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
      if (firmware?.isN8 == true) {
        // N8-Firmware bleibt gewählt, v1.06 dient als Codec-Spender
        say('Originalfirmware ${rel.label} geladen und geprüft (SHA-256 stimmt), dient als Codec-Spender.');
      } else {
        firmware = f;
        flashPhase = FlashPhase.idle;
        say('Originalfirmware ${rel.label} geladen und geprüft (SHA-256 stimmt).');
      }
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
      flashPhase = FlashPhase.idle;
      say('N8-GD-73-Sonde gewählt (${firmware!.bytes.length} Byte).');
    } catch (e) {
      say('Sonde nicht in der App enthalten: $e', error: true);
    }
  }

  /// Die eigene N8-GD-73-Firmware aus der App laden und zum Schreiben wählen.
  Future<void> useN8() async {
    final gh = ghFirmware;
    if (gh != null && compareVersions(ghFirmwareVersion!, n8Gd73Version) > 0) {
      firmware = gh;
      flashPhase = FlashPhase.idle;
      say('N8-GD-73-Firmware $ghFirmwareVersion von GitHub gewählt (${gh.bytes.length} Byte, Prüfsumme stimmt).');
      notifyListeners();
      return;
    }
    try {
      final d = await rootBundle.load('assets/firmware/n8-gd73.bin');
      firmware = FirmwareFile('n8-gd73.bin', d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      flashPhase = FlashPhase.idle;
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
    flashPhase = FlashPhase.idle;
    say('Originalfirmware ${rel.label} gewählt.');
  }

  // ───────── Aktualisierung über GitHub (wie der N8-Client) ─────────
  //
  // Beim Start fragt die App das neueste Release ab. Firmware: Ist sie neuer als die eingebaute und braucht kein
  // anderes CPS (gleiches CPS-Format), lädt die App sie automatisch und bietet sie unter Firmware flashen an. App: Ist
  // das Release neuer, lädt die App ihr Paket, ersetzt sich nach dem Beenden selbst und startet neu (abschaltbar).

  GithubRelease? latestRelease;
  FirmwareManifest? latestManifest;
  FirmwareFile? ghFirmware;
  String? ghFirmwareVersion;
  String updateStatus = '';
  bool updateBusy = false;
  double? updateProgress;
  DateTime? updateCheckedAt;

  bool get autoUpdate => db?.setting('autoUpdate') != '0';
  set autoUpdate(bool v) {
    db?.setSetting('autoUpdate', v ? '1' : '0');
    notifyListeners();
  }

  bool get autoFirmware => db?.setting('autoFirmware') != '0';
  set autoFirmware(bool v) {
    db?.setSetting('autoFirmware', v ? '1' : '0');
    notifyListeners();
  }

  /// Neuere App-Version auf GitHub?
  bool get appUpdateAvailable => latestRelease != null && compareVersions(latestRelease!.version, n8Gd73Version) > 0;
  /// Neueste Firmware braucht ein neueres CPS (erst die App aktualisieren)
  bool get firmwareNeedsNewCps => latestManifest != null && latestManifest!.cpsFormat > cpsFormat;
  /// Bezeichnung der N8-Firmware, die "N8-Firmware" wählen würde
  String get n8FirmwareVersion =>
      ghFirmwareVersion != null && compareVersions(ghFirmwareVersion!, n8Gd73Version) > 0 ? ghFirmwareVersion! : n8Gd73Version;

  String get _ghDir => p.join(dataDir, 'github');

  void _ghFirmwareAusCache() {
    try {
      final d = Directory(_ghDir);
      if (!d.existsSync()) return;
      String? best;
      for (final f in d.listSync().whereType<File>()) {
        final m = RegExp(r'n8-gd73-(\d+\.\d+\.\d+)\.bin$').firstMatch(p.basename(f.path));
        if (m == null) continue;
        if (best == null || compareVersions(m.group(1)!, best) > 0) best = m.group(1);
      }
      if (best == null || compareVersions(best, n8Gd73Version) <= 0) return;
      final bytes = File(p.join(_ghDir, 'n8-gd73-$best.bin')).readAsBytesSync();
      final sum = File(p.join(_ghDir, 'n8-gd73-$best.sha256'));
      final f = FirmwareFile('n8-gd73-$best.bin', bytes);
      if (sum.existsSync() && sum.readAsStringSync().trim() != f.sha256Hex) return;
      if (!f.loaderStarts) return;
      ghFirmware = f;
      ghFirmwareVersion = best;
    } catch (_) {}
  }

  /// Beim Start (und per Knopf): neuestes Release abfragen, Firmware und ggf. App laden.
  Future<void> checkUpdates({bool manual = false}) async {
    if (updateBusy) return;
    if (Platform.environment['N8_NO_UPDATE'] == '1' && !manual) return;
    updateBusy = true;
    updateStatus = 'Frage GitHub nach der neuesten Version …';
    notifyListeners();
    final c = UpdateClient();
    try {
      final rel = latestRelease = await c.latest();
      updateCheckedAt = DateTime.now();
      final man = latestManifest = await c.firmwareManifest(rel);
      // Firmware
      if (man != null && man.cpsFormat <= cpsFormat && compareVersions(man.version, n8FirmwareVersion) > 0 &&
          (autoFirmware || manual)) {
        updateStatus = 'Lade N8-Firmware ${man.version} …';
        notifyListeners();
        final bytes = await c.firmware(rel, man, progress: (g, t) {
          updateProgress = t == 0 ? null : g / t;
          notifyListeners();
        });
        final f = FirmwareFile('n8-gd73-${man.version}.bin', bytes);
        if (!f.loaderStarts) throw StateError('Firmware ${man.version} hat keine Startsignatur');
        Directory(_ghDir).createSync(recursive: true);
        File(p.join(_ghDir, f.name)).writeAsBytesSync(bytes);
        File(p.join(_ghDir, 'n8-gd73-${man.version}.sha256')).writeAsStringSync(f.sha256Hex);
        ghFirmware = f;
        ghFirmwareVersion = man.version;
        say('Neueste N8-Firmware ${man.version} von GitHub geladen (Prüfsumme stimmt). Firmware › flashen bietet sie an.');
      } else if (man != null && man.cpsFormat > cpsFormat) {
        say('N8-Firmware ${man.version} braucht ein neueres CPS: bitte zuerst die App aktualisieren.');
      }
      // App
      if (appUpdateAvailable) {
        say('Neue App-Version ${rel.version} verfügbar (installiert: $n8Gd73Version).');
        if (autoUpdate && !busy && !manual) {
          await installAppUpdate();
          return;
        }
        updateStatus = 'Version ${rel.version} verfügbar.';
      } else {
        updateStatus = 'Die App ist aktuell ($n8Gd73Version).';
      }
    } catch (e) {
      updateStatus = 'Keine Verbindung zu GitHub ($e).';
      if (manual) say('Update-Prüfung fehlgeschlagen: $e', error: true);
    } finally {
      c.close();
      updateBusy = false;
      updateProgress = null;
      notifyListeners();
    }
  }

  /// App-Paket laden, entpacken, Austausch-Skript starten und die App beenden (sie startet neu).
  Future<void> installAppUpdate() async {
    final rel = latestRelease;
    final name = appAssetFor(Platform.operatingSystem);
    final asset = name == null ? null : rel?.asset(name);
    if (rel == null || asset == null) {
      updateStatus = 'Für dieses System gibt es kein Paket im Release.';
      notifyListeners();
      return;
    }
    final place = InstallPlace.current();
    if (place.isDevBuild) {
      updateStatus = 'Entwicklungsbau: Selbst-Update übersprungen.';
      notifyListeners();
      return;
    }
    if (!place.writable) {
      updateStatus = 'Keine Schreibrechte für ${place.target}. Bitte Version ${rel.version} von GitHub herunterladen.';
      say(updateStatus, error: true);
      notifyListeners();
      return;
    }
    if (busy) {
      updateStatus = 'Update wartet, bis das Schreiben fertig ist.';
      notifyListeners();
      return;
    }
    updateBusy = true;
    final c = UpdateClient();
    try {
      updateStatus = 'Lade App ${rel.version} …';
      notifyListeners();
      final bytes = await c.download(asset.url, progress: (g, t) {
        updateProgress = t == 0 ? null : g / t;
        updateStatus = 'Lade App ${rel.version}: ${g ~/ 1024} KB';
        notifyListeners();
      });
      if (asset.sha256Hex != null && sha256Of(bytes) != asset.sha256Hex) throw StateError('Prüfsumme weicht ab');
      updateStatus = 'Entpacke …';
      notifyListeners();
      final work = p.join(dataDir, 'update');
      final neu = await unpackUpdate(bytes, asset.name, work);
      say('App ${rel.version} geladen. Die App startet jetzt neu.');
      db?.setSetting('updatedFrom', n8Gd73Version);
      await startReplace(place, neu, work);
      updateStatus = 'Neustart …';
      notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      exit(0);
    } catch (e) {
      updateStatus = 'Update fehlgeschlagen: $e';
      say(updateStatus, error: true);
    } finally {
      c.close();
      updateBusy = false;
      updateProgress = null;
      notifyListeners();
    }
  }
}

enum FlashPhase { idle, writing, done, error }
