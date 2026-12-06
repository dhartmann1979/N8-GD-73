// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

TxDecision tx(Betriebsart a, int hz, {Modulation m = Modulation.fm, int w = 12500, int mw = 2000, bool border = false,
        DeviceProfile d = gd73a}) =>
    checkTx(art: a, device: d, hz: hz, mode: m, widthHz: w, wantMw: mw, border: border);

void main() {
  const afu = Betriebsart.amateurfunk, ff = Betriebsart.freifunk;

  test('Kanaltabellen', () {
    expect(pmr446.channelsHz.length, 16);
    expect(pmr446.channelsHz.first, 446006250);
    expect(pmr446.channelsHz.last, 446193750);
    expect(freenet.channelsHz.length, 6);
    expect(pmr446.loHz, 446000000);
    expect(pmr446.hiHz, 446200000);
  });

  group('Amateurfunk', () {
    test('70 cm frei mit voller Leistung', () {
      final d = tx(afu, 433500000);
      expect(d.allowed, isTrue);
      expect(d.effectiveMw, 2000);
      expect(d.limited, isFalse);
    });
    test('PMR446 auch im AFU-Modus höchstens 500 mW', () {
      final d = tx(afu, 446006250, mw: 2000);
      expect(d.allowed, isTrue);
      expect(d.effectiveMw, 500);
      expect(d.band, pmr446);
    });
    test('zwischen den PMR-Kanälen kein Senden', () {
      expect(tx(afu, 446010000).allowed, isFalse);
    });
    test('außerhalb des Gerätebereichs gesperrt', () {
      expect(tx(afu, 145500000).allowed, isFalse);
    });
  });

  group('Freifunk', () {
    test('70 cm gesperrt', () {
      final d = tx(ff, 433500000);
      expect(d.allowed, isFalse);
      expect(d.reason, contains('Freifunk'));
    });
    test('PMR446 FM und DMR mit 500 mW', () {
      expect(tx(ff, 446100000 + 6250, m: Modulation.dmr).effectiveMw, 500);
      expect(tx(ff, 446006250, m: Modulation.fm, mw: 500).allowed, isTrue);
    });
    test('25 kHz Kanalbreite gesperrt', () {
      expect(tx(ff, 446006250, w: 25000).allowed, isFalse);
    });
    test('GD-73E: nur 500 mW und nur PMR', () {
      expect(tx(ff, 446006250, d: gd73e).effectiveMw, 500);
      expect(tx(afu, 433500000, d: gd73e).allowed, isFalse);
    });
    test('Freenet mit einem VHF-Gerät: FM und DMR bis 1 W, Grenzstreifen 0,5 W', () {
      const vhf = DeviceProfile('vhf', 'VHF-Test', [(136000000, 174000000)], [250, 500, 1000, 5000]);
      expect(tx(ff, 149025000, d: vhf, mw: 5000).effectiveMw, 1000);
      expect(tx(ff, 149025000, d: vhf, m: Modulation.dmr, mw: 5000).effectiveMw, 1000);
      expect(tx(ff, 149025000, d: vhf, mw: 5000, border: true).effectiveMw, 500);
      expect(tx(ff, 149030000, d: vhf).allowed, isFalse);
    });
    test('Freenet mit GD-73: außerhalb des Sendebereichs', () {
      expect(gd73a.covers(freenet), isFalse);
      expect(gd73a.covers(pmr446), isTrue);
      expect(tx(ff, 149025000).allowed, isFalse);
    });
  });

  test('wählbare Leistungsstufen', () {
    expect(selectablePowerMw(art: afu, device: gd73a, hz: 433500000), [500, 2000]);
    expect(selectablePowerMw(art: afu, device: gd73a, hz: 446006250), [500]);
    expect(selectablePowerMw(art: ff, device: gd73a, hz: 433500000), isEmpty);
  });
}
