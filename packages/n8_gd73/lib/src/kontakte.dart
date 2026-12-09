// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// DMR-Kontakte und Sprechgruppen für die N8-Firmware: Block „N8K1“ (docs/spec/kontakte.md) bauen und lesen, Kontakte
// aus einer CSV-Datei (z. B. die Nutzerliste von radioid.net) einlesen.

import 'dart:convert';
import 'dart:typed_data';

import 'settings.dart' show crc16Ccitt;

const int kontakteMax = 600, sprechgruppenMax = 64;

class Kontakt {
  int id;
  String rufzeichen, name;
  Kontakt(this.id, this.rufzeichen, [this.name = '']);
  Map<String, Object> toJson() => {'id': id, 'rufzeichen': rufzeichen, 'name': name};
  factory Kontakt.fromJson(Map j) => Kontakt((j['id'] as num?)?.toInt() ?? 0, '${j['rufzeichen'] ?? ''}', '${j['name'] ?? ''}');
}

class Sprechgruppe {
  int tg;
  String name;
  Sprechgruppe(this.tg, this.name);
  Map<String, Object> toJson() => {'tg': tg, 'name': name};
  factory Sprechgruppe.fromJson(Map j) => Sprechgruppe((j['tg'] as num?)?.toInt() ?? 0, '${j['name'] ?? ''}');
}

/// Die eingebauten Sprechgruppen der Firmware.
List<Sprechgruppe> standardSprechgruppen() => [
      Sprechgruppe(9, 'Lokal'),
      Sprechgruppe(91, 'Weltweit'),
      Sprechgruppe(92, 'Europa'),
      Sprechgruppe(262, 'Deutschland'),
      Sprechgruppe(9990, 'Echo'),
    ];

String _ascii(String s, int max) {
  const ersatz = {'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'Ä': 'Ae', 'Ö': 'Oe', 'Ü': 'Ue', 'ß': 'ss'};
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    b.write(ersatz[ch] ?? (r >= 0x20 && r <= 0x7E ? ch : '?'));
  }
  final t = b.toString().trim();
  return t.length > max ? t.substring(0, max) : t;
}

String _text(Uint8List b, int o, int n) {
  var e = o;
  while (e < o + n && b[e] != 0) {
    e++;
  }
  return ascii.decode(b.sublist(o, e), allowInvalid: true);
}

/// Block N8K1 bauen: sortiert nach ID bzw. TG, doppelte IDs nur einmal. Zu viele Einträge: Fehler.
Uint8List kontakteBlock(List<Kontakt> kontakte, List<Sprechgruppe> gruppen) {
  final k = <int, Kontakt>{for (final c in kontakte) if (c.id > 0 && c.id <= 0xFFFFFF) c.id: c};
  final g = <int, Sprechgruppe>{for (final t in gruppen) if (t.tg > 0 && t.tg <= 0xFFFFFF) t.tg: t};
  if (k.length > kontakteMax) throw FormatException('Höchstens $kontakteMax Kontakte (${k.length})');
  if (g.length > sprechgruppenMax) throw FormatException('Höchstens $sprechgruppenMax Sprechgruppen (${g.length})');
  final ks = k.keys.toList()..sort(), gs = g.keys.toList()..sort();
  final b = Uint8List(12 + 24 * ks.length + 20 * gs.length + 2);
  final bd = ByteData.sublistView(b);
  b.setAll(0, ascii.encode('N8K1'));
  b[4] = 1;
  bd.setUint16(6, ks.length, Endian.little);
  bd.setUint16(8, gs.length, Endian.little);
  var o = 12;
  for (final id in ks) {
    bd.setUint32(o, id, Endian.little);
    b.setAll(o + 4, ascii.encode(_ascii(k[id]!.rufzeichen.toUpperCase(), 8)));
    b.setAll(o + 12, ascii.encode(_ascii(k[id]!.name, 12)));
    o += 24;
  }
  for (final tg in gs) {
    bd.setUint32(o, tg, Endian.little);
    b.setAll(o + 4, ascii.encode(_ascii(g[tg]!.name, 16)));
    o += 20;
  }
  bd.setUint16(o, crc16Ccitt(b, o), Endian.little);
  return b;
}

({List<Kontakt> kontakte, List<Sprechgruppe> gruppen}) kontakteAusBlock(Uint8List b) {
  if (b.length < 14 || ascii.decode(b.sublist(0, 4), allowInvalid: true) != 'N8K1' || b[4] != 1) {
    throw const FormatException('Kein Kontaktblock N8K1');
  }
  final bd = ByteData.sublistView(b);
  final n1 = bd.getUint16(6, Endian.little), n2 = bd.getUint16(8, Endian.little);
  final need = 12 + 24 * n1 + 20 * n2 + 2;
  if (b.length < need) throw const FormatException('Kontaktblock zu kurz');
  if (bd.getUint16(need - 2, Endian.little) != crc16Ccitt(b, need - 2)) {
    throw const FormatException('Kontaktblock: Prüfsumme falsch');
  }
  final k = <Kontakt>[], g = <Sprechgruppe>[];
  var o = 12;
  for (var i = 0; i < n1; i++, o += 24) {
    k.add(Kontakt(bd.getUint32(o, Endian.little), _text(b, o + 4, 8), _text(b, o + 12, 12)));
  }
  for (var i = 0; i < n2; i++, o += 20) {
    g.add(Sprechgruppe(bd.getUint32(o, Endian.little), _text(b, o + 4, 16)));
  }
  return (kontakte: k, gruppen: g);
}

List<String> _csvZeile(String z) {
  final out = <String>[];
  final b = StringBuffer();
  var q = false;
  for (var i = 0; i < z.length; i++) {
    final c = z[i];
    if (c == '"') {
      if (q && i + 1 < z.length && z[i + 1] == '"') {
        b.write('"');
        i++;
      } else {
        q = !q;
      }
    } else if (!q && (c == ',' || c == ';')) {
      out.add(b.toString().trim());
      b.clear();
    } else {
      b.write(c);
    }
  }
  out.add(b.toString().trim());
  return out;
}

/// Kontakte aus CSV: Kopfzeile mit Spalten für ID (RADIO_ID, ID, DMR-ID), Rufzeichen (CALLSIGN, Rufzeichen) und
/// optional Name (FIRST_NAME, NAME, Name). Ohne Kopfzeile: ID, Rufzeichen, Name. [praefixe] (z. B. ['DL', 'DO'])
/// filtert nach dem Anfang des Rufzeichens; leer = alle.
List<Kontakt> kontakteAusCsv(String text, {List<String> praefixe = const []}) {
  final zeilen = const LineSplitter().convert(text).where((z) => z.trim().isNotEmpty).toList();
  if (zeilen.isEmpty) return [];
  var iId = 0, iCall = 1, iName = 2, start = 0;
  final kopf = _csvZeile(zeilen.first).map((s) => s.toLowerCase()).toList();
  if (int.tryParse(kopf.first) == null) {
    start = 1;
    int find(List<String> namen) => kopf.indexWhere((k) => namen.contains(k));
    iId = find(['radio_id', 'id', 'dmr-id', 'dmr_id', 'dmrid', 'radioid']);
    iCall = find(['callsign', 'rufzeichen', 'call']);
    iName = find(['first_name', 'name', 'vorname']);
    if (iId < 0 || iCall < 0) throw const FormatException('CSV: Spalten für ID und Rufzeichen nicht gefunden');
  }
  final p = [for (final x in praefixe) x.trim().toUpperCase()]..removeWhere((x) => x.isEmpty);
  final out = <Kontakt>[];
  for (final z in zeilen.skip(start)) {
    final f = _csvZeile(z);
    if (f.length <= iId || f.length <= iCall) continue;
    final id = int.tryParse(f[iId]);
    final call = f[iCall].toUpperCase();
    if (id == null || id <= 0 || id > 0xFFFFFF || call.isEmpty) continue;
    if (p.isNotEmpty && !p.any(call.startsWith)) continue;
    out.add(Kontakt(id, call, iName >= 0 && iName < f.length ? f[iName] : ''));
  }
  return out;
}
