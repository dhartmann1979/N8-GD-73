// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Gegenstück zur N8-GD-73-Sonde (firmware/sonde): Speicher und Register des laufenden GD-73 über USB lesen und
// schreiben. Damit finden wir am Gerät, an welchen Pins Tasten, LEDs, Display und RF-Chip hängen.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'libusb.dart';

const int sondeVid = 0x1209; // pid.codes
const int sondePid = 0x0001; // Test-PID für die Entwicklung
const int sondeEpOut = 0x02, sondeEpIn = 0x81;

/// Befehlsnummern, wie in firmware/sonde/sonde.c.
abstract final class SondeCmd {
  static const info = 1, read32 = 2, write32 = 3, read8 = 4, clocks = 5;
}

class SondeException implements Exception {
  final String message;
  SondeException(this.message);
  @override
  String toString() => message;
}

/// Übertragungsweg zur Sonde: ein Paket hin, eines zurück. In Tests ein Simulator.
abstract class SondeLink {
  Future<void> send(Uint8List data);
  Future<Uint8List> receive({int timeoutMs = 1000});
  Future<void> close();
}

class UsbSondeLink implements SondeLink {
  final UsbDevice _dev;
  UsbSondeLink._(this._dev);

  /// Sucht ein GD-73, auf dem die Sonde läuft. Null, wenn keins angeschlossen ist.
  static UsbSondeLink? find({String? libusbPath}) {
    final d = UsbDevice.open(LibUsb.open(libusbPath), sondeVid, sondePid);
    return d == null ? null : UsbSondeLink._(d);
  }

  @override
  Future<void> send(Uint8List data) async => _dev.write(sondeEpOut, data);
  @override
  Future<Uint8List> receive({int timeoutMs = 1000}) async => _dev.read(sondeEpIn, max: 64, timeoutMs: timeoutMs);
  @override
  Future<void> close() async => _dev.close();
}

/// Startschritte der Sonde (ab 0.3), wie `stage` in firmware/sonde/sonde.c.
const Map<int, String> sondeStages = {
  0: 'vor main',
  1: 'main erreicht',
  2: 'USB-Takt an',
  3: 'USB-Pad eingestellt',
  4: 'USB-Kern zurückgesetzt (ab 0.11: übernommen)',
  5: 'am Bus angemeldet',
  6: 'vom Rechner aufgezählt',
  7: 'konfiguriert',
};

class SondeInfo {
  final int version, usbId, devStatus, clockGates, pad;
  final String text;

  /// Ab 0.3: Zahl der CPU-Ausnahmen seit dem Einschalten, Startschritt jetzt und bei der letzten Ausnahme, deren
  /// Nummer (PSR-VEC) und Adresse (EPC). Vor 0.3 alles 0.
  final int faults, stage, faultStage, faultVector, faultPc;

  /// Ab 0.4: PCGCCTL (Takt-Schlafbits des USB-Kerns), wie der Bootloader es hinterließ. Vorher -1.
  final int pcgcctlBoot;
  SondeInfo(this.version, this.usbId, this.devStatus, this.clockGates, this.pad, this.text,
      {this.faults = 0,
      this.stage = 0,
      this.faultStage = 0,
      this.faultVector = 0,
      this.faultPc = 0,
      this.pcgcctlBoot = -1});
  String get versionText => '${version >> 8}.${version & 0xFF}';

  /// Eine Zeile zu den Ausnahmen, leer vor 0.3.
  String get faultText {
    if (version < 3) return '';
    if (faults == 0) return 'Keine CPU-Ausnahme seit dem Start.';
    String h(int v) => '0x${v.toRadixString(16).padLeft(8, '0').toUpperCase()}';
    return '$faults CPU-Ausnahme(n), zuletzt Nummer $faultVector bei ${h(faultPc)} '
        '(Schritt $faultStage: ${sondeStages[faultStage] ?? '?'}). USB läuft seither im vorsichtigen Modus.';
  }
}

/// GPIO-Bänke des HR_C7000 (DesignWare APB GPIO): Pin-Index 0–31 Bank A, 32–63 B, 64–95 C.
const Map<String, int> gpioBanks = {'A': 0x14020000, 'B': 0x14100000, 'C': 0x14110000};

/// Bedeutung der 8 Datenbits, die Sonde 0.7 vor dem USB-Start über den Pull-up morst (Bit 0 zuerst).
const List<String> sondeMorseBits = [
  'USB-Kern erreichbar (GSNPSID)',
  'Systemtakt vom Quarz',
  'PLL eingerastet',
  'Kern-Reset fertig (PHY-Takt läuft)',
  'AHB des Kerns frei',
  'USB-Teiler = 6',
  'PCGCCTL vom Bootloader gesetzt',
  'PHY-Takt-Freigabe beim Start an',
];

/// Die gemorsten Bits als Text, etwa „USB-Kern erreichbar: ja, …“.
String morseText(int bits) =>
    [for (var i = 0; i < 8; i++) '${sondeMorseBits[i]}: ${(bits >> i) & 1 == 1 ? 'ja' : 'nein'}'].join(', ');

/// Takt-Register des HR_C7000 aus Sicht der Sonde (ab 0.5), Befehl 5.
class SondeTakt {
  final List<int> w; // Aktion, CTRL, PLL, DIV, USB, GATES beim Start; CTRL, PLL, USB jetzt; ab 0.6 DCTL, NAK, SETUP
  SondeTakt(this.w);
  int get action => w[0];

  static int vcoKhz(int pll) {
    final ref = (pll >> 18) & 0x3F, fb = (pll >> 6) & 0xFFF;
    return ref == 0 ? 0 : 24000 * fb ~/ ref;
  }

  /// USB-Takt in kHz aus PLL-Wort und Teiler: VCO / 2 / (n + 1).
  static int usbKhz(int pll, int usb) => vcoKhz(pll) ~/ 2 ~/ ((usb & 0x1F) + 1);

  /// Ab 0.12 (Byte 63 der Antwort = 12): Takt wie die Originalfirmware, keine Takt-Suche mehr.
  bool get wieOriginal => w.length >= 15 && (w[14] >> 24) == 12;

  String get aktionText => wieOriginal
      ? '${action & 1 == 1 ? 'Takt wie die Originalfirmware eingestellt (168 MHz, USB 48 MHz)' : 'Takt lief schon wie in der Originalfirmware, nichts geändert'}'
          '${action & 0x80 != 0 ? ', PLL rastete NICHT ein' : ''}'
          '${action & 0x40 != 0 ? ', Umschaltung auf den PLL nicht bestätigt' : ''}'
          ', alle Taktfreigaben an'
      : w.length >= 15 ? 'Takt-Suche' : switch (action & 0x7F) {
        0 => 'nichts geändert',
        1 => 'PLL aus dem Quarzbetrieb gestartet',
        2 => 'nur USB-Teiler gesetzt',
        3 => 'PLL neu eingestellt',
        _ => 'unbekannt',
      } +
      (action & 0x80 != 0 ? ', PLL rastete NICHT ein' : '');

  String text() {
    String h(int v) => '0x${v.toRadixString(16).padLeft(8, '0').toUpperCase()}';
    final quarz = (w[1] & 0xC) == 0xC;
    return [
      'Beim Start: CTRL ${h(w[1])} (${quarz ? 'Quarz' : 'PLL'}${w[1] & (1 << 31) != 0 ? ', eingerastet' : ''}), '
          'PLL ${h(w[2])} (VCO ${vcoKhz(w[2]) ~/ 1000} MHz), DIV ${h(w[3])}, USB ${h(w[4])} '
          '(USB-Takt ${(usbKhz(w[2], w[4]) / 1000).toStringAsFixed(1)} MHz), Freigaben ${h(w[5])}',
      'Sonde: $aktionText',
      'Jetzt: CTRL ${h(w[6])}, PLL ${h(w[7])}, USB ${h(w[8])} (USB-Takt ${(usbKhz(w[7], w[8]) / 1000).toStringAsFixed(1)} MHz)',
      if (w.length >= 12)
        'USB: DCTL beim Start ${h(w[9])}${w[9] & 0xC != 0 ? ' (globales NAK gesetzt!)' : ''}, globales NAK ${w[10]}× gelöscht, '
            '${w[11]} SETUP-Pakete verarbeitet',
      if (w.length >= 13) 'Selbstdiagnose (ab 0.7): ${morseText(w[12])}',
      if (wieOriginal) 'Gültige Gerätebeschreibungs-Anfragen: ${(w[14] >> 16) & 0xFF}',
      if (w.length >= 15 && !wieOriginal)
        'Takt-Suche (ab 0.10): Versuch ${w[14] & 0xFF} von ${(w[14] >> 8) & 0xFF}, ${(w[14] >> 16) & 0xFF} gültige Anfragen, '
            'CPU ${(w[0] & 0x40) != 0 ? 'auf dem Quarz' : 'auf dem PLL'}',
      if (w.length >= 14) 'GGPIO (USB-Pad) beim Start: ${h(w[13])}${(w[13] >> 17) & 3 != 0 ? ' (Pad im Suspend!)' : ''}${w[13] & (1 << 16) != 0 ? ' (Pad abgeschaltet!)' : ''}',
    ].join('\n');
  }
}

/// Ein Blick auf alle GPIO: Ausgangswert (DR), Richtung (DDR, 1 = Ausgang) und Pegel am Pin (EXT_PORTA).
class GpioSnapshot {
  final Map<String, ({int dr, int ddr, int ext})> banks;
  GpioSnapshot(this.banks);

  /// Pins, deren Pegel sich gegenüber [vorher] geändert hat, als „PTB13 (45): 1 → 0, Eingang“.
  List<String> changes(GpioSnapshot vorher) {
    final out = <String>[];
    var base = 0;
    for (final name in gpioBanks.keys) {
      final a = vorher.banks[name]!, b = banks[name]!;
      final diff = (a.ext ^ b.ext) | (a.dr ^ b.dr) | (a.ddr ^ b.ddr);
      for (var bit = 0; bit < 32; bit++) {
        if (diff & (1 << bit) == 0) continue;
        final was = (a.ext >> bit) & 1, now = (b.ext >> bit) & 1;
        final dir = (b.ddr >> bit) & 1 == 1 ? 'Ausgang' : 'Eingang';
        final drTxt = ((a.dr ^ b.dr) >> bit) & 1 == 1 ? ', DR ${(a.dr >> bit) & 1} → ${(b.dr >> bit) & 1}' : '';
        final ddrTxt = ((a.ddr ^ b.ddr) >> bit) & 1 == 1 ? ', Richtung geändert' : '';
        out.add('PT$name$bit (${base + bit}): $was → $now, $dir$drTxt$ddrTxt');
      }
      base += 32;
    }
    return out;
  }

  String table() {
    String h(int v) => '0x${v.toRadixString(16).padLeft(8, '0').toUpperCase()}';
    return [
      for (final e in banks.entries) 'GPIO ${e.key}: DR ${h(e.value.dr)}  DDR ${h(e.value.ddr)}  Pegel ${h(e.value.ext)}'
    ].join('\n');
  }
}

class Sonde {
  final SondeLink link;
  int _seq = 0;
  Sonde(this.link);

  /// Ein beliebiger Befehl (z. B. die Codeplug-Befehle der N8-Firmware); [timeoutMs] gesamt.
  Future<Uint8List> command(int cmd, List<int> args, {int timeoutMs = 5000}) => _call(cmd, args, timeoutMs: timeoutMs);

  Future<Uint8List> _call(int cmd, List<int> args, {int timeoutMs = 5000}) async {
    final seq = _seq = (_seq + 1) & 0xFF;
    await link.send(Uint8List.fromList([cmd, seq, 0, 0, ...args]));
    for (var i = 0; i < (timeoutMs + 999) ~/ 1000; i++) {
      final r = await link.receive(timeoutMs: 1000);
      if (r.length < 4) continue;
      if (r[0] != cmd || r[1] != seq) continue; // Antwort auf eine ältere Anfrage
      if (r[2] != 0) throw SondeException('Sonde meldet Fehler ${r[2]} bei Befehl $cmd');
      return Uint8List.sublistView(r, 4);
    }
    throw SondeException('Keine Antwort der Sonde auf Befehl $cmd');
  }

  static List<int> _u32(int v) => [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];
  static int _get32(List<int> b, int o) => b[o] | b[o + 1] << 8 | b[o + 2] << 16 | b[o + 3] << 24;

  Future<SondeInfo> info() async {
    final r = await _call(SondeCmd.info, const []);
    if (r.length < 16) throw SondeException('Antwort zu kurz');
    final version = r[0] | r[1] << 8;
    // Ab Version 0.2 steht GGPIO (USB-Pad) vor dem Text, ab 0.3 zusätzlich drei Worte zu Ausnahmen
    final textAt = version >= 4 ? 36 : version >= 3 ? 32 : version >= 2 ? 20 : 16;
    if (r.length < textAt) throw SondeException('Antwort zu kurz');
    final t = r.sublist(textAt);
    final z = t.indexOf(0);
    final f = version >= 3 ? _get32(r, 20) : 0;
    return SondeInfo(version, _get32(r, 4), _get32(r, 8), _get32(r, 12), version >= 2 ? _get32(r, 16) : 0,
        ascii.decode(z < 0 ? t : t.sublist(0, z), allowInvalid: true),
        faults: f & 0xFFFF,
        stage: (f >> 16) & 0xFF,
        faultStage: (f >> 24) & 0xFF,
        faultVector: version >= 3 ? _get32(r, 24) : 0,
        faultPc: version >= 3 ? _get32(r, 28) : 0,
        pcgcctlBoot: version >= 4 ? _get32(r, 32) : -1);
  }

  /// [count] Worte ab [addr] lesen (beliebig viele, in Stücken zu 14).
  Future<List<int>> read32(int addr, [int count = 1]) async {
    if (addr & 3 != 0) throw SondeException('Adresse muss durch 4 teilbar sein');
    final out = <int>[];
    while (out.length < count) {
      final n = (count - out.length).clamp(1, 14);
      final r = await _call(SondeCmd.read32, [..._u32(addr + 4 * out.length), n]);
      for (var i = 0; i < n; i++) {
        out.add(_get32(r, 4 * i));
      }
    }
    return out;
  }

  /// [count] Bytes ab [addr] lesen (in Stücken zu 60).
  Future<Uint8List> read8(int addr, int count) async {
    final b = BytesBuilder();
    while (b.length < count) {
      final n = (count - b.length).clamp(1, 60);
      b.add(await _call(SondeCmd.read8, [..._u32(addr + b.length), n]));
    }
    return b.toBytes();
  }

  /// Wort schreiben; mit [mask] nur diese Bits. Liefert den alten und den neuen Wert.
  Future<({int old, int now})> write32(int addr, int value, {int mask = 0xFFFFFFFF}) async {
    if (addr & 3 != 0) throw SondeException('Adresse muss durch 4 teilbar sein');
    final r = await _call(SondeCmd.write32, [..._u32(addr), ..._u32(value), ..._u32(mask)]);
    return (old: _get32(r, 0), now: _get32(r, 4));
  }

  /// Ab 0.5: Takt beim Start (wie der Bootloader ihn hinterließ) und was die Sonde daran änderte.
  Future<SondeTakt> takt() async {
    final r = await _call(SondeCmd.clocks, const []);
    if (r.length < 36) throw SondeException('Antwort zu kurz');
    return SondeTakt([for (var i = 0; i < r.length ~/ 4 && i < 15; i++) _get32(r, 4 * i)]);
  }

  Future<GpioSnapshot> gpio() async {
    final m = <String, ({int dr, int ddr, int ext})>{};
    for (final e in gpioBanks.entries) {
      final dd = await read32(e.value, 2);
      final ext = (await read32(e.value + 0x50))[0];
      m[e.key] = (dr: dd[0], ddr: dd[1], ext: ext);
    }
    return GpioSnapshot(m);
  }
}

/// Ist unter Linux ein USB-Gerät mit [vid]/[pid] angesteckt? Unterscheidet „nicht da“ von „da, aber kein Zugriff“
/// (libusb meldet beides gleich). Auf anderen Systemen null.
bool? usbPresent(int vid, int pid) {
  if (!Platform.isLinux) return null;
  final d = Directory('/sys/bus/usb/devices');
  if (!d.existsSync()) return null;
  String h(int v) => v.toRadixString(16).padLeft(4, '0');
  for (final e in d.listSync()) {
    try {
      final v = File('${e.path}/idVendor').readAsStringSync().trim();
      final p = File('${e.path}/idProduct').readAsStringSync().trim();
      if (v == h(vid) && p == h(pid)) return true;
    } on FileSystemException {
      continue;
    }
  }
  return false;
}

/// Was beim Einschalten ohne PTT am USB hängt, als Hinweis für die Fehlersuche (nur Linux).
String sondeDiagnose() {
  final sonde = usbPresent(sondeVid, sondePid);
  if (sonde == null) return '';
  if (sonde) {
    return 'Die Sonde ist angesteckt (1209:0001), aber der Zugriff fehlt. Unter Linux die udev-Regel neu einrichten: '
        'sudo packaging/linux/install-udev.sh, dann das USB-Kabel neu stecken.';
  }
  if (usbPresent(0x1206, 0x0227) == true) {
    return 'Am USB hängt der Bootloader (1206:0227), nicht die Sonde. Entweder ist das Funkgerät mit PTT eingeschaltet '
        'oder der Bootloader hat die Sonde nicht gestartet.';
  }
  return 'Am USB ist weder die Sonde noch der Bootloader zu sehen. dmesg zeigt, ob sich überhaupt etwas meldet.';
}

/// Adresse oder Zahl aus Text: 0x… hexadezimal, sonst dezimal.
int parseZahl(String s) {
  final t = s.trim().toLowerCase().replaceAll('_', '');
  final v = t.startsWith('0x') ? int.tryParse(t.substring(2), radix: 16) : int.tryParse(t);
  if (v == null) throw FormatException('Keine Zahl: $s');
  return v;
}

/// Bereiche, in die `schreiben` ohne --force darf: die Peripherie des HR_C7000 (0x11000000–0x1415FFFF). Der
/// Programm-Flash und das RAM der Sonde sind tabu.
bool schreibenErlaubt(int addr) => addr >= 0x11000000 && addr < 0x14160000;

/// Was nach einem Startversuch (Befehl 0x33 oder Einschalten) am USB passiert, aus wiederholten Blicken auf
/// /sys/bus/usb (nur Linux). Jeder Eintrag: Zeit seit dem Start der Beobachtung und was sich geändert hat.
class UsbVerlauf {
  final List<({Duration at, String what})> events = [];
  bool loaderGone = false, sondeSeen = false;

  /// Kurzurteil für Mensch und Protokoll.
  String get urteil {
    if (sondeSeen) {
      return 'Die Sonde hat sich gemeldet (1209:0001): Das Abbild im Flash ist gut, der Bootloader springt hinein.';
    }
    if (loaderGone) {
      return 'Der Bootloader ist vom USB verschwunden, die Sonde kam aber nicht. Der Sprung fand statt; die Sonde '
          'läuft dann nicht an oder bringt USB nicht hoch.';
    }
    return 'Der Bootloader blieb am USB (1206:0227). Er hat den Startbefehl nicht ausgeführt.';
  }
}

/// Beobachtet [dauer] lang alle [schritt], ob Bootloader (1206:0227) und Sonde (1209:0001) am USB hängen.
/// Null auf Systemen ohne /sys/bus/usb.
Future<UsbVerlauf?> beobachteUsb(
  Duration dauer, {
  Duration schritt = const Duration(milliseconds: 100),
  void Function(Duration at, String what)? onEvent,
}) async {
  if (usbPresent(0x1206, 0x0227) == null) return null;
  final v = UsbVerlauf();
  final sw = Stopwatch()..start();
  bool? loader, sonde;
  while (sw.elapsed < dauer) {
    final l = usbPresent(0x1206, 0x0227) ?? false, s = usbPresent(sondeVid, sondePid) ?? false;
    void ev(String what) {
      v.events.add((at: sw.elapsed, what: what));
      onEvent?.call(sw.elapsed, what);
    }

    if (l != loader) {
      ev(l ? 'Bootloader 1206:0227 am USB' : 'Bootloader 1206:0227 weg');
      if (!l && loader == true) v.loaderGone = true;
      loader = l;
    }
    if (s != sonde) {
      ev(s ? 'Sonde 1209:0001 am USB' : 'Sonde 1209:0001 nicht (mehr) am USB');
      if (s) v.sondeSeen = true;
      sonde = s;
    }
    if (v.sondeSeen) break;
    await Future<void>.delayed(schritt);
  }
  return v;
}
