// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Grundeinstellungen des N8-GD-73: als Datei sichern (JSON), als Voreinstellung wählen und als 128-Byte-Block
// (docs/spec/einstellungsblock.md) für die N8-Firmware kodieren.

import 'dart:convert';
import 'dart:typed_data';

import 'freifunk.dart';

const String settingsFormat = 'n8-gd73-grundeinstellungen';
const int settingsVersion = 1;
const int settingsBlockSize = 128;
const List<int> settingsMagic = [0x4E, 0x38, 0x53, 0x31]; // „N8S1“

class Grundeinstellungen {
  Betriebsart betriebsart;
  String device; // DeviceProfile.id
  bool grenzgebiet; // 10 km zu Belgien/Polen: Freenet nur 0,5 W
  String rufzeichen;
  int dmrId;
  String geraetename;
  String startzeile1, startzeile2;
  String sprache; // de, en
  int leistungMw;
  int squelch; // 0..9
  int voxStufe; // 0 aus, 1..10
  int totSekunden; // 0 aus; auf anmeldefreien Kanälen höchstens 180
  int beleuchtungSekunden; // 0 immer an
  bool tastenton, autoSperre, akkuSparen;
  int farbcode; // DMR 0..15
  int zeitschlitz; // 1, 2

  Grundeinstellungen({
    this.betriebsart = Betriebsart.amateurfunk,
    this.device = 'gd73a',
    this.grenzgebiet = false,
    this.rufzeichen = '',
    this.dmrId = 0,
    this.geraetename = 'N8-GD-73',
    this.startzeile1 = 'Die N8schicht',
    this.startzeile2 = '',
    this.sprache = 'de',
    this.leistungMw = 500,
    this.squelch = 3,
    this.voxStufe = 0,
    this.totSekunden = 180,
    this.beleuchtungSekunden = 10,
    this.tastenton = true,
    this.autoSperre = false,
    this.akkuSparen = true,
    this.farbcode = 1,
    this.zeitschlitz = 1,
  });

  DeviceProfile get profile => deviceById(device);

  Grundeinstellungen copy() => Grundeinstellungen.fromJson(toJson());

  Map<String, Object> toJson() => {
        'betriebsart': betriebsart.name,
        'geraet': device,
        'grenzgebiet': grenzgebiet,
        'rufzeichen': rufzeichen,
        'dmrId': dmrId,
        'geraetename': geraetename,
        'startzeile1': startzeile1,
        'startzeile2': startzeile2,
        'sprache': sprache,
        'leistungMw': leistungMw,
        'squelch': squelch,
        'voxStufe': voxStufe,
        'totSekunden': totSekunden,
        'beleuchtungSekunden': beleuchtungSekunden,
        'tastenton': tastenton,
        'autoSperre': autoSperre,
        'akkuSparen': akkuSparen,
        'farbcode': farbcode,
        'zeitschlitz': zeitschlitz,
      };

  factory Grundeinstellungen.fromJson(Map<String, dynamic> j) {
    final d = Grundeinstellungen();
    T v<T>(String k, T def) => j[k] is T ? j[k] as T : def;
    return Grundeinstellungen(
      betriebsart: Betriebsart.values.firstWhere((b) => b.name == j['betriebsart'], orElse: () => d.betriebsart),
      device: v('geraet', d.device),
      grenzgebiet: v('grenzgebiet', d.grenzgebiet),
      rufzeichen: v('rufzeichen', d.rufzeichen),
      dmrId: v('dmrId', d.dmrId),
      geraetename: v('geraetename', d.geraetename),
      startzeile1: v('startzeile1', d.startzeile1),
      startzeile2: v('startzeile2', d.startzeile2),
      sprache: v('sprache', d.sprache),
      leistungMw: v('leistungMw', d.leistungMw),
      squelch: v('squelch', d.squelch),
      voxStufe: v('voxStufe', d.voxStufe),
      totSekunden: v('totSekunden', d.totSekunden),
      beleuchtungSekunden: v('beleuchtungSekunden', d.beleuchtungSekunden),
      tastenton: v('tastenton', d.tastenton),
      autoSperre: v('autoSperre', d.autoSperre),
      akkuSparen: v('akkuSparen', d.akkuSparen),
      farbcode: v('farbcode', d.farbcode),
      zeitschlitz: v('zeitschlitz', d.zeitschlitz),
    );
  }

  /// Prüft die Werte; leere Liste heißt alles in Ordnung.
  List<String> pruefen() {
    final e = <String>[];
    final ascii = RegExp(r'^[ -~]*$');
    if (rufzeichen.length > 8 || !RegExp(r'^[A-Z0-9/]*$').hasMatch(rufzeichen)) {
      e.add('Rufzeichen: höchstens 8 Zeichen, A–Z, 0–9 und /');
    }
    if (dmrId < 0 || dmrId > 0xFFFFFF) e.add('DMR-ID: 0 bis 16777215');
    for (final (n, s) in [('Gerätename', geraetename), ('Startzeile 1', startzeile1), ('Startzeile 2', startzeile2)]) {
      if (s.length > 16 || !ascii.hasMatch(s)) e.add('$n: höchstens 16 Zeichen ohne Umlaute');
    }
    if (!['de', 'en'].contains(sprache)) e.add('Sprache: de oder en');
    if (!profile.powerLevelsMw.contains(leistungMw)) {
      e.add('Leistung: ${profile.powerLevelsMw.map(formatMw).join(' oder ')}');
    }
    if (squelch < 0 || squelch > 9) e.add('Squelch: 0 bis 9');
    if (voxStufe < 0 || voxStufe > 10) e.add('VOX: 0 (aus) bis 10');
    if (totSekunden < 0 || totSekunden > 600) e.add('Sendezeitbegrenzung: 0 bis 600 s');
    if (beleuchtungSekunden < 0 || beleuchtungSekunden > 600) e.add('Beleuchtung: 0 bis 600 s');
    if (farbcode < 0 || farbcode > 15) e.add('Farbcode: 0 bis 15');
    if (zeitschlitz != 1 && zeitschlitz != 2) e.add('Zeitschlitz: 1 oder 2');
    if (betriebsart == Betriebsart.amateurfunk && device == 'gd73e') {
      e.add('Das GD-73E sendet nur auf PMR446 – dort ist nur Freifunk sinnvoll');
    }
    return e;
  }

  /// Hinweise, die keine Fehler sind.
  List<String> hinweise() {
    final h = <String>[];
    if (betriebsart == Betriebsart.amateurfunk && rufzeichen.isEmpty) {
      h.add('Amateurfunk ohne Rufzeichen: DMR-Rufe und Kennung brauchen Rufzeichen und DMR-ID.');
    }
    if (totSekunden == 0 || totSekunden > 180) {
      h.add('Auf PMR446 und Freenet begrenzt die Firmware jede Aussendung trotzdem auf 180 s.');
    }
    if (!profile.covers(freenet)) {
      h.add('Freenet (149 MHz) liegt außerhalb des Sendebereichs des ${profile.name}.');
    }
    return h;
  }

  /// Der Block für die Firmware (128 Byte, Little Endian, CRC-16/CCITT-FALSE am Ende).
  Uint8List toBlock() {
    final errs = pruefen();
    if (errs.isNotEmpty) throw FormatException(errs.join('; '));
    final b = Uint8List(settingsBlockSize);
    final bd = ByteData.sublistView(b);
    b.setAll(0, settingsMagic);
    b[4] = settingsVersion;
    b[5] = (betriebsart == Betriebsart.freifunk ? 1 : 0) |
        (grenzgebiet ? 2 : 0) |
        (tastenton ? 4 : 0) |
        (autoSperre ? 8 : 0) |
        (akkuSparen ? 16 : 0);
    b[6] = deviceProfiles.indexWhere((d) => d.id == device);
    b[7] = sprache == 'en' ? 1 : 0;
    bd.setUint32(8, dmrId, Endian.little);
    _str(b, 12, 8, rufzeichen);
    _str(b, 20, 16, geraetename);
    _str(b, 36, 16, startzeile1);
    _str(b, 52, 16, startzeile2);
    bd.setUint16(68, leistungMw, Endian.little);
    b[70] = squelch;
    b[71] = voxStufe;
    bd.setUint16(72, totSekunden, Endian.little);
    bd.setUint16(74, beleuchtungSekunden, Endian.little);
    b[76] = farbcode;
    b[77] = zeitschlitz;
    bd.setUint16(126, crc16Ccitt(b, 126), Endian.little);
    return b;
  }

  factory Grundeinstellungen.fromBlock(Uint8List b) {
    if (b.length != settingsBlockSize) throw const FormatException('Block muss 128 Byte lang sein');
    for (var i = 0; i < 4; i++) {
      if (b[i] != settingsMagic[i]) throw const FormatException('Kein N8-Einstellungsblock');
    }
    if (b[4] != settingsVersion) throw FormatException('Version ${b[4]} wird nicht unterstützt');
    final bd = ByteData.sublistView(b);
    if (bd.getUint16(126, Endian.little) != crc16Ccitt(b, 126)) throw const FormatException('Prüfsumme falsch');
    final dev = b[6] < deviceProfiles.length ? deviceProfiles[b[6]].id : 'gd73a';
    return Grundeinstellungen(
      betriebsart: b[5] & 1 != 0 ? Betriebsart.freifunk : Betriebsart.amateurfunk,
      grenzgebiet: b[5] & 2 != 0,
      tastenton: b[5] & 4 != 0,
      autoSperre: b[5] & 8 != 0,
      akkuSparen: b[5] & 16 != 0,
      device: dev,
      sprache: b[7] == 1 ? 'en' : 'de',
      dmrId: bd.getUint32(8, Endian.little),
      rufzeichen: _read(b, 12, 8),
      geraetename: _read(b, 20, 16),
      startzeile1: _read(b, 36, 16),
      startzeile2: _read(b, 52, 16),
      leistungMw: bd.getUint16(68, Endian.little),
      squelch: b[70],
      voxStufe: b[71],
      totSekunden: bd.getUint16(72, Endian.little),
      beleuchtungSekunden: bd.getUint16(74, Endian.little),
      farbcode: b[76],
      zeitschlitz: b[77],
    );
  }

  /// Sicherungsdatei (JSON).
  String toFile({String name = ''}) => const JsonEncoder.withIndent('  ').convert({
        'format': settingsFormat,
        'version': settingsVersion,
        'name': name,
        'gespeichert': DateTime.now().toUtc().toIso8601String(),
        'einstellungen': toJson(),
      });

  static ({String name, Grundeinstellungen settings}) fromFile(String text) {
    final j = jsonDecode(text);
    if (j is! Map || j['format'] != settingsFormat) {
      throw const FormatException('Keine Sicherung von N8-GD-73-Grundeinstellungen');
    }
    if ((j['version'] as num? ?? 0) > settingsVersion) {
      throw const FormatException('Die Sicherung stammt aus einer neueren Version');
    }
    return (name: '${j['name'] ?? ''}', settings: Grundeinstellungen.fromJson((j['einstellungen'] as Map).cast()));
  }
}

void _str(Uint8List b, int off, int len, String s) {
  final c = ascii.encode(s.length > len ? s.substring(0, len) : s);
  b.setRange(off, off + c.length, c);
}

String _read(Uint8List b, int off, int len) {
  var end = off;
  while (end < off + len && b[end] != 0) {
    end++;
  }
  return ascii.decode(b.sublist(off, end), allowInvalid: true);
}

/// CRC-16/CCITT-FALSE (Polynom 0x1021, Start 0xFFFF).
int crc16Ccitt(List<int> data, [int? length]) {
  var crc = 0xFFFF;
  for (var i = 0; i < (length ?? data.length); i++) {
    crc ^= data[i] << 8;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) & 0xFFFF : (crc << 1) & 0xFFFF;
    }
  }
  return crc;
}

/// Mitgelieferte Voreinstellungen.
class Voreinstellung {
  final String id, titel, beschreibung;
  final Grundeinstellungen Function() bauen;
  const Voreinstellung(this.id, this.titel, this.beschreibung, this.bauen);
}

final List<Voreinstellung> voreinstellungen = [
  Voreinstellung('n8-standard', 'N8-Standard', 'Amateurfunk, 0,5 W, Deutsch, Startzeile „Die N8schicht“',
      () => Grundeinstellungen()),
  Voreinstellung('afu-dl', 'Amateurfunk DL', 'Amateurfunk mit voller Leistung (2 W), Sendezeit 180 s, Farbcode 1, TS 1',
      () => Grundeinstellungen(leistungMw: 2000)),
  Voreinstellung('freifunk-pmr', 'Freifunk PMR446', 'Freifunk, 0,5 W, nur PMR446-Kanäle (FM und DMR446)',
      () => Grundeinstellungen(betriebsart: Betriebsart.freifunk, leistungMw: 500)),
  Voreinstellung('gd73e', 'GD-73E (PMR-Ausführung)', 'Gerät GD-73E, Freifunk, fest 0,5 W',
      () => Grundeinstellungen(device: 'gd73e', betriebsart: Betriebsart.freifunk, leistungMw: 500)),
];
