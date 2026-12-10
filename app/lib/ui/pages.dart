// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_gd73/n8_gd73.dart';

import '../src/state.dart';
import 'flash_display.dart';
import 'theme.dart';

String hex32(int v) => '0x${v.toRadixString(16).toUpperCase().padLeft(8, '0')}';

/// Seitenrahmen: Titel, Blöcke über die ganze Breite, symmetrisch in zwei Spalten wenn Platz ist
class N8Page extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const N8Page({super.key, required this.title, required this.children});
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 16), child: c),
        ],
      );
}

/// Zwei gleich hohe Blöcke nebeneinander (untereinander bei schmalem Fenster). Misst beide Blöcke wirklich aus und
/// streckt sie auf die größere Höhe – IntrinsicHeight verschätzt sich bei Eingabefeldern.
class N8Pair extends StatelessWidget {
  final Widget a, b;
  const N8Pair(this.a, this.b, {super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => c.maxWidth < 900
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 16), b])
            : _EqualRow(gap: 16, children: [a, b]),
      );
}

class _EqualRow extends MultiChildRenderObjectWidget {
  final double gap;
  const _EqualRow({required this.gap, required super.children});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderEqualRow(gap);
  @override
  void updateRenderObject(BuildContext context, _RenderEqualRow r) => r.gap = gap;
}

class _EqualRowData extends ContainerBoxParentData<RenderBox> {}

class _RenderEqualRow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _EqualRowData>, RenderBoxContainerDefaultsMixin<RenderBox, _EqualRowData> {
  double _gap;
  _RenderEqualRow(this._gap);
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _EqualRowData) child.parentData = _EqualRowData();
  }

  @override
  void performLayout() {
    final n = childCount;
    final w = (constraints.maxWidth - _gap * (n - 1)) / n;
    var h = 0.0;
    var child = firstChild;
    while (child != null) {
      child.layout(BoxConstraints(minWidth: w, maxWidth: w), parentUsesSize: true);
      if (child.size.height > h) h = child.size.height;
      child = childAfter(child);
    }
    var x = 0.0;
    child = firstChild;
    while (child != null) {
      child.layout(BoxConstraints.tightFor(width: w, height: h), parentUsesSize: true);
      (child.parentData as _EqualRowData).offset = Offset(x, 0);
      x += w + _gap;
      child = childAfter(child);
    }
    size = constraints.constrain(Size(constraints.maxWidth, h));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class KV extends StatelessWidget {
  final String k, v;
  final Color? color;
  const KV(this.k, this.v, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 170, child: Text(k, style: const TextStyle(color: n8Dim))),
          Expanded(child: SelectableText(v, style: TextStyle(color: color))),
        ]),
      );
}

const updateSteps = [
  'Funkgerät ausschalten und das USB-Kabel abziehen.',
  'PTT gedrückt halten und das Funkgerät einschalten. Die rote LED leuchtet.',
  'Tasten loslassen und das Funkgerät mit einem USB-Kabel (USB-A auf Micro-USB) an den Rechner anschließen.',
];

Widget updateModeBlock() => N8Block(
      title: 'Update-Modus',
      icon: Icons.power_settings_new,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < updateSteps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(radius: 11, backgroundColor: n8Blue, child: Text('${i + 1}', style: const TextStyle(fontSize: 12, color: Colors.black))),
              const SizedBox(width: 10),
              Expanded(child: Text(updateSteps[i])),
            ]),
          ),
        const SizedBox(height: 6),
        if (Platform.isWindows)
          const N8Note('Windows braucht für das Funkgerät einmalig den WinUSB-Treiber. Im Update-Modus mit Zadig '
              '(zadig.akeo.ie) für „USB-Gerät 1206:0227“ WinUSB installieren.'),
        if (Platform.isLinux)
          const N8Note('Linux: Damit der Flasher ohne root auf das Funkgerät zugreifen darf, die udev-Regel aus '
              'docs/linux-udev.md einmal einrichten.'),
      ]),
    );

class HomePage extends StatelessWidget {
  final AppState s;
  final void Function(String) go;
  const HomePage({super.key, required this.s, required this.go});
  @override
  Widget build(BuildContext context) => N8Page(title: 'Übersicht', children: [
        if (s.appUpdateAvailable)
          N8Note(
              'Neue Version ${s.latestRelease!.version} verfügbar. ${s.updateStatus}',
              color: n8Warn,
              icon: Icons.system_update),
        const N8Note(
            'Dieses Werkzeug schreibt die N8-Firmware und die Originalfirmware von Radioddity (v1.06 oder v1.05) über '
            'USB ins GD-73, auch als Downgrade. Die neueste N8-Firmware holt die App beim Start automatisch von GitHub, '
            'solange sie kein neueres CPS braucht. Die App selbst aktualisiert sich ebenfalls (System › Aktualisierung).',
            icon: Icons.nightlight_round),
        N8Pair(
          N8Block(
            title: 'Funkgerät',
            icon: Icons.usb,
            actions: [TextButton(onPressed: () => go('connect'), child: const Text('Verbindung'))],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              KV('Modell', 'Radioddity GD-73 (HR_C7000)'),
              KV('Chip-ID', s.chipId ?? 'noch nicht gelesen', color: s.chipId == null ? n8Dim : n8Good),
              KV('USB im Update-Modus', '1206:0227'),
            ]),
          ),
          N8Block(
            title: 'Firmware',
            icon: Icons.memory,
            actions: [TextButton(onPressed: () => go('flash'), child: const Text('Flashen'))],
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              KV('Gewählt', s.firmware?.name ?? 'keine'),
              KV('Größe', s.firmware == null ? '–' : '${s.firmware!.bytes.length} Byte'),
              KV('N8-Firmware', '${s.n8FirmwareVersion}${s.ghFirmware != null && s.n8FirmwareVersion == s.ghFirmwareVersion ? ' (von GitHub)' : ' (in der App)'}'),
              KV('Originalfirmware',
                  s.stocks.isEmpty ? 'nicht geladen' : '${[for (final v in s.stocks.keys) 'v$v'].join(', ')}, geprüft',
                  color: s.stocks.isEmpty ? n8Dim : n8Good),
            ]),
          ),
        ),
        updateModeBlock(),
      ]);
}

class ConnectPage extends StatelessWidget {
  final AppState s;
  const ConnectPage({super.key, required this.s});
  @override
  Widget build(BuildContext context) => N8Page(title: 'Verbindung', children: [
        N8Pair(
          updateModeBlock(),
          N8Block(
            title: 'Verbindung prüfen',
            icon: Icons.search,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Liest die Chip-ID des Funkgeräts. Dabei wird nichts geschrieben.'),
              const SizedBox(height: 12),
              KV('Chip-ID', s.chipId ?? '–', color: s.chipId == null ? n8Dim : n8Good),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const Icon(Icons.usb),
                  label: const Text('Chip-ID lesen'),
                  onPressed: s.busy ? null : s.readId,
                ),
              ),
            ]),
          ),
        ),
      ]);
}

class FlashPage extends StatelessWidget {
  final AppState s;
  const FlashPage({super.key, required this.s});

  Future<void> _pick(BuildContext context) async {
    final r = await FilePicker.platform.pickFiles(
        dialogTitle: 'Firmware-Datei wählen', type: FileType.custom, allowedExtensions: ['bin']);
    final path = r?.files.single.path;
    if (path != null) s.loadFile(path);
  }

  Future<void> _flash(BuildContext context, {required bool start}) async {
    final f = s.firmware!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Firmware schreiben?'),
        content: Text('${f.name} (${f.bytes.length} Byte) wird ins GD-73 geschrieben. '
            'Die Originalfirmware und der Codeplug sollten vorher gesichert sein. '
            'Lass das USB-Kabel stecken, bis hier „Fertig“ steht.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Schreiben')),
        ],
      ),
    );
    if (ok == true) {
      final done = await s.flash(start: start);
      if (context.mounted) toast(context, done ? 'Firmware geschrieben' : s.status, error: !done);
    }
  }

  String? _label(FirmwareFile? f) => f == null
      ? null
      : f.isStock
          ? 'Original ${f.stockRelease!.label}${f.stockRelease == stock106 && s.optik ? ' + N8-Optik' : ''}'
          : f.isN8
              ? 'N8 ${s.firmware == s.ghFirmware ? s.ghFirmwareVersion : n8Gd73Version}'
              : f.isSonde
                  ? 'Sonde'
                  : f.name;

  String _next(FirmwareFile? f) {
    if (s.busy && s.flashPhase == FlashPhase.writing) return 'Lass das USB-Kabel stecken, bis hier „Fertig“ steht.';
    if (s.flashPhase == FlashPhase.done) return 'Schalte das Funkgerät aus und wieder ein, damit die neue Firmware startet.';
    if (s.flashPhase == FlashPhase.error) return s.status;
    if (f == null) return 'Wähle rechts die N8-Firmware, eine Originalfirmware oder eine eigene Datei.';
    return 'Schalte das Funkgerät aus, halte die PTT und schalte es ein (LED rot). Stecke dann das USB-Kabel an und '
        'wähle „Firmware schreiben“.';
  }

  Widget _display(BuildContext context) {
    final f = s.firmware;
    final st = switch (s.flashPhase) {
      FlashPhase.writing => FlashLineState.writing,
      FlashPhase.done => FlashLineState.done,
      FlashPhase.error => FlashLineState.error,
      FlashPhase.idle => f == null ? FlashLineState.open : FlashLineState.ready,
    };
    final v106 = s.stocks[stock106.version] != null;
    return FlashDisplay(
      device: s.chipId,
      from: s.flashPhase == FlashPhase.done ? null : (s.chipId == null ? 'unbekannt' : 'im Gerät'),
      to: _label(f),
      fileLabel: f?.name,
      state: st,
      progress: s.flashPhase == FlashPhase.writing ? s.progress : null,
      codec: f != null && f.stockRelease == stock106
          ? (s.optik ? 'N8-Optik ${s.optikPatch?.version ?? ''} · wird eingebaut' : 'Originaloptik')
          : f == null || !f.isN8
          ? null
          : v106
              ? 'aus v1.06 · wird mitgeschrieben'
              : 'Spender v1.06 fehlt · nur FM',
      codecOk: f != null && f.stockRelease == stock106 ? true : v106,
      message: _next(f),
      note: s.status,
      error: s.flashPhase == FlashPhase.error,
      running: s.busy,
      querying: s.busy && s.flashPhase != FlashPhase.writing,
      onQuery: s.busy ? null : () => s.readId(),
      onHelp: () => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Hilfe zum Flashen'),
          content: const Text('Update-Modus: Funkgerät aus, PTT halten, einschalten (die LED leuchtet rot), dann das '
              'USB-Kabel anstecken. Das Update schreibt nur den Anwendungsbereich; der Bootloader bleibt unberührt, '
              'der Update-Modus ist also auch nach einem Abbruch wieder erreichbar. Zurück zur Originalfirmware: '
              'Originalfirmware v1.06 wählen und schreiben.'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = s.firmware;
    return N8Page(title: 'Firmware flashen', children: [
      N8Pair(
        SizedBox(height: 470, child: _display(context)),
        N8Block(
          title: 'Schritte',
          icon: Icons.checklist,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('1. Firmware wählen', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 8, children: [
              FilledButton.tonalIcon(
                icon: const Icon(Icons.nightlight_round),
                label: Text('N8-Firmware ${s.n8FirmwareVersion}${s.ghFirmware != null && s.n8FirmwareVersion == s.ghFirmwareVersion ? ' (GitHub)' : ''}'),
                onPressed: s.busy ? null : s.useN8,
              ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Original v1.06 + N8-Optik'),
                onPressed: s.busy ? null : s.useOptik,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.folder_open),
                label: const Text('Datei wählen …'),
                onPressed: s.busy ? null : () => _pick(context),
              ),
            ]),
            const SizedBox(height: 14),
            const Text('2. Codec-Spender und Rückweg', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 8, children: [
              for (final r in stockReleases)
                (r == stockLatest ? FilledButton.icon : OutlinedButton.icon)(
                  icon: Icon(s.stocks[r.version] == null ? Icons.cloud_download_outlined : Icons.check_circle_outline),
                  label: Text(s.stocks[r.version] == null ? 'Originalfirmware ${r.label} laden' : 'Originalfirmware ${r.label}'),
                  onPressed: s.busy ? null : () => s.stocks[r.version] == null ? s.fetchStock(r) : s.useStock(r),
                ),
            ]),
            const SizedBox(height: 14),
            const Text('3. Schreiben', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (f?.stockRelease == stock106)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: s.optik,
                onChanged: s.busy ? null : s.setOptik,
                title: const Text('N8-Optik einbauen'),
                subtitle: const Text('N8-Schrift, N8-Startlogo, flackerfreies Bild. Aus: v1.06 unverändert (Rückweg).'),
              ),
            Wrap(spacing: 12, runSpacing: 8, children: [
              FilledButton.icon(
                icon: const Icon(Icons.flash_on),
                label: const Text('Firmware schreiben'),
                onPressed: s.busy || f == null ? null : () => _flash(context, start: false),
              ),
            ]),
            const SizedBox(height: 14),
            const N8Note('Sichere vor dem ersten Flashen den Codeplug. Der Bootloader bleibt immer erhalten.',
                color: n8Warn, icon: Icons.warning_amber),
          ]),
        ),
      ),
      N8Pair(
        N8Block(
          title: 'Datei',
          icon: Icons.insert_drive_file_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KV('Name', f?.name ?? '–'),
            KV('Größe', f == null ? '–' : '${f.bytes.length} Byte (max. $maxImageSize)'),
            KV('SHA-256', f?.sha256Hex ?? '–'),
            KV('Herkunft',
                f == null ? '–' : f.isStock ? 'Originalfirmware ${f.stockRelease!.label} vom ${f.stockRelease!.date}, Prüfsumme stimmt' : 'eigene Datei',
                color: f?.isStock == true ? n8Good : null),
            if (f?.stockRelease != null) KV('Änderungen', f!.stockRelease!.changes),
            if (f != null && !f.loaderStarts)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: N8Note('Die Datei beginnt nicht mit 2C 11 01 C0. Der Bootloader würde sie nicht starten, das '
                    'Funkgerät bliebe im Update-Modus. Nur schreiben, wenn sie sicher fürs GD-73 gebaut ist.',
                    color: n8Warn, icon: Icons.warning_amber),
              ),
            if (f != null && f.isN8)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: N8Note('Das ist die eigene N8-GD-73-Firmware: FM-Empfang mit S-Meter und Squelch, DMR-Anzeige, '
                    'Akku, LED, Menü. Senden ist nach jedem Einschalten aus (Menü › Senden), nur auf erlaubten Kanälen, '
                    'kleinste Leistung, höchstens 180 s. Erste Sendeversuche nur in eine Dummy-Last. '
                    'Per USB meldet sie sich wie die Sonde, die App kann also weiter Register und Pins lesen. '
                    'Zurück zur Originalfirmware: PTT halten, einschalten, v1.06 schreiben.',
                    icon: Icons.nightlight_round),
              ),
            if (f != null && f.stockRelease == stock106 && s.optik)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: N8Note('Originalfirmware v1.06 mit N8-Optik: Funk, Menüs und Codeplug bleiben die des Herstellers, '
                    'nur das Display bekommt das N8-Aussehen. Die App baut den Patch beim Schreiben ein; die veränderte '
                    'Datei wird nirgends gespeichert. Zurück zur Originaloptik: Schalter „N8-Optik einbauen“ aus und '
                    'v1.06 noch einmal schreiben.',
                    icon: Icons.auto_awesome),
              ),
            if (f != null && f.isSonde)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: N8Note('Das ist die N8-GD-73-Sonde, eine Test-Firmware ohne Display und ohne Funk. Nach dem '
                    'Schreiben bleibt das Display dunkel; das Funkgerät meldet sich per USB unter Firmware › Sonde. '
                    'Zurück zur Originalfirmware: PTT halten, einschalten, v1.06 schreiben.',
                    icon: Icons.science_outlined),
              ),
          ]),
        ),
        N8Block(
          title: 'Bereich',
          icon: Icons.memory,
          child: const Text('Das Update schreibt nur den Anwendungsbereich ab 0x0301A000. Der Bootloader bleibt '
              'unberührt, der Update-Modus ist also auch nach einem Abbruch wieder erreichbar.'),
        ),
      ),
      updateModeBlock(),
    ]);
  }
}

class AnalysePage extends StatelessWidget {
  final AppState s;
  const AnalysePage({super.key, required this.s});
  @override
  Widget build(BuildContext context) {
    final f = s.firmware;
    final b = f?.base;
    return N8Page(title: 'Firmware-Analyse', children: [
      N8Block(
        title: 'Ladeadresse und Aufbau',
        icon: Icons.analytics_outlined,
        child: f == null
            ? const Text('Erst unter „Firmware flashen“ eine Datei wählen oder die Originalfirmware laden.')
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                KV('Datei', f.name),
                KV('Ladeadresse', hex32(b!.base), color: b.base == appBase ? n8Good : n8Warn),
                KV('Flash-Zeiger im Abbild', '${b.pointersInside} von ${b.pointersTotal} '
                    '(${(b.share * 100).toStringAsFixed(1)} %)'),
                KV('Gefundene Menütexte', b.anchors.isEmpty ? 'keine' : b.anchors.join(', ')),
                KV('Endadresse', hex32(b.base + f.bytes.length)),
                KV('Platz bis Flash-Ende', '${flashEnd - b.base - f.bytes.length} Byte'),
              ]),
      ),
      const N8Note('Die Funktionskarte gegen die DM-32UV-Analyse erzeugt die Kommandozeile: '
          'n8gd73 analyze <datei> --dm32re <pfad>. Das Ergebnis liegt im Repository unter data/gd73_function_map.json.'),
    ]);
  }
}

class LogPage extends StatelessWidget {
  final AppState s;
  const LogPage({super.key, required this.s});
  @override
  Widget build(BuildContext context) => N8Page(title: 'Protokoll', children: [
        N8Block(
          title: '${s.log.length} Einträge',
          icon: Icons.receipt_long_outlined,
          child: s.log.isEmpty
              ? const Text('Noch keine Einträge.', style: TextStyle(color: n8Dim))
              : SelectableText.rich(TextSpan(children: [
                  for (final l in s.log.reversed)
                    TextSpan(
                      text: '${l.time.toIso8601String().substring(11, 19)}  ${l.text}\n',
                      style: TextStyle(fontFamily: 'monospace', color: l.error ? n8Bad : null),
                    ),
                ])),
        ),
      ]);
}

class AboutPage extends StatelessWidget {
  final String version;
  const AboutPage({super.key, required this.version});
  @override
  Widget build(BuildContext context) => N8Page(title: 'Über & Impressum', children: [
        N8Pair(
          N8Block(
            title: 'N8-GD-73',
            icon: Icons.info_outline,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Image.asset('assets/n8_logo.png', height: 56, alignment: Alignment.centerLeft),
              const SizedBox(height: 12),
              KV('Version', version),
              KV('Kern', 'n8_gd73 $n8Gd73Version'),
              const KV('Lizenz', 'MIT'),
              const KV('Quellcode', 'github.com/dhartmann1979/N8-GD-73'),
              const SizedBox(height: 8),
              const Text('Kein Produkt von Radioddity. Nutzung auf eigenes Risiko.', style: TextStyle(color: n8Dim)),
            ]),
          ),
          const N8Block(
            title: 'Impressum',
            icon: Icons.gavel_outlined,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Angaben gemäß § 5 DDG'),
              SizedBox(height: 8),
              Text('Dennis Prohl\nDie N8schicht', style: TextStyle(fontWeight: FontWeight.w600)),
              SizedBox(height: 8),
              Text('Kontakt: info(at)auf-der-nachtschicht.de'),
              SizedBox(height: 8),
              Text('Verantwortlich für den Inhalt nach § 18 Abs. 2 MStV: Dennis Prohl'),
            ]),
          ),
        ),
        const N8Block(
          title: 'Datenschutz',
          icon: Icons.privacy_tip_outlined,
          child: Text(
              'Die App arbeitet lokal. Einstellungen, Profile, Kanäle, Pläne und das Protokoll liegen in einer '
              'verschlüsselten Datenbank auf diesem Rechner. Nur „Originalfirmware laden“ (radioddity.s3.amazonaws.com), '
              '„Relaisliste laden“ (die Adresse, die du einträgst) und die Aktualisierung (api.github.com und '
              'github.com: neueste App und Firmware, abschaltbar) rufen etwas aus dem Netz ab; dabei sieht der '
              'Anbieter deine IP-Adresse. Keine Telemetrie, keine Konten, keine Cookies. '
              'Verantwortlich: Dennis Prohl, info(at)auf-der-nachtschicht.de'),
        ),
      ]);
}

class UpdatePage extends StatelessWidget {
  final AppState s;
  const UpdatePage({super.key, required this.s});
  @override
  Widget build(BuildContext context) {
    final rel = s.latestRelease;
    final man = s.latestManifest;
    final t = s.updateCheckedAt;
    return N8Page(title: 'Aktualisierung', children: [
      N8Pair(
        N8Block(
          title: 'App',
          icon: Icons.system_update,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KV('Installiert', n8Gd73Version),
            KV('Neueste auf GitHub', rel?.version ?? 'noch nicht abgefragt',
                color: rel == null ? n8Dim : s.appUpdateAvailable ? n8Warn : n8Good),
            KV('Zuletzt geprüft', t == null ? '–' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} Uhr'),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Automatisch aktualisieren'),
              subtitle: const Text('Beim Start neue Version laden, einspielen und neu starten (wie der N8-Client)'),
              value: s.autoUpdate,
              onChanged: (v) => s.autoUpdate = v,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
                value: s.updateBusy ? s.updateProgress : 0, minHeight: 8, borderRadius: BorderRadius.circular(4)),
            const SizedBox(height: 8),
            Text(s.updateStatus, style: const TextStyle(color: n8Dim)),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 8, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Jetzt prüfen'),
                onPressed: s.updateBusy ? null : () => s.checkUpdates(manual: true),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.download),
                label: Text(s.appUpdateAvailable ? 'Auf ${rel!.version} aktualisieren' : 'Aktuell'),
                onPressed: s.updateBusy || s.busy || !s.appUpdateAvailable ? null : s.installAppUpdate,
              ),
            ]),
          ]),
        ),
        N8Block(
          title: 'N8-Firmware',
          icon: Icons.nightlight_round,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KV('In der App', n8Gd73Version),
            KV('Neueste auf GitHub', man?.version ?? '–'),
            KV('Geladen', s.ghFirmwareVersion == null ? '–' : '${s.ghFirmwareVersion} (Prüfsumme stimmt)',
                color: s.ghFirmwareVersion == null ? n8Dim : n8Good),
            KV('CPS-Format', man == null ? '$cpsFormat' : '$cpsFormat (Firmware: ${man.cpsFormat})',
                color: s.firmwareNeedsNewCps ? n8Warn : null),
            if (s.firmwareNeedsNewCps)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: N8Note('Die neueste Firmware braucht ein neueres CPS. Erst die App aktualisieren, dann bietet sie '
                    'die Firmware an.', color: n8Warn, icon: Icons.warning_amber),
              ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Neueste Firmware automatisch laden'),
              subtitle: const Text('Firmware › flashen › „N8-Firmware“ nimmt dann immer die neueste passende Version'),
              value: s.autoFirmware,
              onChanged: (v) => s.autoFirmware = v,
            ),
          ]),
        ),
      ),
    ]);
  }
}
