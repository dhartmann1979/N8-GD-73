// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Betriebsart Amateurfunk / Freifunk und die Regeln des anmeldefreien Bands.
// Dieselben Regeln setzt die N8-Firmware um (docs/spec/betriebsart.md); CPS und Funkgerät müssen gleich entscheiden.
//
// Das GD-73 ist ein UHF-Gerät: anmeldefrei sendet es nur auf PMR446 (Vfg. 53/2020 der Bundesnetzagentur,
// ECC/DEC/(15)05 – 446,0–446,2 MHz, 16 Kanäle zu 12,5 kHz analog und digital (DMR Tier I), höchstens 500 mW ERP,
// nur Handfunkgeräte, kein Dauersenden).

/// Betriebsart des Funkgeräts.
enum Betriebsart {
  /// Amateurfunk: alle Frequenzen, die das Gerät kann. Auf den anmeldefreien Kanälen gelten trotzdem deren Grenzen.
  amateurfunk('AFU', 'Amateurfunk'),

  /// Freifunk: Senden nur auf PMR446, mit dessen Grenzen. Empfang überall.
  freifunk('FREI', 'Freifunk');

  final String short, label;
  const Betriebsart(this.short, this.label);
}

enum Modulation { fm, dmr }

/// Ein anmeldefreies Band.
class FreeBand {
  final String id, name;
  final List<int> channelsHz;
  final int widthHz;
  final int maxMw;
  final Set<Modulation> modes;
  final int maxTxSeconds;
  final String source;
  const FreeBand(this.id, this.name, this.channelsHz, this.widthHz, this.maxMw, this.modes,
      {this.maxTxSeconds = 180, required this.source});

  int get loHz => channelsHz.first - widthHz ~/ 2;
  int get hiHz => channelsHz.last + widthHz ~/ 2;
  bool inBand(int hz) => hz >= loHz && hz <= hiHz;
  int? channelOf(int hz) {
    final i = channelsHz.indexOf(hz);
    return i < 0 ? null : i + 1;
  }
}

final FreeBand pmr446 = FreeBand(
  'pmr446',
  'PMR446',
  [for (var i = 0; i < 16; i++) 446006250 + i * 12500],
  12500,
  500,
  const {Modulation.fm, Modulation.dmr},
  source: 'BNetzA Vfg. 53/2020',
);

final List<FreeBand> freeBands = [pmr446];

/// Was ein Gerät kann: Sendebereiche und Leistungsstufen.
class DeviceProfile {
  final String id, name;
  final List<(int, int)> txRangesHz;
  final List<int> powerLevelsMw; // aufsteigend
  final String note;
  const DeviceProfile(this.id, this.name, this.txRangesHz, this.powerLevelsMw, {this.note = ''});

  bool canTx(int hz) => txRangesHz.any((r) => hz >= r.$1 && hz <= r.$2);
  bool covers(FreeBand b) => canTx(b.channelsHz.first) && canTx(b.channelsHz.last);
}

const gd73a = DeviceProfile('gd73a', 'Radioddity GD-73A', [(406100000, 470000000)], [500, 2000],
    note: 'UHF 406,1–470 MHz, 2 W / 0,5 W');
const gd73e = DeviceProfile('gd73e', 'Radioddity GD-73E', [(446000000, 446200000)], [500],
    note: 'PMR446-Ausführung, fest 0,5 W');
const deviceProfiles = [gd73a, gd73e];

DeviceProfile deviceById(String id) => deviceProfiles.firstWhere((d) => d.id == id, orElse: () => gd73a);

/// Ergebnis der Prüfung einer Aussendung.
class TxDecision {
  final bool allowed;
  final int maxMw; // höchste erlaubte Leistung; 0 wenn gesperrt
  final int effectiveMw; // Leistung, die tatsächlich gesendet wird (höchste Stufe ≤ Wunsch und ≤ Grenze)
  final FreeBand? band;
  final String reason;
  const TxDecision(this.allowed, this.maxMw, this.effectiveMw, this.band, this.reason);

  bool get limited => band != null;
  @override
  String toString() => allowed ? 'erlaubt, $effectiveMw mW${band != null ? ' (${band!.name})' : ''}' : 'gesperrt: $reason';
}

FreeBand? freeBandOf(int hz) {
  for (final b in freeBands) {
    if (b.inBand(hz)) return b;
  }
  return null;
}

/// Prüft eine Aussendung auf [hz] mit [mode], Kanalbreite [widthHz] und gewünschter Leistung [wantMw].
TxDecision checkTx({
  required Betriebsart art,
  required DeviceProfile device,
  required int hz,
  required Modulation mode,
  int widthHz = 12500,
  required int wantMw,
}) {
  if (!device.canTx(hz)) {
    return TxDecision(false, 0, 0, null, 'Frequenz liegt außerhalb des Sendebereichs des ${device.name}');
  }
  final band = freeBandOf(hz);
  if (band == null) {
    if (art == Betriebsart.freifunk) {
      return const TxDecision(false, 0, 0, null, 'Freifunk: Senden nur auf den PMR446-Kanälen');
    }
    final eff = _levelAtMost(device, wantMw) ?? device.powerLevelsMw.first;
    return TxDecision(true, device.powerLevelsMw.last, eff, null, 'Amateurfunk');
  }
  // Im anmeldefreien Band gelten dessen Regeln in beiden Betriebsarten.
  final ch = band.channelOf(hz);
  if (ch == null) {
    return TxDecision(false, 0, 0, band, '${band.name}: nur auf den festen Kanälen');
  }
  if (widthHz != band.widthHz) {
    return TxDecision(false, 0, 0, band, '${band.name}: nur ${(band.widthHz / 1000).toString().replaceAll('.', ',')} kHz Kanalbreite');
  }
  if (!band.modes.contains(mode)) {
    return TxDecision(false, 0, 0, band, '${band.name}: ${mode.name.toUpperCase()} nicht erlaubt');
  }
  final limit = band.maxMw;
  final top = _levelAtMost(device, limit);
  if (top == null) {
    return TxDecision(false, 0, 0, band, '${band.name}: keine Leistungsstufe ≤ $limit mW');
  }
  final eff = _levelAtMost(device, wantMw < top ? wantMw : top) ?? top;
  return TxDecision(true, top, eff, band, '${band.name} Kanal $ch, höchstens $limit mW');
}

int? _levelAtMost(DeviceProfile d, int mw) {
  int? best;
  for (final l in d.powerLevelsMw) {
    if (l <= mw) best = l;
  }
  return best;
}

/// Leistungsstufen, die auf [hz] wählbar sind (für Leistungstaste und Kanal-Editor).
List<int> selectablePowerMw({required Betriebsart art, required DeviceProfile device, required int hz}) {
  final d = checkTx(art: art, device: device, hz: hz, mode: Modulation.fm, wantMw: 1 << 30);
  final dd = d.allowed
      ? d
      : checkTx(art: art, device: device, hz: hz, mode: Modulation.dmr, wantMw: 1 << 30);
  if (!dd.allowed) return const [];
  return device.powerLevelsMw.where((l) => l <= dd.maxMw).toList();
}

String formatMw(int mw) => mw >= 1000 ? '${(mw / 1000).toStringAsFixed(mw % 1000 == 0 ? 0 : 1).replaceAll('.', ',')} W' : '$mw mW';
String formatMHz(int hz, {int digits = 5}) => (hz / 1e6).toStringAsFixed(digits).replaceAll('.', ',');
