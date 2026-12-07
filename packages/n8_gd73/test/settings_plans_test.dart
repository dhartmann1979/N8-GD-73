// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

void main() {
  group('Grundeinstellungen', () {
    Grundeinstellungen beispiel() => Grundeinstellungen(
        betriebsart: Betriebsart.freifunk, rufzeichen: 'DL1ABC', dmrId: 2621234,
        startzeile2: 'Minden', leistungMw: 500, squelch: 5, voxStufe: 2, totSekunden: 120, sprache: 'en',
        farbcode: 7, zeitschlitz: 2, tastenton: false);

    test('JSON-Datei hin und zurück', () {
      final g = beispiel();
      final r = Grundeinstellungen.fromFile(g.toFile(name: 'Test'));
      expect(r.name, 'Test');
      expect(r.settings.toJson(), g.toJson());
    });
    test('fremde Datei wird abgelehnt', () {
      expect(() => Grundeinstellungen.fromFile('{"format":"x"}'), throwsFormatException);
    });
    test('Block: 128 Byte, Magie, CRC, hin und zurück', () {
      final b = beispiel().toBlock();
      expect(b.length, 128);
      expect(ascii.decode(b.sublist(0, 4)), 'N8S1');
      expect(b[5] & 1, 1); // Freifunk
      expect(b[5] & 2, 0); // reserviert
      expect(b[5] & 4, 0); // Tastenton aus
      expect(Grundeinstellungen.fromBlock(b).toJson(), beispiel().toJson());
    });
    test('Block mit Bitfehler wird abgelehnt', () {
      final b = Uint8List.fromList(beispiel().toBlock());
      b[20] ^= 1;
      expect(() => Grundeinstellungen.fromBlock(b), throwsFormatException);
    });
    test('CRC-16/CCITT-FALSE Prüfwert', () {
      expect(crc16Ccitt(ascii.encode('123456789')), 0x29B1);
    });
    test('Prüfung findet Fehler', () {
      final g = Grundeinstellungen(rufzeichen: 'dl1abc', leistungMw: 1000, dmrId: 1 << 25, startzeile1: 'Grüße');
      final e = g.pruefen();
      expect(e.length, 4);
      expect(() => g.toBlock(), throwsFormatException);
    });
    test('GD-73E im AFU-Modus ist ein Fehler, kein Freenet mehr', () {
      expect(Grundeinstellungen(device: 'gd73e').pruefen(), isNotEmpty);
      expect(Grundeinstellungen().hinweise().any((h) => h.contains('Freenet')), isFalse);
      expect(builtinFrequenzplaene().any((p) => p.id == 'freenet'), isFalse);
      expect(bandplanN8.segmente.any((s) => s.band == 'Freenet'), isFalse);
    });
    test('alle Voreinstellungen sind gültig', () {
      for (final v in voreinstellungen) {
        expect(v.bauen().pruefen(), isEmpty, reason: v.id);
      }
    });
  });

  group('Pläne', () {
    test('mitgelieferte Frequenzpläne', () {
      final p = builtinFrequenzplaene();
      final dmr446 = p.firstWhere((x) => x.id == 'pmr446-dmr');
      expect(dmr446.kanaele.length, 16);
      final g = Grundeinstellungen(betriebsart: Betriebsart.freifunk);
      expect(dmr446.kanaele.every((k) => k.pruefen(g).allowed), isTrue);
      final simplex = p.firstWhere((x) => x.id == '70cm-simplex');
      expect(simplex.kanaele.any((k) => k.name == 'Anruf 433.5'), isTrue);
      expect(simplex.kanaele.every((k) => !k.pruefen(g).allowed), isTrue);
    });
    test('Bandplan-Import JSON und CSV', () {
      final j = parseBandplan(jsonEncode(bandplanN8.toJson()));
      expect(j.segmente.length, bandplanN8.segmente.length);
      expect(j.segmente.last.loHz, 446000000);
      final c = parseBandplan('band;von;bis;nutzung;betriebsart;senden\n70 cm;433,4;433,6;Simplex;FM;ja\n70 cm;435;438;Sat;alle;nein\n',
          fallbackName: 'Mein Plan');
      expect(c.name, 'Mein Plan');
      expect(c.segmente[0].hiHz, 433600000);
      expect(c.segmente[1].tx, isFalse);
    });
    test('Frequenzplan-Import CSV und JSON', () {
      final c = parseFrequenzplan('name;rx;tx;mode;cc;ts;ctcss;tg\nOV-Runde;433,525;;fm;;;67,0;\nDMR;439,4;431,8;dmr;3;2;;262\n',
          fallbackName: 'OV');
      expect(c.kanaele.length, 2);
      expect(c.kanaele[0].txHz, 433525000);
      expect(c.kanaele[0].ctcss, '67,0');
      expect(c.kanaele[1].mode, Modulation.dmr);
      expect(c.kanaele[1].farbcode, 3);
      final j = parseFrequenzplan(jsonEncode(c.toJson()));
      expect(j.kanaele[1].sprechgruppe, 262);
    });
    test('repeatermap.de: tx ist die Ausgabe des Relais', () {
      final r = parseRepeatermap(jsonEncode({
        'relais': [
          {'call': 'DB0XY', 'qth': 'Minden', 'locator': 'JO42NG', 'rx': '431.0', 'tx': '438.6', 'mode': 'FM', 'ctcss': '71.9'},
          {'call': 'DM0ABC', 'qth': 'Bielefeld', 'lat': 52.02, 'lon': 8.53, 'rx': '430.9375', 'tx': '439.3375', 'mode': 'DMR', 'cc': '1'},
          {'call': 'DB0DSTAR', 'rx': '430.1', 'tx': '439.5', 'mode': 'DSTAR'},
        ]
      }));
      expect(r.length, 2);
      expect(r[0].rxHz, 438600000);
      expect(r[0].txHz, 431000000);
      expect(r[0].ablageHz, -7600000);
      expect(r[1].kanaele().length, 2);
      expect(parseRelaisDatei(jsonEncode({'relais': []})), isEmpty);
    });
    test('RadioID.net und CHIRP', () {
      final r = parseRadioIdRptrs(jsonEncode({
        'rptrs': [
          {'callsign': 'DB0XX', 'frequency': '439.1000', 'offset': '-7.600', 'color_code': 1,
            'talkgroups': [{'talkgroup': 262, 'timeslot': 1, 'description': 'DL'}]}
        ]
      }));
      expect(r.single.txHz, 431500000);
      expect(r.single.kanaele().first.sprechgruppe, 262);
      final c = parseChirpCsv('Location,Name,Frequency,Duplex,Offset,Tone,rToneFreq,Mode,Comment\n1,DB0AB,438.775,-,7.6,Tone,67.0,FM,Ort\n');
      expect(c.single.txHz, 431175000);
      expect(c.single.ctcss, '67.0');
    });
    test('repeatermap.de: Umkreissuche nach Locator', () {
      String row(String call, String rx, String tx, String mode, String qth, String loc, String km) =>
          '<tr><td><a href="detail.php?callsign=$call">$call</a></td><td><a href="index.php?qrg=$rx#9/51.7652/9.3702">$rx</a></td>'
          '<td><a href="index.php?qrg=$tx#9/51.7652/9.3702">$tx</a></td><td>$mode</td><td>$qth</td><td>$loc</td><td>$km</td>'
          '<td class="text-center"><a href="index.php#12/51.7652/9.3702"><span></span></a></td></tr>';
      final html = '<html><table><thead><tr><th>Rufzeichen</th><th>RX (MHz)</th><th>TX (MHz)</th><th>Mode</th><th>QTH</th>'
          '<th>Locator</th><th>Entfernung (km)</th><th>Karte</th></tr></thead><tbody>'
          '${row('DB0AA', '431.68750', '439.28750', 'FM', 'Höxter &amp; Umgebung', 'JO41QS', '11.8')}'
          '${row('DB0AA', '430.41250', '439.81250', 'DMR', 'Höxter', 'JO41QS', '11.8')}'
          '${row('DB0AA', '430.41250', '439.81250', 'C4FM', 'Höxter', 'JO41QS', '11.8')}'
          '</tbody></table></html>';
      final r = parseRelaisDatei(html);
      expect(r.length, 2);
      expect(r[0].rxHz, 439287500);
      expect(r[0].txHz, 431687500);
      expect(r[0].qth, 'Höxter & Umgebung');
      expect(r[0].entfernungKm, 11.8);
      expect(r[0].position!.lat, closeTo(51.7652, 1e-6));
      expect(r[1].mode, Modulation.dmr);
      expect(filterRelais(r, device: gd73a, locator: 'JO41OR', radiusKm: 20).length, 2);
      expect(repeatermapSucheUrl(' jo41or'), 'https://repeatermap.de/search.php?q=JO41OR');
    });

    test('repeatermap.de: Umkreissuche (aroundme.php), echte Seite um JO41OR', () {
      final html = File('test/data/repeatermap-umkreis.html').readAsStringSync();
      final r = parseRelaisDatei(html);
      // 51 Einträge, davon FM und DMR
      expect(r.length, 38);
      final hx = r.firstWhere((x) => x.call == 'DB0HX' && x.mode == Modulation.fm);
      expect(hx.rxHz, 439287500);
      expect(hx.txHz, 431687500);
      expect(hx.locator, 'JO41QS');
      expect(hx.entfernungKm, 7.3);
      expect(hx.bemerkung, 'Echolink #438372');
      expect(hx.position, isNotNull);
      expect(r.firstWhere((x) => x.call == 'DB0HOL' && x.mode == Modulation.fm).ctcss, '88.5');
      expect(r.firstWhere((x) => x.call == 'DB0HOL' && x.mode == Modulation.dmr).farbcode, 1);
      expect(r.firstWhere((x) => x.call == 'DB0PBS' && x.mode == Modulation.fm).ctcss, '136.5');
      expect(r.firstWhere((x) => x.call == 'DB0TM' && x.mode == Modulation.fm).ctcss, '123.0');
      expect(r.firstWhere((x) => x.call == 'DB0KB').ctcss, '', reason: 'Rufton 1750 Hz ist kein CTCSS');
      expect(r.firstWhere((x) => x.call == 'DB0NHM').ctcss, '');
      expect(r.firstWhere((x) => x.call == 'DB0SHG' && x.rxHz == 438987500).ctcss, '82.5');
      // Das GD-73A kann nur 70 cm
      final passend = filterRelais(r, device: gd73a);
      expect(passend.every((x) => x.rxHz > 400000000), isTrue);
      expect(passend.length, lessThan(r.length));
    });

    test('repeatermap.de: Adresse der Umkreissuche, Radius auf die Stufen der Seite', () {
      final u = repeatermapUmkreisUrl(51.729, 9.458, radiusKm: 60);
      expect(u, 'https://repeatermap.de/aroundme.php?step=2&lat=51.729000&lon=9.458000&radius_km=100'
          '&modes%5B%5D=FM&modes%5B%5D=DMR&bands%5B%5D=70cm');
      expect(Uri.parse(u).queryParametersAll['modes[]'], ['FM', 'DMR']);
      expect(repeatermapRadius(10), 25);
      expect(repeatermapRadius(300), 150);
      expect(ctcssAusText('FM CTCSS 88,5 Hz + FM, 1750Hz  + DMR CC1'), '88.5');
      expect(ctcssAusText('TX-seitiger Subton von 67 Hz erforderlich'), '67.0');
      expect(ctcssAusText('ID: 262370 / BM262 mit D+ als TG9262'), '');
      expect(farbcodeAusText('DMRplus Netz, Color Code CC3'), 3);
      expect(farbcodeAusText('BM TS2 TG26345'), isNull);
    });

    test('Locator und Umkreisfilter', () {
      final p = locatorToLatLon('JO42NG')!;
      expect(p.lat, closeTo(52.27, 0.05));
      expect(p.lon, closeTo(9.125, 0.05));
      final list = [
        const Relais(call: 'NAH', rxHz: 438600000, txHz: 431000000, locator: 'JO42NG'),
        const Relais(call: 'FERN', rxHz: 438600000, txHz: 431000000, locator: 'JN58TD'),
        const Relais(call: 'VHF', rxHz: 145600000, txHz: 145000000, locator: 'JO42NG'),
      ];
      final f = filterRelais(list, device: gd73a, locator: 'JO42NF', radiusKm: 50);
      expect(f.map((r) => r.call), ['NAH']);
    });
  });
}
