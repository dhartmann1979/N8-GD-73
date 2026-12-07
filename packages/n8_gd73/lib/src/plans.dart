// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Bandpläne, Frequenzpläne (Kanalvorlagen), Kanäle und Relaislisten.
// Teile stammen aus dem N8-GD-88-CPS (lib/src/bandplan.dart, gleicher Urheber, MIT) und sind hier ohne dessen
// Codeplug-Abhängigkeit und für das UHF-Gerät GD-73 umgebaut.

import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'freifunk.dart';
import 'settings.dart';

// ───────────────────────────── Bandplan ─────────────────────────────

class BandSegment {
  final String band;
  final int loHz, hiHz;
  final String use, mode;
  final bool tx; // für FM/DMR-Handfunk zum Senden gedacht
  const BandSegment(this.band, this.loHz, this.hiHz, this.use, this.mode, {this.tx = true});

  Map<String, Object> toJson() =>
      {'band': band, 'von': loHz / 1e6, 'bis': hiHz / 1e6, 'nutzung': use, 'betriebsart': mode, 'senden': tx};
  factory BandSegment.fromJson(Map j) => BandSegment('${j['band'] ?? ''}', mhzToHz(j['von']), mhzToHz(j['bis']),
      '${j['nutzung'] ?? ''}', '${j['betriebsart'] ?? ''}', tx: j['senden'] != false);
}

class Bandplan {
  final String id, name, quelle;
  final List<BandSegment> segmente;
  const Bandplan(this.id, this.name, this.quelle, this.segmente);

  Map<String, Object> toJson() =>
      {'format': 'n8-bandplan', 'name': name, 'quelle': quelle, 'segmente': [for (final s in segmente) s.toJson()]};
}

/// IARU Region 1 (Nutzung in DL) für 2 m und 70 cm, dazu PMR446.
const Bandplan bandplanN8 = Bandplan('n8-dl', 'N8 · IARU Region 1 (DL) + PMR446', 'IARU R1, BNetzA Vfg. 53/2020', [
  BandSegment('2 m', 144000000, 144400000, 'CW, SSB, Baken, EME: nicht für FM', 'CW/SSB', tx: false),
  BandSegment('2 m', 144794000, 144806000, 'APRS 144,800 MHz', 'FM-Daten'),
  BandSegment('2 m', 145206000, 145594000, 'Simplex, 12,5-kHz-Raster; Anruf 145,500; DV-Anruf 145,375', 'FM/DV'),
  BandSegment('2 m', 145594000, 145793500, 'Relais-Ausgaben 145,600–145,7875 (Ablage −600 kHz)', 'FM/DV'),
  BandSegment('70 cm', 430000000, 431975000, 'Relais-Eingaben, Digital, Links', 'alle', tx: false),
  BandSegment('70 cm', 432000000, 432500000, 'CW, SSB, Baken: nicht für FM', 'CW/SSB', tx: false),
  BandSegment('70 cm', 433000000, 433375000, 'Relais-Eingaben und Simplex international', 'FM'),
  BandSegment('70 cm', 433400000, 433587500, 'Simplex, Anruf 433,500; DV-Anruf 433,450', 'FM/DV'),
  BandSegment('70 cm', 433600000, 434000000, 'Digital, DMR-Simplex 433,6125–433,6875', 'DV/Daten'),
  BandSegment('70 cm', 435000000, 438000000, 'Satelliten: nur hören', 'alle', tx: false),
  BandSegment('70 cm', 438650000, 439425000, 'Relais-Ausgaben (Ablage −7,6 MHz)', 'FM/DV'),
  BandSegment('70 cm', 439800000, 439975000, 'Relais-Ausgaben digital (Ablage −9,4 MHz)', 'DV'),
  BandSegment('PMR446', 446000000, 446200000, '16 Kanäle zu 12,5 kHz, FM und DMR446, 500 mW ERP', 'FM/DMR'),
]);

/// Bandplan aus JSON ({"name", "segmente": [{band, von, bis (MHz), nutzung, betriebsart, senden}]}) oder
/// CSV (band;von;bis;nutzung;betriebsart;senden, Komma oder Semikolon).
Bandplan parseBandplan(String text, {String fallbackName = 'Importierter Bandplan'}) {
  final t = text.trimLeft();
  if (t.startsWith('{')) {
    final j = jsonDecode(t) as Map;
    final segs = [for (final s in (j['segmente'] ?? j['segments'] ?? const []) as List) BandSegment.fromJson(s as Map)];
    if (segs.isEmpty) throw const FormatException('Bandplan ohne Segmente');
    final name = '${j['name'] ?? fallbackName}';
    return Bandplan(_slug(name), name, '${j['quelle'] ?? 'Import'}', segs);
  }
  final rows = _csv(text);
  if (rows.isEmpty) throw const FormatException('Leere Datei');
  final h = rows.first.map((s) => s.toLowerCase()).toList();
  int c(List<String> n) => h.indexWhere(n.contains);
  final iB = c(['band']), iV = c(['von', 'from', 'lo']), iBis = c(['bis', 'to', 'hi']), iN = c(['nutzung', 'use']),
      iM = c(['betriebsart', 'mode']), iS = c(['senden', 'tx']);
  if (iV < 0 || iBis < 0) throw const FormatException('Spalten „von“ und „bis“ fehlen');
  String at(List<String> r, int i) => i >= 0 && i < r.length ? r[i] : '';
  final segs = <BandSegment>[
    for (final r in rows.skip(1))
      if (mhzToHz(at(r, iV)) > 0)
        BandSegment(at(r, iB), mhzToHz(at(r, iV)), mhzToHz(at(r, iBis)), at(r, iN), at(r, iM),
            tx: !['nein', 'no', '0', 'false'].contains(at(r, iS).toLowerCase())),
  ];
  if (segs.isEmpty) throw const FormatException('Keine Segmente gefunden');
  return Bandplan(_slug(fallbackName), fallbackName, 'Import', segs);
}

// ───────────────────────────── Kanäle ─────────────────────────────

class Kanal {
  String name;
  int rxHz, txHz; // txHz == 0: nur hören
  Modulation mode;
  int farbcode, zeitschlitz;
  String ctcss; // FM: Ton zum Senden, '' keiner
  int sprechgruppe; // DMR
  int leistungMw;
  String quelle;
  Kanal(this.name, this.rxHz, this.txHz,
      {this.mode = Modulation.fm, this.farbcode = 1, this.zeitschlitz = 1, this.ctcss = '', this.sprechgruppe = 0,
      this.leistungMw = 500, this.quelle = ''});

  bool get nurHoeren => txHz == 0;

  Map<String, Object> toJson() => {
        'name': name,
        'rx': rxHz / 1e6,
        'tx': txHz / 1e6,
        'mode': mode.name,
        'cc': farbcode,
        'ts': zeitschlitz,
        'ctcss': ctcss,
        'tg': sprechgruppe,
        'leistungMw': leistungMw,
        'quelle': quelle,
      };
  factory Kanal.fromJson(Map j) => Kanal('${j['name'] ?? ''}', mhzToHz(j['rx']), mhzToHz(j['tx']),
      mode: '${j['mode']}'.toLowerCase() == 'dmr' ? Modulation.dmr : Modulation.fm,
      farbcode: _int(j['cc'], 1),
      zeitschlitz: _int(j['ts'], 1),
      ctcss: '${j['ctcss'] ?? ''}',
      sprechgruppe: _int(j['tg'], 0),
      leistungMw: _int(j['leistungMw'], 500),
      quelle: '${j['quelle'] ?? ''}');

  /// Wie die Firmware das Senden auf diesem Kanal behandelt.
  TxDecision pruefen(Grundeinstellungen g) => nurHoeren
      ? const TxDecision(false, 0, 0, null, 'nur hören')
      : checkTx(
          art: g.betriebsart, device: g.profile, hz: txHz, mode: mode, wantMw: leistungMw);

  bool empfangbar(DeviceProfile d) => d.id == 'gd73e' ? d.canTx(rxHz) : (rxHz >= 400000000 && rxHz <= 480000000);
}

/// Ein Frequenzplan: eine benannte Kanalliste.
class Frequenzplan {
  final String id, name, hinweis;
  final List<Kanal> kanaele;
  const Frequenzplan(this.id, this.name, this.hinweis, this.kanaele);
  Map<String, Object> toJson() =>
      {'format': 'n8-frequenzplan', 'name': name, 'hinweis': hinweis, 'kanaele': [for (final k in kanaele) k.toJson()]};
}

String _mhz(int hz) {
  var s = (hz / 1e6).toStringAsFixed(4);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

List<Kanal> _raster(String prefix, int from, int to, int step, String src,
        {int shift = 0, Modulation mode = Modulation.fm, int? call, int tg = 0}) =>
    [
      for (var hz = from; hz <= to; hz += step)
        Kanal('${hz == call ? 'Anruf' : prefix} ${_mhz(hz)}', hz, hz + shift, mode: mode, sprechgruppe: tg, quelle: src)
    ];

/// Mitgelieferte Frequenzpläne.
List<Frequenzplan> builtinFrequenzplaene() => [
      Frequenzplan('pmr446-fm', 'PMR446 FM (16 Kanäle)', 'anmeldefrei, 500 mW, 12,5 kHz', [
        for (var i = 0; i < 16; i++) Kanal('PMR ${i + 1}', pmr446.channelsHz[i], pmr446.channelsHz[i], quelle: 'pmr446-fm'),
      ]),
      Frequenzplan('pmr446-dmr', 'DMR446 (16 Kanäle)', 'anmeldefrei, DMR Tier I, Farbcode 1, Zeitschlitz 1, Ruf an alle (TG 16777215)', [
        for (var i = 0; i < 16; i++)
          Kanal('DMR446 ${i + 1}', pmr446.channelsHz[i], pmr446.channelsHz[i],
              mode: Modulation.dmr, sprechgruppe: 16777215, quelle: 'pmr446-dmr'),
      ]),
      Frequenzplan('70cm-simplex', '70 cm FM-Simplex', '433,400–433,5875 MHz im 12,5-kHz-Raster, Anruf 433,500',
          _raster('70cm', 433400000, 433587500, 12500, '70cm-simplex', call: 433500000)),
      Frequenzplan('70cm-dmr-simplex', '70 cm DMR-Simplex', 'DV-Anruf 433,450, DMR-Simplex 433,6125–433,6875 (TG 99, CC 1, TS 1)', [
        Kanal('DV 433.450', 433450000, 433450000, mode: Modulation.dmr, sprechgruppe: 99, quelle: '70cm-dmr-simplex'),
        ..._raster('DMR', 433612500, 433687500, 12500, '70cm-dmr-simplex', mode: Modulation.dmr, tg: 99),
      ]),
      Frequenzplan('70cm-relais', '70 cm Relais-Raster', '438,650–439,425 MHz im 25-kHz-Raster, Ablage −7,6 MHz',
          _raster('R70', 438650000, 439425000, 25000, '70cm-relais', shift: -7600000)),
    ];

/// Frequenzplan aus JSON ({"name", "kanaele": [{name, rx, tx, mode, cc, ts, ctcss, tg}]}) oder CSV mit den Spalten
/// name;rx;tx;mode;cc;ts;ctcss;tg (rx/tx in MHz). CHIRP-CSV wird ebenfalls erkannt.
Frequenzplan parseFrequenzplan(String text, {String fallbackName = 'Importierter Frequenzplan'}) {
  final t = text.trimLeft();
  if (t.startsWith('{')) {
    final j = jsonDecode(t) as Map;
    final name = '${j['name'] ?? fallbackName}';
    final ks = [for (final k in (j['kanaele'] ?? j['channels'] ?? const []) as List) Kanal.fromJson(k as Map)..quelle = _slug(name)];
    if (ks.isEmpty) throw const FormatException('Frequenzplan ohne Kanäle');
    return Frequenzplan(_slug(name), name, '${j['hinweis'] ?? 'Import'}', ks);
  }
  final rows = _csv(text);
  if (rows.isEmpty) throw const FormatException('Leere Datei');
  final h = rows.first.map((s) => s.toLowerCase()).toList();
  if (h.contains('frequency') && h.contains('duplex')) {
    final reps = parseChirpCsv(text);
    return Frequenzplan(_slug(fallbackName), fallbackName, 'CHIRP-Import',
        [for (final r in reps) ...r.kanaele()..forEach((k) => k.quelle = _slug(fallbackName))]);
  }
  int c(List<String> n) => h.indexWhere(n.contains);
  final iN = c(['name']), iR = c(['rx', 'frequenz', 'frequency']), iT = c(['tx']), iM = c(['mode', 'betriebsart']),
      iC = c(['cc', 'farbcode']), iS = c(['ts', 'zeitschlitz']), iCt = c(['ctcss', 'ton']), iG = c(['tg', 'sprechgruppe']);
  if (iR < 0) throw const FormatException('Spalte „rx“ fehlt');
  String at(List<String> r, int i) => i >= 0 && i < r.length ? r[i] : '';
  final ks = <Kanal>[];
  for (final r in rows.skip(1)) {
    final rx = mhzToHz(at(r, iR));
    if (rx <= 0) continue;
    final txs = at(r, iT);
    ks.add(Kanal(at(r, iN).isEmpty ? _mhz(rx) : at(r, iN), rx, txs.isEmpty ? rx : mhzToHz(txs),
        mode: at(r, iM).toLowerCase() == 'dmr' ? Modulation.dmr : Modulation.fm,
        farbcode: _int(at(r, iC), 1),
        zeitschlitz: _int(at(r, iS), 1),
        ctcss: at(r, iCt),
        sprechgruppe: _int(at(r, iG), 0),
        quelle: _slug(fallbackName)));
  }
  if (ks.isEmpty) throw const FormatException('Keine Kanäle gefunden');
  return Frequenzplan(_slug(fallbackName), fallbackName, 'Import', ks);
}

// ───────────────────────────── Relais ─────────────────────────────

class Relais {
  final String call, qth, locator, country;
  final int rxHz, txHz; // aus Sicht des Handfunkgeräts: rx = Ausgabe des Relais
  final Modulation mode;
  final int farbcode;
  final String ctcss;
  final double? lat, lon;
  final double? entfernungKm; // repeatermap.de-Umkreissuche
  final String bemerkung; // repeatermap.de: freie Bemerkung des Eintrags
  final List<({int tg, int ts, String name})> sprechgruppen;
  const Relais({required this.call, required this.rxHz, required this.txHz, this.qth = '', this.locator = '',
      this.country = '', this.mode = Modulation.fm, this.farbcode = 1, this.ctcss = '', this.lat, this.lon,
      this.entfernungKm, this.bemerkung = '', this.sprechgruppen = const []});

  int get ablageHz => txHz - rxHz;

  ({double lat, double lon})? get position =>
      lat != null && lon != null && (lat != 0 || lon != 0) ? (lat: lat!, lon: lon!) : locatorToLatLon(locator);

  /// Kanäle für die Kanalliste. DMR: je Zeitschlitz einer mit der ersten Sprechgruppe des Schlitzes.
  List<Kanal> kanaele() {
    final c = _fit(call);
    if (mode == Modulation.fm) {
      return [Kanal(_fit('$call ${_ascii(qth)}'), rxHz, txHz, ctcss: ctcss, quelle: 'relais')];
    }
    return [
      for (final ts in [1, 2])
        () {
          final tg = sprechgruppen.where((t) => t.ts == ts).firstOrNull;
          return Kanal(_fit('$c TS$ts'), rxHz, txHz,
              mode: Modulation.dmr, farbcode: farbcode, zeitschlitz: ts, sprechgruppe: tg?.tg ?? (ts == 1 ? 0 : 9), quelle: 'relais');
        }(),
    ];
  }
}

/// repeatermap.de: {"relais": [{call, qth, locator, lat, lon, rx (Eingabe), tx (Ausgabe), mode, ctcss, cc}]}.
/// In dieser Liste ist „tx“ die Sendefrequenz des Relais, also unsere Empfangsfrequenz.
List<Relais> parseRepeatermap(String json) {
  final d = jsonDecode(json);
  final list = d is Map ? (d['relais'] ?? d['repeaters'] ?? const []) as List : d as List;
  final out = <Relais>[];
  for (final e in list) {
    if (e is! Map) continue;
    final rx = mhzToHz(e['tx']), tx = mhzToHz(e['rx']);
    if (rx <= 0) continue;
    final mode = '${e['mode'] ?? 'FM'}'.toUpperCase();
    if (mode != 'FM' && mode != 'DMR') continue;
    final ct = '${e['ctcss'] ?? ''}'.trim();
    out.add(Relais(
      call: '${e['call'] ?? ''}'.trim(),
      qth: '${e['qth'] ?? e['city'] ?? ''}'.trim(),
      locator: '${e['locator'] ?? ''}'.trim(),
      country: '${e['country'] ?? ''}'.trim(),
      lat: double.tryParse('${e['lat']}'),
      lon: double.tryParse('${e['lon']}'),
      rxHz: rx,
      txHz: tx > 0 ? tx : rx,
      mode: mode == 'DMR' ? Modulation.dmr : Modulation.fm,
      farbcode: _int(e['cc'] ?? e['color_code'], 1).clamp(0, 15),
      ctcss: (double.tryParse(ct.replaceAll(',', '.')) ?? 0) > 0 ? ct : '',
    ));
  }
  return out;
}

/// RadioID.net rptrs.json: {"rptrs": [{callsign, city, state, country, frequency, offset, color_code, talkgroups}]}
List<Relais> parseRadioIdRptrs(String json) {
  final d = jsonDecode(json);
  final list = d is Map ? (d['rptrs'] ?? d['results'] ?? const []) as List : d as List;
  final out = <Relais>[];
  for (final e in list) {
    if (e is! Map || e['frequency'] == null) continue;
    final rx = mhzToHz(e['frequency']);
    if (rx <= 0) continue;
    final tgs = <({int tg, int ts, String name})>[];
    if (e['talkgroups'] is List) {
      for (final x in e['talkgroups'] as List) {
        if (x is! Map) continue;
        final tg = _int(x['talkgroup'], 0), ts = _int(x['timeslot'], 0);
        if (tg > 0 && (ts == 1 || ts == 2)) tgs.add((tg: tg, ts: ts, name: '${x['description'] ?? ''}'.trim()));
      }
    }
    out.add(Relais(
      call: '${e['callsign'] ?? ''}'.trim(),
      qth: '${e['city'] ?? ''}'.trim(),
      country: '${e['country'] ?? ''}'.trim(),
      rxHz: rx,
      txHz: rx + mhzToHz(e['offset'], signed: true),
      mode: Modulation.dmr,
      farbcode: _int(e['color_code'], 1).clamp(0, 15),
      sprechgruppen: tgs,
    ));
  }
  return out;
}

/// CHIRP-CSV (FM): Location,Name,Frequency,Duplex,Offset,Tone,rToneFreq,…,Mode,…,Comment
List<Relais> parseChirpCsv(String csv) {
  final rows = _csv(csv);
  if (rows.isEmpty) return [];
  final h = rows.first.map((s) => s.toLowerCase()).toList();
  int col(String n) => h.indexOf(n);
  final iName = col('name'), iFreq = col('frequency'), iDup = col('duplex'), iOff = col('offset'), iTone = col('tone'),
      iR = col('rtonefreq'), iMode = col('mode'), iCom = col('comment');
  if (iFreq < 0) return [];
  String at(List<String> f, int i) => i >= 0 && i < f.length ? f[i] : '';
  final out = <Relais>[];
  for (final f in rows.skip(1)) {
    final rx = mhzToHz(at(f, iFreq));
    if (rx <= 0) continue;
    final mode = at(f, iMode).toUpperCase();
    if (mode.isNotEmpty && mode != 'FM' && mode != 'NFM' && mode != 'DMR') continue;
    final off = mhzToHz(at(f, iOff));
    final dup = at(f, iDup);
    final tx = dup == '-' ? rx - off : dup == '+' ? rx + off : dup.toLowerCase() == 'off' ? 0 : rx;
    final tone = at(f, iTone).toLowerCase();
    out.add(Relais(
      call: at(f, iName),
      qth: at(f, iCom),
      rxHz: rx,
      txHz: tx,
      mode: mode == 'DMR' ? Modulation.dmr : Modulation.fm,
      ctcss: (tone == 'tone' || tone == 'tsql') ? at(f, iR) : '',
    ));
  }
  return out;
}

/// Suche von repeatermap.de nach Locator, ohne Zugangs-Token (search.php): Relais um den Locator, nach Entfernung.
String repeatermapSucheUrl(String locator) =>
    'https://repeatermap.de/search.php?q=${Uri.encodeQueryComponent(locator.trim().toUpperCase())}';

/// Radien, die die Umkreissuche von repeatermap.de anbietet (km).
const List<int> repeatermapRadien = [25, 50, 100, 150];

/// Kleinster angebotener Radius, der [km] abdeckt (höchstens 150 km).
int repeatermapRadius(num km) => repeatermapRadien.firstWhere((r) => r >= km, orElse: () => repeatermapRadien.last);

/// Umkreissuche von repeatermap.de (aroundme.php), ohne Zugangs-Token: Relais um eine Position, nach Entfernung
/// sortiert, mit Bemerkungen. [modes] wie auf der Seite (FM, DMR, C4FM …), [bands] etwa 2m, 70cm; leer heißt alle.
String repeatermapUmkreisUrl(double lat, double lon,
    {num radiusKm = 50, Iterable<String> modes = const ['FM', 'DMR'], Iterable<String> bands = const ['70cm']}) {
  final q = [
    'step=2',
    'lat=${lat.toStringAsFixed(6)}',
    'lon=${lon.toStringAsFixed(6)}',
    'radius_km=${repeatermapRadius(radiusKm)}',
    for (final m in modes) 'modes%5B%5D=${Uri.encodeQueryComponent(m)}',
    for (final b in bands) 'bands%5B%5D=${Uri.encodeQueryComponent(b)}',
  ];
  return 'https://repeatermap.de/aroundme.php?${q.join('&')}';
}

String _zelle(String html) => html
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#039;', "'")
    .replaceAll('&nbsp;', ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Die 50 üblichen CTCSS-Töne (Hz).
const List<double> ctcssToene = [
  67.0, 69.3, 71.9, 74.4, 77.0, 79.7, 82.5, 85.4, 88.5, 91.5, 94.8, 97.4, 100.0, 103.5, 107.2, 110.9, 114.8, 118.8,
  123.0, 127.3, 131.8, 136.5, 141.3, 146.2, 150.0, 151.4, 156.7, 159.8, 162.2, 165.5, 167.9, 171.3, 173.8, 177.3,
  179.9, 183.5, 186.2, 189.9, 192.8, 196.6, 199.5, 203.5, 206.5, 210.7, 218.1, 225.7, 229.1, 233.6, 241.8, 250.3,
  254.1,
];

/// CTCSS-Ton aus einer Bemerkung („CTCSS 88,5 Hz“, „Subton 67Hz“, „123 Hz“), als „88.5“. Leer, wenn keiner
/// genannt ist. Der Rufton 1750 Hz zählt nicht.
String ctcssAusText(String t) {
  final kandidaten = [
    ...RegExp(r'(?<![\d.,])(\d{2,3}(?:[.,]\d)?)\s*Hz', caseSensitive: false).allMatches(t),
    ...RegExp(r'(?:ctcss|subton|pl-?ton)\D{0,12}?(?<![\d.,])(\d{2,3}(?:[.,]\d)?)(?![\d])', caseSensitive: false)
        .allMatches(t),
  ];
  for (final m in kandidaten) {
    final v = double.tryParse(m.group(1)!.replaceAll(',', '.'));
    if (v == null) continue;
    for (final ton in ctcssToene) {
      if ((ton - v).abs() < 0.05) return ton.toStringAsFixed(1);
    }
  }
  return '';
}

/// DMR-Farbcode aus einer Bemerkung („CC1“, „Color Code 3“, „Farbcode: 7“). Null, wenn keiner genannt ist.
int? farbcodeAusText(String t) {
  final m = RegExp(r'(?:\bCC|colou?r\s*code|farbcode)\s*:?\s*(\d{1,2})\b', caseSensitive: false).firstMatch(t);
  final v = m == null ? null : int.tryParse(m.group(1)!);
  return v != null && v <= 15 ? v : null;
}

/// Die Tabellen von repeatermap.de: Suche (search.php) und Umkreissuche (aroundme.php). Die Spalten werden über die
/// Kopfzeile gefunden: Rufzeichen, RX (Eingabe des Relais), TX (Ausgabe des Relais), Mode, QTH, Locator, Bemerkungen,
/// Entfernung, bei der Suche ein Kartenlink mit Breite/Länge. Nur FM und DMR. CTCSS und Farbcode stehen nur in den
/// Bemerkungen der Umkreissuche; fehlen sie, gilt kein Ton und CC 1 (im Kanal prüfen).
List<Relais> parseRepeatermapTabelle(String html) {
  final kopf = [
    for (final m in RegExp(r'<th[^>]*>(.*?)</th>', dotAll: true).allMatches(html)) _zelle(m.group(1)!).toLowerCase()
  ];
  int spalte(String start, int standard) {
    final i = kopf.indexWhere((h) => h.startsWith(start));
    return kopf.isEmpty ? standard : i;
  }

  final iCall = spalte('rufzeichen', 0), iRx = spalte('rx', 1), iTx = spalte('tx', 2), iMode = spalte('mode', 3);
  final iQth = spalte('qth', 4), iLoc = spalte('locator', 5), iKm = spalte('entfernung', 6), iBem = spalte('bemerk', -1);
  final body = RegExp(r'<tbody>(.*?)</tbody>', dotAll: true).firstMatch(html)?.group(1) ?? html;
  String at(List<String> c, int i) => i >= 0 && i < c.length ? c[i] : '';
  final out = <Relais>[];
  for (final row in RegExp(r'<tr[^>]*>(.*?)</tr>', dotAll: true).allMatches(body)) {
    final raw = row.group(1)!;
    final cells = [for (final c in RegExp(r'<td[^>]*>(.*?)</td>', dotAll: true).allMatches(raw)) _zelle(c.group(1)!)];
    if (cells.length < 4) continue;
    final eingabe = mhzToHz(at(cells, iRx)), ausgabe = mhzToHz(at(cells, iTx));
    final mode = at(cells, iMode).toUpperCase();
    if (ausgabe <= 0 || (mode != 'FM' && mode != 'DMR')) continue;
    final bem = at(cells, iBem);
    final pos = RegExp(r'#\d+/(-?[0-9.]+)/(-?[0-9.]+)').firstMatch(raw);
    out.add(Relais(
      call: at(cells, iCall),
      qth: at(cells, iQth),
      locator: at(cells, iLoc).toUpperCase(),
      entfernungKm: double.tryParse(at(cells, iKm).replaceAll(',', '.')),
      lat: pos == null ? null : double.tryParse(pos.group(1)!),
      lon: pos == null ? null : double.tryParse(pos.group(2)!),
      rxHz: ausgabe,
      txHz: eingabe > 0 ? eingabe : ausgabe,
      mode: mode == 'DMR' ? Modulation.dmr : Modulation.fm,
      ctcss: mode == 'FM' ? ctcssAusText(bem) : '',
      farbcode: mode == 'DMR' ? (farbcodeAusText(bem) ?? 1) : 1,
      bemerkung: bem,
    ));
  }
  return out;
}

/// Ältere Bezeichnung: die Suchseite (search.php). Gleicher Parser wie [parseRepeatermapTabelle].
List<Relais> parseRepeatermapSuche(String html) => parseRepeatermapTabelle(html);

/// Relaisliste nach Inhalt erkennen (repeatermap.de, RadioID.net, CHIRP-CSV).
List<Relais> parseRelaisDatei(String text) {
  final t = text.trimLeft();
  if (t.startsWith('<')) return parseRepeatermapTabelle(t);
  if (t.startsWith('{') || t.startsWith('[')) {
    final d = jsonDecode(t);
    if (d is Map && (d.containsKey('rptrs') || d.containsKey('results'))) return parseRadioIdRptrs(t);
    return parseRepeatermap(t);
  }
  return parseChirpCsv(text);
}

/// Filter: nur Relais, die das Gerät empfangen und senden kann, optional im Umkreis [radiusKm] um [locator].
List<Relais> filterRelais(List<Relais> list, {DeviceProfile? device, String? locator, double? radiusKm, Modulation? mode}) {
  final home = locator == null || locator.isEmpty ? null : locatorToLatLon(locator);
  return list.where((r) {
    if (device != null && !(device.canTx(r.rxHz) && (r.txHz == 0 || device.canTx(r.txHz)))) return false;
    if (mode != null && r.mode != mode) return false;
    if (home != null && radiusKm != null) {
      final p = r.position;
      if (p == null || distanceKm(home.lat, home.lon, p.lat, p.lon) > radiusKm) return false;
    }
    return true;
  }).toList();
}

/// Lädt eine Liste aus dem Netz (z. B. repeatermap.de mit eigenem Zugangs-Token oder RadioID.net).
Future<String> holeText(String url, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final r = await c.get(Uri.parse(url), headers: {'User-Agent': 'N8-GD-73 (github.com/dhartmann1979/N8-GD-73)'});
    if (r.statusCode != 200) throw StateError('HTTP ${r.statusCode}');
    return utf8.decode(r.bodyBytes, allowMalformed: true);
  } finally {
    if (client == null) c.close();
  }
}

// ───────────────────────────── Hilfen ─────────────────────────────

/// Maidenhead-Locator (4 oder 6 Zeichen) → Mittelpunkt des Feldes.
({double lat, double lon})? locatorToLatLon(String loc) {
  final l = loc.trim().toUpperCase();
  if (!RegExp(r'^[A-R]{2}[0-9]{2}([A-X]{2})?$').hasMatch(l)) return null;
  var lon = (l.codeUnitAt(0) - 65) * 20.0 - 180 + (l.codeUnitAt(2) - 48) * 2.0;
  var lat = (l.codeUnitAt(1) - 65) * 10.0 - 90 + (l.codeUnitAt(3) - 48) * 1.0;
  if (l.length == 6) {
    lon += (l.codeUnitAt(4) - 65) * (2 / 24) + 1 / 24;
    lat += (l.codeUnitAt(5) - 65) * (1 / 24) + 0.5 / 24;
  } else {
    lon += 1;
    lat += 0.5;
  }
  return (lat: lat, lon: lon);
}

double distanceKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLon = rad(lon2 - lon1);
  final a = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

int mhzToHz(Object? v, {bool signed = false}) {
  final d = double.tryParse('${v ?? ''}'.trim().replaceAll(',', '.'));
  if (d == null) return 0;
  final hz = (d * 1e6).round();
  return signed ? hz : hz.abs();
}

int _int(Object? v, int def) => v is int ? v : int.tryParse('${v ?? ''}'.trim()) ?? def;

String _slug(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');

String _ascii(String s) => s
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe')
    .replaceAll('ü', 'ue')
    .replaceAll('Ä', 'Ae')
    .replaceAll('Ö', 'Oe')
    .replaceAll('Ü', 'Ue')
    .replaceAll('ß', 'ss')
    .replaceAll(RegExp(r'[^ -~]'), '');

String _fit(String s) {
  final a = _ascii(s);
  return (a.length > 16 ? a.substring(0, 16) : a).trim();
}

/// Einfaches CSV: Trennzeichen „;“ oder „,“ (nach der Kopfzeile), Anführungszeichen erlaubt.
List<List<String>> _csv(String text) {
  final lines = const LineSplitter().convert(text).where((l) => l.trim().isNotEmpty && !l.trimLeft().startsWith('#')).toList();
  if (lines.isEmpty) return [];
  final sep = lines.first.split(';').length > lines.first.split(',').length ? ';' : ',';
  List<String> split(String l) {
    final out = <String>[];
    final b = StringBuffer();
    var q = false;
    for (var i = 0; i < l.length; i++) {
      final ch = l[i];
      if (ch == '"') {
        if (q && i + 1 < l.length && l[i + 1] == '"') {
          b.write('"');
          i++;
        } else {
          q = !q;
        }
      } else if (ch == sep && !q) {
        out.add(b.toString().trim());
        b.clear();
      } else {
        b.write(ch);
      }
    }
    out.add(b.toString().trim());
    return out;
  }

  return lines.map(split).toList();
}
