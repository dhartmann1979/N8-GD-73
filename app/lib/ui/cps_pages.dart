// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// CPS-Seiten: Betriebsart AFU/Freifunk, Grundeinstellungen, Kanäle, Band- und Frequenzpläne, Relais, Sicherheit.

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:n8_gd73/n8_gd73.dart';

import '../src/db.dart';
import '../src/state.dart';
import 'pages.dart';
import 'theme.dart';

/// AFU / FREI in der Kopfzeile, wie die Statuszeile des Funkgeräts
class BetriebsartBadge extends StatelessWidget {
  final Betriebsart art;
  const BetriebsartBadge(this.art, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = art == Betriebsart.freifunk ? n8Good : n8Blue;
    return Tooltip(
      message: 'Betriebsart: ${art.label}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(border: Border.all(color: c), borderRadius: BorderRadius.circular(4), color: c.withValues(alpha: 0.12)),
        child: Text(art.short, style: TextStyle(color: c, fontWeight: FontWeight.w700, letterSpacing: 1)),
      ),
    );
  }
}

Future<String?> _open(String title, List<String> ext) async {
  final r = await FilePicker.platform.pickFiles(dialogTitle: title, type: FileType.custom, allowedExtensions: ext);
  return r?.files.single.path;
}

Future<String?> _save(String title, String name, List<String> ext) =>
    FilePicker.platform.saveFile(dialogTitle: title, fileName: name, type: FileType.custom, allowedExtensions: ext);

void _try(BuildContext context, AppState s, void Function() f) {
  try {
    f();
  } catch (e) {
    s.say('$e', error: true);
    toast(context, '$e', error: true);
  }
}

// ───────────────────────────── Betriebsart ─────────────────────────────

class BetriebsartPage extends StatelessWidget {
  final AppState s;
  const BetriebsartPage({super.key, required this.s});

  Widget _card(BuildContext context, Betriebsart a, String text, IconData icon) {
    final sel = s.g.betriebsart == a;
    final c = a == Betriebsart.freifunk ? n8Good : n8Blue;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => s.setBetriebsart(a),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: sel ? c.withValues(alpha: 0.12) : n8Panel,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: sel ? c : n8Line, width: sel ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: c),
            const SizedBox(width: 10),
            Expanded(child: Text(a.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            BetriebsartBadge(a),
            const SizedBox(width: 8),
            Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off, color: sel ? c : n8Dim),
          ]),
          const SizedBox(height: 10),
          Text(text),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = s.g, d = g.profile;
    return N8Page(title: 'Betriebsart AFU / Freifunk', children: [
      N8Pair(
        _card(context, Betriebsart.amateurfunk,
            'Senden auf allen Frequenzen, die das ${d.name} kann, mit allen Leistungsstufen. Auf den PMR446-Kanälen '
            'gelten trotzdem deren Grenzen (500 mW, 12,5 kHz), weil die Amateurfunk-Zulassung diese Frequenzen nicht abdeckt.',
            Icons.cell_tower),
        _card(context, Betriebsart.freifunk,
            'Senden nur auf den 16 PMR446-Kanälen (FM und DMR446, höchstens 500 mW). Empfangen geht weiter überall. '
            'Jede Aussendung endet nach spätestens 180 s.',
            Icons.wifi_tethering),
      ),
      N8Pair(
        N8Block(
          title: 'Gerät',
          icon: Icons.settings_input_antenna,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<String>(
              initialValue: g.device,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ausführung'),
              items: [for (final p in deviceProfiles) DropdownMenuItem(value: p.id, child: Text('${p.name} – ${p.note}', overflow: TextOverflow.ellipsis))],
              onChanged: (v) => s.aendern((g) {
                g.device = v!;
                if (!g.profile.powerLevelsMw.contains(g.leistungMw)) g.leistungMw = g.profile.powerLevelsMw.first;
                if (v == 'gd73e') g.betriebsart = Betriebsart.freifunk;
              }),
            ),
            const SizedBox(height: 12),
            const N8Note('Auf dem Funkgerät wird die Betriebsart im Menü umgeschaltet (Menü › Betriebsart) und in '
                'der Statuszeile als AFU oder FREI angezeigt – sobald die N8-Firmware für das GD-73 fertig ist. '
                'Bis dahin legt das CPS die Einstellung fest und prüft alle Kanäle danach.'),
          ]),
        ),
        N8Block(
          title: 'Regeln für PMR446',
          icon: Icons.gavel_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final b in freeBands)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(d.covers(b) ? Icons.check_circle_outline : Icons.block, size: 18, color: d.covers(b) ? n8Good : n8Dim),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        '${b.name}: ${b.channelsHz.length} Kanäle, ${formatMHz(b.loHz, digits: 4)}–${formatMHz(b.hiHz, digits: 4)} MHz, '
                        '${b.modes.map((m) => m == Modulation.fm ? 'FM' : 'DMR').join(' und ')}, höchstens '
                        '${formatMw(b.maxMw)}, 12,5 kHz. ${b.source}.'
                        '${d.covers(b) ? '' : ' Nicht im Sendebereich des ${d.name}.'}',
                        style: TextStyle(color: d.covers(b) ? null : n8Dim)),
                  ),
                ]),
              ),
            const Text('Nur Handfunkgeräte, keine Relais oder Gateways, kein Dauersenden. '
                'Nutzung auf eigene Verantwortung: Ein umgebautes Amateurfunkgerät ist kein zugelassenes PMR446-Gerät.',
                style: TextStyle(color: n8Dim)),
          ]),
        ),
      ),
      N8Block(
        title: 'Was das für deine ${s.kanaele.length} Kanäle bedeutet',
        icon: Icons.fact_check_outlined,
        child: _Pruefung(s: s),
      ),
    ]);
  }
}

class _Pruefung extends StatelessWidget {
  final AppState s;
  const _Pruefung({required this.s});
  @override
  Widget build(BuildContext context) {
    if (s.kanaele.isEmpty) {
      return const Text('Noch keine Kanäle. Unter „Band- & Frequenzpläne“ oder „Relais & RepeaterMap“ welche übernehmen.',
          style: TextStyle(color: n8Dim));
    }
    var frei = 0, begrenzt = 0, gesperrt = 0, hoeren = 0;
    for (final k in s.kanaele) {
      final d = k.pruefen(s.g);
      if (k.nurHoeren) {
        hoeren++;
      } else if (!d.allowed) {
        gesperrt++;
      } else if (d.effectiveMw < k.leistungMw) {
        begrenzt++;
      } else {
        frei++;
      }
    }
    Widget n(String t, int v, Color c) => Expanded(
          child: Column(children: [
            Text('$v', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: c)),
            Text(t, style: const TextStyle(color: n8Dim)),
          ]),
        );
    return Row(children: [
      n('senden frei', frei, n8Good),
      n('Leistung begrenzt', begrenzt, n8Warn),
      n('Senden gesperrt', gesperrt, n8Bad),
      n('nur hören', hoeren, n8Dim),
    ]);
  }
}

// ───────────────────────────── Grundeinstellungen ─────────────────────────────

class GrundeinstellungenPage extends StatefulWidget {
  final AppState s;
  const GrundeinstellungenPage({super.key, required this.s});
  @override
  State<GrundeinstellungenPage> createState() => _GrundeinstellungenPageState();
}

class _GrundeinstellungenPageState extends State<GrundeinstellungenPage> {
  late final Map<String, TextEditingController> c;
  int _gen = -1;

  AppState get s => widget.s;

  Map<String, String> _werte() => {
        'rufzeichen': s.g.rufzeichen,
        'dmrId': s.g.dmrId == 0 ? '' : '${s.g.dmrId}',
        'geraetename': s.g.geraetename,
        'startzeile1': s.g.startzeile1,
        'startzeile2': s.g.startzeile2,
      };

  @override
  void initState() {
    super.initState();
    c = {for (final e in _werte().entries) e.key: TextEditingController(text: e.value)};
  }

  void _sync() {
    // Nach Laden einer Sicherung, eines Profils oder einer Voreinstellung die Textfelder neu füllen
    final h = Object.hashAll(_werte().values);
    if (h == _gen) return;
    _gen = h;
    for (final e in _werte().entries) {
      if (c[e.key]!.text != e.value) c[e.key]!.text = e.value;
    }
  }

  Widget _text(String key, String label, {int max = 16, bool upper = false, bool digits = false}) => TextField(
        controller: c[key],
        maxLength: max,
        inputFormatters: [
          if (digits) FilteringTextInputFormatter.digitsOnly,
          if (upper) TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.toUpperCase())),
        ],
        decoration: InputDecoration(labelText: label, counterText: ''),
        onChanged: (v) => s.aendern((g) {
          switch (key) {
            case 'rufzeichen':
              g.rufzeichen = v;
            case 'dmrId':
              g.dmrId = int.tryParse(v) ?? 0;
            case 'geraetename':
              g.geraetename = v;
            case 'startzeile1':
              g.startzeile1 = v;
            case 'startzeile2':
              g.startzeile2 = v;
          }
          _gen = Object.hashAll(_werte().values);
        }),
      );

  Widget _num(String label, int value, List<int> options, String Function(int) fmt, void Function(Grundeinstellungen, int) set) =>
      DropdownButtonFormField<int>(
        initialValue: options.contains(value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final o in options) DropdownMenuItem(value: o, child: Text(fmt(o)))],
        onChanged: (v) => s.aendern((g) => set(g, v!)),
      );

  Future<void> _profilSpeichern() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Als Profil speichern'),
        content: TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Speichern')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) s.profilSpeichern(name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    final g = s.g, d = g.profile;
    final fehler = g.pruefen(), hinweise = g.hinweise();
    String sek(int v) => v == 0 ? 'aus' : '$v s';
    return N8Page(title: 'Grundeinstellungen', children: [
      GeraetBlock(s: s),
      OriginalCodeplugBlock(s: s),
      if (s.originalInhalt != null) OriginalInhaltBlock(s: s),
      N8Block(
        title: 'Sichern, laden, voreinstellen',
        icon: Icons.save_outlined,
        child: Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton.icon(
            icon: const Icon(Icons.download),
            label: const Text('Sichern als Datei …'),
            onPressed: () async {
              final p = await _save('Grundeinstellungen sichern', 'n8-gd73-grundeinstellungen.json', ['json']);
              if (p != null && context.mounted) _try(context, s, () => s.einstellungenSichern(p));
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.upload_file),
            label: const Text('Sicherung laden …'),
            onPressed: () async {
              final p = await _open('Sicherung laden', ['json']);
              if (p != null && context.mounted) _try(context, s, () => s.einstellungenLaden(p));
            },
          ),
          OutlinedButton.icon(icon: const Icon(Icons.bookmark_add_outlined), label: const Text('Als Profil speichern …'), onPressed: _profilSpeichern),
          PopupMenuButton<Object>(
            tooltip: 'Voreinstellung oder Profil übernehmen',
            itemBuilder: (_) => [
              const PopupMenuItem(enabled: false, child: Text('Voreinstellungen', style: TextStyle(color: n8Blue))),
              for (final v in voreinstellungen) PopupMenuItem(value: v, child: ListTile(dense: true, title: Text(v.titel), subtitle: Text(v.beschreibung))),
              if (s.profile.isNotEmpty) const PopupMenuItem(enabled: false, child: Text('Eigene Profile', style: TextStyle(color: n8Blue))),
              for (final e in s.profile) PopupMenuItem(value: e, child: ListTile(dense: true, title: Text(e.name), subtitle: Text('gespeichert ${e.geaendert.toString().substring(0, 16)}'))),
            ],
            onSelected: (v) => v is Voreinstellung ? s.voreinstellung(v) : s.profilLaden(v as Eintrag),
            child: const Chip(avatar: Icon(Icons.auto_awesome, size: 18), label: Text('Voreinstellung / Profil')),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.memory),
            label: const Text('Block für die Firmware …'),
            onPressed: fehler.isNotEmpty
                ? null
                : () async {
                    final p = await _save('Einstellungsblock exportieren', 'n8-gd73-einstellungen.bin', ['bin']);
                    if (p != null && context.mounted) _try(context, s, () => s.blockExportieren(p));
                  },
          ),
        ]),
      ),
      if (fehler.isNotEmpty) N8Note(fehler.join('\n'), color: n8Bad, icon: Icons.error_outline),
      if (hinweise.isNotEmpty) N8Note(hinweise.join('\n'), color: n8Warn, icon: Icons.warning_amber),
      N8Pair(
        N8Block(
          title: 'Kennung und Anzeige',
          icon: Icons.badge_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: _text('rufzeichen', 'Rufzeichen', max: 8, upper: true)),
              const SizedBox(width: 12),
              Expanded(child: _text('dmrId', 'DMR-ID', max: 8, digits: true)),
            ]),
            const SizedBox(height: 12),
            _text('geraetename', 'Gerätename'),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _text('startzeile1', 'Startzeile 1')),
              const SizedBox(width: 12),
              Expanded(child: _text('startzeile2', 'Startzeile 2')),
            ]),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: g.sprache,
              decoration: const InputDecoration(labelText: 'Sprache'),
              items: const [DropdownMenuItem(value: 'de', child: Text('Deutsch')), DropdownMenuItem(value: 'en', child: Text('English'))],
              onChanged: (v) => s.aendern((g) => g.sprache = v!),
            ),
          ]),
        ),
        N8Block(
          title: 'Funk',
          icon: Icons.settings_input_antenna,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: _num('Betriebsart', g.betriebsart.index, [0, 1], (v) => Betriebsart.values[v].label, (g, v) => g.betriebsart = Betriebsart.values[v])),
              const SizedBox(width: 12),
              Expanded(child: _num('Leistung', g.leistungMw, d.powerLevelsMw, formatMw, (g, v) => g.leistungMw = v)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _num('Squelch', g.squelch, List.generate(10, (i) => i), (v) => '$v', (g, v) => g.squelch = v)),
              const SizedBox(width: 12),
              Expanded(child: _num('VOX', g.voxStufe, List.generate(11, (i) => i), (v) => v == 0 ? 'aus' : 'Stufe $v', (g, v) => g.voxStufe = v)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _num('Sendezeitbegrenzung', g.totSekunden, [0, 30, 60, 90, 120, 180, 300, 600], sek, (g, v) => g.totSekunden = v)),
              const SizedBox(width: 12),
              Expanded(child: _num('Beleuchtung', g.beleuchtungSekunden, [0, 5, 10, 20, 30, 60], (v) => v == 0 ? 'immer an' : '$v s', (g, v) => g.beleuchtungSekunden = v)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _num('DMR-Farbcode', g.farbcode, List.generate(16, (i) => i), (v) => 'CC $v', (g, v) => g.farbcode = v)),
              const SizedBox(width: 12),
              Expanded(child: _num('Zeitschlitz', g.zeitschlitz, [1, 2], (v) => 'TS $v', (g, v) => g.zeitschlitz = v)),
            ]),
            const SizedBox(height: 4),
            SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, value: g.tastenton, title: const Text('Tastenton'), onChanged: (v) => s.aendern((g) => g.tastenton = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, value: g.autoSperre, title: const Text('Tastensperre automatisch'), onChanged: (v) => s.aendern((g) => g.autoSperre = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, value: g.akkuSparen, title: const Text('Akku sparen'), onChanged: (v) => s.aendern((g) => g.akkuSparen = v)),
          ]),
        ),
      ),
      const N8Note('Ans Funkgerät übertragen geht, sobald die N8-Firmware für das GD-73 läuft. Bis dahin: als Datei '
          'sichern, als Profil speichern oder den 128-Byte-Block für die Firmware exportieren (docs/spec/einstellungsblock.md).'),
    ]);
  }
}

// ───────────────────────────── Codeplug mit dem Gerät ─────────────────────────────

/// Codeplug (Grundeinstellungen + Kanäle) vom Gerät laden bzw. zum Gerät schreiben (N8-Firmware ab 1.7.0).
class GeraetBlock extends StatelessWidget {
  final AppState s;
  const GeraetBlock({super.key, required this.s});

  @override
  Widget build(BuildContext context) {
    final fehler = s.g.pruefen();
    return N8Block(
      title: 'Codeplug im Funkgerät',
      icon: Icons.settings_input_antenna,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton.icon(
            icon: const Icon(Icons.download),
            label: const Text('Vom Gerät laden'),
            onPressed: s.busy ? null : s.codeplugVomGeraet,
          ),
          FilledButton.icon(
            icon: const Icon(Icons.upload),
            label: const Text('Zum Gerät schreiben'),
            onPressed: s.busy || fehler.isNotEmpty
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Codeplug schreiben?'),
                        content: Text('Grundeinstellungen und ${s.kanaele.length} Kanäle werden ins Funkgerät '
                            'geschrieben und sofort übernommen. Der Abgleich des Geräts bleibt unberührt.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
                          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Schreiben')),
                        ],
                      ),
                    );
                    if (ok == true) await s.codeplugZumGeraet();
                  },
          ),
        ]),
        const SizedBox(height: 8),
        Text(
            s.codeplugInfo ??
                'Funkgerät mit N8-Firmware normal einschalten (ohne PTT) und per USB anschließen. '
                    'Ohne Kanäle im CPS nimmt das Gerät seine eingebaute Kanalliste.',
            style: const TextStyle(color: n8Dim)),
        if (fehler.isNotEmpty) Text('Erst die Grundeinstellungen korrigieren: ${fehler.first}', style: const TextStyle(color: n8Warn)),
      ]),
    );
  }
}

// ───────────────────────────── Codeplug der Originalfirmware ─────────────────────────────

/// Codeplug der Originalfirmware v1.06 (auch mit N8-Optik): lesen, als Datei sichern, zurückschreiben.
class OriginalCodeplugBlock extends StatelessWidget {
  final AppState s;
  const OriginalCodeplugBlock({super.key, required this.s});

  @override
  Widget build(BuildContext context) {
    final cp = s.originalCp;
    return N8Block(
      title: 'Codeplug der Originalfirmware v1.06',
      icon: Icons.sd_storage,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton.icon(
            icon: const Icon(Icons.download),
            label: const Text('Vom Gerät lesen'),
            onPressed: s.busy ? null : s.originalVomGeraet,
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.folder_open),
            label: const Text('Datei laden …'),
            onPressed: s.busy
                ? null
                : () async {
                    final f = await _open('Codeplug der Originalfirmware laden', ['bin']);
                    if (f != null && context.mounted) _try(context, s, () => s.originalAusDatei(f));
                  },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.save),
            label: const Text('Als Datei speichern …'),
            onPressed: cp == null
                ? null
                : () async {
                    final f = await _save('Codeplug der Originalfirmware speichern', 'gd73-original.bin', ['bin']);
                    if (f != null && context.mounted) _try(context, s, () => s.originalInDatei(f));
                  },
          ),
          FilledButton.icon(
            icon: const Icon(Icons.upload),
            label: const Text('Zum Gerät schreiben'),
            onPressed: s.busy || cp == null
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Original-Codeplug schreiben?'),
                        content: const Text('Der ganze Codeplug (Kanäle, Zonen, Kontakte, Einstellungen) wird ersetzt. '
                            'Vorher liest die App den Stand im Gerät und sichert ihn als Datei. Danach startet das '
                            'Gerät neu.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
                          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Schreiben')),
                        ],
                      ),
                    );
                    if (ok == true) await s.originalZumGeraet();
                  },
          ),
        ]),
        const SizedBox(height: 8),
        Text(
            cp == null
                ? 'Funkgerät mit Originalfirmware (auch mit N8-Optik) normal einschalten und per USB anschließen. '
                    'Jeder Lesevorgang wird automatisch gesichert: ${s.originalSicherungen}'
                : 'Geladen: ${s.originalCpInfo ?? '?'} · ${cp.length} Byte',
            style: const TextStyle(color: n8Dim)),
      ]),
    );
  }
}

/// Zonen und Kanäle des Original-Codeplugs bearbeiten (Name, Frequenzen, Zonenbelegung; übrige Felder bleiben).
class OriginalInhaltBlock extends StatelessWidget {
  final AppState s;
  const OriginalInhaltBlock({super.key, required this.s});

  static String mhz(int hz) => (hz / 1e6).toStringAsFixed(5);

  @override
  Widget build(BuildContext context) {
    final cp = s.originalInhalt!;
    final fehler = cp.pruefen();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (fehler.isNotEmpty) N8Note(fehler.join('\n'), color: n8Bad, icon: Icons.error_outline),
      N8Block(
        title: 'Original: ${cp.zonen.length} Zonen',
        icon: Icons.folder_outlined,
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Zone'),
            onPressed: () => s.originalAendern((cp) => cp.zoneNeu('ZONE${cp.zonen.length + 1}')),
          ),
        ],
        child: cp.zonen.isEmpty
            ? const Text('Keine Zonen. Ohne Zone zeigt die Originalfirmware keinen Kanal an.', style: TextStyle(color: n8Dim))
            : Column(children: [
                for (final z in cp.zonen)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(radius: 14, child: Text('${z.nr}')),
                    title: Text(z.name),
                    subtitle: Text(z.kanaele.isEmpty
                        ? 'keine Kanäle'
                        : z.kanaele.map((k) => k >= 1 && k <= cp.kanaele.length ? cp.kanaele[k - 1].name : '#$k').join(' · ')),
                    trailing: const Icon(Icons.edit, size: 18),
                    onTap: () => _zoneBearbeiten(context, z),
                  ),
              ]),
      ),
      N8Block(
        title: 'Original: ${cp.kanaele.length} Kanäle',
        icon: Icons.radio,
        actions: [
          TextButton.icon(icon: const Icon(Icons.add), label: const Text('Kanal'), onPressed: () => s.originalAendern((cp) => cp.kanalNeu())),
        ],
        child: cp.kanaele.isEmpty
            ? const Text('Keine Kanäle.', style: TextStyle(color: n8Dim))
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowHeight: 32,
                  dataRowMinHeight: 28,
                  dataRowMaxHeight: 32,
                  showCheckboxColumn: false,
                  columns: const [
                    DataColumn(label: Text('Nr'), numeric: true),
                    DataColumn(label: Text('Name')),
                    DataColumn(label: Text('RX MHz'), numeric: true),
                    DataColumn(label: Text('TX MHz'), numeric: true),
                    DataColumn(label: Text('Art')),
                  ],
                  rows: [
                    for (final c in cp.kanaele)
                      DataRow(
                        onSelectChanged: (_) => _kanalBearbeiten(context, c),
                        cells: [
                          DataCell(Text('${c.nr}')),
                          DataCell(Text(c.name)),
                          DataCell(Text(c.leer ? '–' : mhz(c.rxHz))),
                          DataCell(Text(c.leer ? '–' : mhz(c.txHz))),
                          DataCell(Text(c.leer ? 'leer' : '${c.art}')),
                        ],
                      ),
                  ],
                ),
              ),
      ),
      const N8Note('Bearbeitbar sind Namen (höchstens 8 Zeichen), Frequenzen und die Kanäle der Zonen. Alle übrigen '
          'Einstellungen eines Kanals (Leistung, Töne, DMR …) bleiben wie gelesen; neue Kanäle übernehmen sie vom letzten '
          'Kanal. Übertragen mit „Zum Gerät schreiben“ oben.'),
    ]);
  }

  Future<void> _kanalBearbeiten(BuildContext context, StockChannel c) async {
    final name = TextEditingController(text: c.name);
    final rx = TextEditingController(text: mhz(c.rxHz));
    final tx = TextEditingController(text: mhz(c.txHz));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Kanal ${c.nr}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: stockNameChars, decoration: const InputDecoration(labelText: 'Name')),
          TextField(controller: rx, decoration: const InputDecoration(labelText: 'Empfang MHz')),
          TextField(controller: tx, decoration: const InputDecoration(labelText: 'Senden MHz')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Übernehmen')),
        ],
      ),
    );
    if (ok != true) return;
    s.originalAendern((cp) {
      int hz(TextEditingController t) {
        final v = double.tryParse(t.text.trim().replaceAll(',', '.'));
        if (v == null) throw FormatException('„${t.text}“ ist keine Frequenz');
        return (v * 1e6).round();
      }

      final r = hz(rx), t = hz(tx);
      c.name = name.text;
      c.rxHz = r;
      c.txHz = t;
      if (c.leer) c.art = 0;
    });
  }

  Future<void> _zoneBearbeiten(BuildContext context, StockZone z) async {
    final name = TextEditingController(text: z.name);
    final liste = TextEditingController(text: z.kanaele.join(', '));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Zone ${z.nr}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, maxLength: stockNameChars, decoration: const InputDecoration(labelText: 'Name')),
          TextField(
            controller: liste,
            decoration: const InputDecoration(labelText: 'Kanalnummern', helperText: 'durch Komma getrennt, höchstens 16'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Übernehmen')),
        ],
      ),
    );
    if (ok != true) return;
    s.originalAendern((cp) {
      final k = [
        for (final t in liste.text.split(RegExp(r'[,; ]+')).where((t) => t.isNotEmpty))
          int.tryParse(t) ?? (throw FormatException('„$t“ ist keine Kanalnummer'))
      ];
      if (name.text.length > stockNameChars) throw FormatException('Name „${name.text}“ ist zu lang');
      z.name = name.text;
      z.kanaele = k;
    });
  }
}

// ───────────────────────────── Kanäle ─────────────────────────────

class KanaelePage extends StatelessWidget {
  final AppState s;
  final void Function(String) go;
  const KanaelePage({super.key, required this.s, required this.go});

  @override
  Widget build(BuildContext context) {
    final g = s.g;
    return N8Page(title: 'Kanäle', children: [
      GeraetBlock(s: s),
      N8Block(
        title: '${s.kanaele.length} Kanäle · geprüft für ${g.betriebsart.label}',
        icon: Icons.radio,
        actions: [
          TextButton.icon(icon: const Icon(Icons.add), label: const Text('Aus Plänen'), onPressed: () => go('plaene')),
          TextButton.icon(icon: const Icon(Icons.cell_tower), label: const Text('Aus Relais'), onPressed: () => go('relais')),
          TextButton.icon(
            icon: const Icon(Icons.download),
            label: const Text('Exportieren'),
            onPressed: s.kanaele.isEmpty
                ? null
                : () async {
                    final p = await _save('Kanalliste exportieren', 'n8-gd73-kanaele.json', ['json']);
                    if (p != null && context.mounted) _try(context, s, () => s.kanaeleExportieren(p));
                  },
          ),
          TextButton.icon(icon: const Icon(Icons.delete_sweep_outlined), label: const Text('Leeren'), onPressed: s.kanaele.isEmpty ? null : s.kanaeleLeeren),
        ],
        child: s.kanaele.isEmpty
            ? const Text('Noch keine Kanäle.', style: TextStyle(color: n8Dim))
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 22,
                  headingRowHeight: 36,
                  dataRowMinHeight: 32,
                  dataRowMaxHeight: 36,
                  columns: const [
                    DataColumn(label: Text('#')),
                    DataColumn(label: Text('Name')),
                    DataColumn(label: Text('RX MHz')),
                    DataColumn(label: Text('TX MHz')),
                    DataColumn(label: Text('Art')),
                    DataColumn(label: Text('CC/TS/TG · Ton')),
                    DataColumn(label: Text('Leistung')),
                    DataColumn(label: Text('Senden')),
                    DataColumn(label: Text('')),
                  ],
                  rows: [
                    for (var i = 0; i < s.kanaele.length; i++)
                      () {
                        final k = s.kanaele[i];
                        final d = k.pruefen(g);
                        final col = k.nurHoeren ? n8Dim : !d.allowed ? n8Bad : d.effectiveMw < k.leistungMw ? n8Warn : n8Good;
                        final txt = k.nurHoeren
                            ? 'nur hören'
                            : !d.allowed
                                ? d.reason
                                : d.effectiveMw < k.leistungMw
                                    ? 'mit ${formatMw(d.effectiveMw)}${d.band != null ? ' (${d.band!.name})' : ''}'
                                    : 'frei${d.band != null ? ' (${d.band!.name})' : ''}';
                        return DataRow(cells: [
                          DataCell(Text('${i + 1}')),
                          DataCell(Text(k.name)),
                          DataCell(Text(formatMHz(k.rxHz))),
                          DataCell(Text(k.nurHoeren ? '–' : formatMHz(k.txHz))),
                          DataCell(Text(k.mode == Modulation.dmr ? 'DMR' : 'FM')),
                          DataCell(Text(k.mode == Modulation.dmr
                              ? 'CC${k.farbcode} TS${k.zeitschlitz}${k.sprechgruppe > 0 ? ' TG${k.sprechgruppe}' : ''}'
                              : k.ctcss.isEmpty ? '–' : '${k.ctcss} Hz')),
                          DataCell(DropdownButton<int>(
                            value: g.profile.powerLevelsMw.contains(k.leistungMw) ? k.leistungMw : null,
                            hint: Text(formatMw(k.leistungMw)),
                            underline: const SizedBox(),
                            isDense: true,
                            items: [for (final l in g.profile.powerLevelsMw) DropdownMenuItem(value: l, child: Text(formatMw(l)))],
                            onChanged: (v) => s.kanalAendern(i, k..leistungMw = v!),
                          )),
                          DataCell(Text(txt, style: TextStyle(color: col))),
                          DataCell(IconButton(icon: const Icon(Icons.close, size: 18), tooltip: 'Löschen', onPressed: () => s.kanalLoeschen(i))),
                        ]);
                      }(),
                  ],
                ),
              ),
      ),
    ]);
  }
}

// ───────────────────────────── Band- & Frequenzpläne ─────────────────────────────

class PlaenePage extends StatefulWidget {
  final AppState s;
  final void Function(String) go;
  const PlaenePage({super.key, required this.s, required this.go});
  @override
  State<PlaenePage> createState() => _PlaenePageState();
}

class _PlaenePageState extends State<PlaenePage> {
  String? bandplan;

  AppState get s => widget.s;

  @override
  Widget build(BuildContext context) {
    final bps = s.bandplaene;
    final bp = bps.firstWhere((b) => b.name == bandplan, orElse: () => bps.first);
    final eigeneBp = (s.db?.liste('bandplaene') ?? const <Eintrag>[]).map((e) => e.name).toSet();
    final eigeneFp = (s.db?.liste('frequenzplaene') ?? const <Eintrag>[]).map((e) => e.name).toSet();
    final g = s.g;
    return N8Page(title: 'Band- & Frequenzpläne', children: [
      N8Block(
        title: 'Frequenzpläne',
        icon: Icons.playlist_add,
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.upload_file),
            label: const Text('Importieren …'),
            onPressed: () async {
              final p = await _open('Frequenzplan importieren (JSON, CSV oder CHIRP-CSV)', ['json', 'csv']);
              if (p != null && context.mounted) _try(context, s, () => s.frequenzplanImportieren(p));
            },
          ),
        ],
        child: Column(children: [
          for (final f in s.frequenzplaene)
            () {
              final ok = f.kanaele.where((k) => k.pruefen(g).allowed).length;
              final empfang = f.kanaele.where((k) => k.empfangbar(g.profile)).length;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(empfang == 0 ? Icons.block : Icons.radio, color: empfang == 0 ? n8Dim : n8Blue),
                title: Text(f.name),
                subtitle: Text('${f.kanaele.length} Kanäle · ${f.hinweis} · senden in ${g.betriebsart.label}: $ok'
                    '${empfang == 0 ? ' · außerhalb des Empfangsbereichs' : ''}'),
                trailing: Wrap(spacing: 4, children: [
                  if (eigeneFp.contains(f.name))
                    IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Löschen', onPressed: () => setState(() => s.planLoeschen('frequenzplaene', f.name))),
                  FilledButton.tonal(
                    onPressed: empfang == 0 ? null : () => s.kanaeleHinzufuegen(f.kanaele.where((k) => k.empfangbar(g.profile)), '„${f.name}“'),
                    child: const Text('Übernehmen'),
                  ),
                ]),
              );
            }(),
        ]),
      ),
      N8Block(
        title: 'Bandplan',
        icon: Icons.table_chart_outlined,
        actions: [
          DropdownButton<String>(
            value: bp.name,
            underline: const SizedBox(),
            items: [for (final b in bps) DropdownMenuItem(value: b.name, child: Text(b.name))],
            onChanged: (v) => setState(() => bandplan = v),
          ),
          if (eigeneBp.contains(bp.name))
            IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'Löschen', onPressed: () => setState(() {
                  s.planLoeschen('bandplaene', bp.name);
                  bandplan = null;
                })),
          TextButton.icon(
            icon: const Icon(Icons.upload_file),
            label: const Text('Importieren …'),
            onPressed: () async {
              final p = await _open('Bandplan importieren (JSON oder CSV)', ['json', 'csv']);
              if (p != null && context.mounted) _try(context, s, () => s.bandplanImportieren(p));
            },
          ),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Quelle: ${bp.quelle}', style: const TextStyle(color: n8Dim)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 22,
              headingRowHeight: 36,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 40,
              columns: const [
                DataColumn(label: Text('Band')),
                DataColumn(label: Text('von MHz')),
                DataColumn(label: Text('bis MHz')),
                DataColumn(label: Text('Nutzung')),
                DataColumn(label: Text('Betriebsart')),
                DataColumn(label: Text('GD-73')),
              ],
              rows: [
                for (final seg in bp.segmente)
                  () {
                    final geraet = g.profile.canTx(seg.loHz) || g.profile.canTx(seg.hiHz);
                    return DataRow(cells: [
                      DataCell(Text(seg.band)),
                      DataCell(Text(formatMHz(seg.loHz, digits: 4))),
                      DataCell(Text(formatMHz(seg.hiHz, digits: 4))),
                      DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: Text(seg.use))),
                      DataCell(Text(seg.mode)),
                      DataCell(Text(!geraet ? 'außerhalb' : seg.tx ? 'senden' : 'nur hören',
                          style: TextStyle(color: !geraet ? n8Dim : seg.tx ? n8Good : n8Warn))),
                    ]);
                  }(),
              ],
            ),
          ),
        ]),
      ),
      const N8Note('Importformate: Bandplan als JSON {"name", "segmente": [{band, von, bis, nutzung, betriebsart, senden}]} '
          'oder CSV band;von;bis;nutzung;betriebsart;senden. Frequenzplan als JSON {"name", "kanaele": [{name, rx, tx, mode, '
          'cc, ts, ctcss, tg}]}, CSV name;rx;tx;mode;cc;ts;ctcss;tg oder CHIRP-CSV. Frequenzen in MHz. Beispiele: docs/import/.'),
    ]);
  }
}

// ───────────────────────────── Relais ─────────────────────────────

class RelaisPage extends StatefulWidget {
  final AppState s;
  const RelaisPage({super.key, required this.s});
  @override
  State<RelaisPage> createState() => _RelaisPageState();
}

class _RelaisPageState extends State<RelaisPage> {
  late final TextEditingController loc = TextEditingController(text: widget.s.locator);
  late final TextEditingController url = TextEditingController(text: widget.s.db?.setting('relaisUrl') ?? '');
  late double km = widget.s.radiusKm;
  final Set<int> wahl = {};

  AppState get s => widget.s;

  @override
  Widget build(BuildContext context) {
    final list = s.relaisGefiltert;
    return N8Page(title: 'Relais & RepeaterMap', children: [
      N8Pair(
        N8Block(
          title: 'Relaisliste laden',
          icon: Icons.cloud_download_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('RepeaterMap lädt die FM- und DMR-Relais auf 70 cm im Umkreis deines Locators von repeatermap.de, '
                'ohne Zugangsschlüssel. CTCSS-Ton und Farbcode übernimmt die App aus den Bemerkungen, wenn sie dort '
                'stehen. Sonst gilt kein Ton und CC 1, deshalb im Kanal prüfen.'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                icon: const Icon(Icons.my_location),
                label: Text(locatorToLatLon(loc.text) == null ? 'RepeaterMap: erst Locator eintragen' : 'RepeaterMap um ${loc.text.toUpperCase()} laden'),
                onPressed: s.busy || locatorToLatLon(loc.text) == null
                    ? null
                    : () async {
                        s.umkreis(loc.text, km);
                        await s.repeatermapUmkreis();
                        setState(wahl.clear);
                      },
              ),
            ),
            const SizedBox(height: 16),
            const Text('Aus einer Datei: gespeicherte Such- oder Umkreisseite oder JSON-Export von repeatermap.de, '
                'rptrs.json von RadioID.net oder CHIRP-CSV.'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.upload_file),
                label: const Text('Datei importieren …'),
                onPressed: () async {
                  final p = await _open('Relaisliste importieren', ['json', 'csv', 'html', 'htm']);
                  if (p == null || !context.mounted) return;
                  _try(context, s, () => s.relaisAusText(File(p).readAsStringSync(), p.split(RegExp(r'[/\\]')).last));
                  setState(wahl.clear);
                },
              ),
            ),
            const SizedBox(height: 16),
            const Text('Oder eine andere Adresse, z. B. RadioID.net: https://radioid.net/static/rptrs.json'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: url, decoration: const InputDecoration(labelText: 'Adresse (URL)'))),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: s.busy || url.text.trim().isEmpty
                    ? null
                    : () async {
                        s.db?.setSetting('relaisUrl', url.text.trim());
                        await s.relaisLaden(url.text.trim());
                        setState(wahl.clear);
                      },
                child: const Text('Laden'),
              ),
            ]),
          ]),
        ),
        N8Block(
          title: 'Filter',
          icon: Icons.filter_alt_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Gezeigt werden nur Relais, die das ${s.g.profile.name} empfangen und senden kann.'),
            const SizedBox(height: 12),
            TextField(
              controller: loc,
              maxLength: 6,
              decoration: const InputDecoration(labelText: 'Eigener Locator (z. B. JO42NG)', counterText: ''),
              onChanged: (v) => setState(() => s.umkreis(v, km)),
            ),
            const SizedBox(height: 12),
            Row(children: [
              const Text('Umkreis'),
              Expanded(
                child: Slider(value: km, min: 10, max: 300, divisions: 29, label: '${km.round()} km', onChanged: (v) {
                  setState(() => km = v);
                  s.umkreis(loc.text, v);
                }),
              ),
              SizedBox(width: 60, child: Text('${km.round()} km')),
            ]),
            KV('Geladen', s.relais.isEmpty ? '–' : '${s.relais.length} aus ${s.relaisQuelle}'),
            KV('Passend', '${list.length}'),
          ]),
        ),
      ),
      N8Block(
        title: '${list.length} Relais',
        icon: Icons.cell_tower,
        actions: [
          TextButton(onPressed: list.isEmpty ? null : () => setState(() => wahl.length == list.length ? wahl.clear() : wahl.addAll(List.generate(list.length, (i) => i))), child: Text(wahl.length == list.length && list.isNotEmpty ? 'Keine' : 'Alle')),
          FilledButton.icon(
            icon: const Icon(Icons.playlist_add),
            label: Text('${wahl.length} als Kanäle übernehmen'),
            onPressed: wahl.isEmpty
                ? null
                : () {
                    s.kanaeleHinzufuegen([for (final i in wahl) ...list[i].kanaele()], 'der Relaisliste');
                    setState(wahl.clear);
                  },
          ),
        ],
        child: list.isEmpty
            ? const Text('Noch keine Relais geladen – oder keins passt zum Filter.', style: TextStyle(color: n8Dim))
            : Column(children: [
                for (var i = 0; i < list.length && i < 300; i++)
                  () {
                    final r = list[i];
                    final home = locatorToLatLon(s.locator), p = r.position;
                    final dist = home != null && p != null
                        ? ' · ${distanceKm(home.lat, home.lon, p.lat, p.lon).round()} km'
                        : r.entfernungKm != null
                            ? ' · ${r.entfernungKm!.round()} km'
                            : '';
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: wahl.contains(i),
                      onChanged: (v) => setState(() => v == true ? wahl.add(i) : wahl.remove(i)),
                      title: Text('${r.call}  ${r.qth}${r.locator.isEmpty ? '' : '  (${r.locator})'}'),
                      subtitle: Text('${r.mode == Modulation.dmr ? 'DMR CC${r.farbcode}' : 'FM${r.ctcss.isEmpty ? '' : ' ${r.ctcss} Hz'}'} · '
                          'RX ${formatMHz(r.rxHz)} · Ablage ${(r.ablageHz / 1e6).toStringAsFixed(1).replaceAll('.', ',')} MHz$dist'
                          '${r.bemerkung.isEmpty ? '' : '\n${r.bemerkung}'}'),
                    );
                  }(),
                if (list.length > 300) Text('… und ${list.length - 300} weitere. Filter enger stellen.', style: const TextStyle(color: n8Dim)),
              ]),
      ),
      if (s.g.betriebsart == Betriebsart.freifunk)
        const N8Note('Freifunk ist eingestellt: Relaiskanäle sind Amateurfunk und bleiben auf dem Funkgerät „nur hören“, bis du auf AFU umschaltest.',
            color: n8Warn, icon: Icons.info_outline),
    ]);
  }
}

// ───────────────────────────── Sicherheit ─────────────────────────────

class SicherheitPage extends StatelessWidget {
  final AppState s;
  const SicherheitPage({super.key, required this.s});

  Future<void> _passwort(BuildContext context) async {
    final a = TextEditingController(), b = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Passwort ändern'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Leer lassen, um ohne Passwort zu arbeiten (die Datei bleibt verschlüsselt).'),
          const SizedBox(height: 12),
          TextField(controller: a, obscureText: true, decoration: const InputDecoration(labelText: 'Neues Passwort')),
          const SizedBox(height: 8),
          TextField(controller: b, obscureText: true, decoration: const InputDecoration(labelText: 'Wiederholen')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ändern')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (a.text != b.text) return toast(context, 'Die Passwörter sind verschieden.', error: true);
    if (a.text.isNotEmpty && a.text.length < 6) return toast(context, 'Mindestens 6 Zeichen.', error: true);
    final cfg = s.dbConfig!;
    s.db!.rekey(cfg, a.text);
    cfg.password = a.text.isNotEmpty;
    N8Db.saveConfig(s.dataDir, cfg);
    s.say(a.text.isEmpty ? 'Passwort entfernt (Datei bleibt verschlüsselt).' : 'Passwort geändert.');
  }

  @override
  Widget build(BuildContext context) {
    final enc = N8Db.encryptedOnDisk(s.dataDir);
    return N8Page(title: 'Datenbank & Sicherheit', children: [
      N8Block(
        title: 'Verschlüsselte Datenbank',
        icon: Icons.lock_outline,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KV('Status', enc ? 'verschlüsselt (SQLite3MultipleCiphers, ChaCha20-Poly1305)' : 'NICHT verschlüsselt', color: enc ? n8Good : n8Bad),
          KV('Schlüssel', 'PBKDF2-HMAC-SHA256, $pbkdf2Rounds Runden, Salz aus dem Einrichtungs-Assistenten'),
          KV('Passwort', s.dbConfig?.password == true ? 'gesetzt' : 'keins'),
          KV('Ordner', s.dataDir),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(icon: const Icon(Icons.key), label: const Text('Passwort ändern …'), onPressed: s.db == null ? null : () => _passwort(context)),
          ),
        ]),
      ),
    ]);
  }
}

// ───────────────────────────── Kontakte & Sprechgruppen ─────────────────────────────

class KontaktePage extends StatefulWidget {
  final AppState s;
  const KontaktePage({super.key, required this.s});
  @override
  State<KontaktePage> createState() => _KontaktePageState();
}

class _KontaktePageState extends State<KontaktePage> {
  final praefix = TextEditingController(text: 'DA DB DC DD DF DG DH DJ DK DL DM DN DO');
  final tg = TextEditingController(), tgName = TextEditingController();
  bool ersetzen = true;

  @override
  void dispose() {
    praefix.dispose();
    tg.dispose();
    tgName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return N8Page(title: 'Kontakte & Sprechgruppen', children: [
      GeraetBlock(s: s),
      N8Block(
        title: '${s.kontakte.length} von $kontakteMax Kontakten',
        icon: Icons.contacts_outlined,
        actions: [
          TextButton.icon(
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('Leeren'),
              onPressed: s.kontakte.isEmpty ? null : s.kontakteLeeren),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(
              'CSV mit Spalten für DMR-ID, Rufzeichen und Name einlesen, z. B. die Nutzerliste von radioid.net '
              '(user.csv). Das Gerät fasst 600 Kontakte – darum nach Rufzeichen-Anfang filtern.',
              style: TextStyle(color: n8Dim)),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
                width: 420,
                child: TextField(
                    controller: praefix,
                    decoration: const InputDecoration(labelText: 'Nur Rufzeichen mit diesem Anfang (leer = alle)'))),
            FilterChip(label: const Text('Liste ersetzen'), selected: ersetzen, onSelected: (v) => setState(() => ersetzen = v)),
            FilledButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('CSV einlesen …'),
              onPressed: () async {
                final p = await _open('Kontakte (CSV)', ['csv', 'txt']);
                if (p != null && context.mounted) {
                  _try(context, s, () => s.kontakteImportieren(File(p).readAsStringSync(), praefix.text, ersetzen: ersetzen));
                }
              },
            ),
          ]),
          const SizedBox(height: 8),
          if (s.kontakte.isNotEmpty)
            SizedBox(
              height: 320,
              child: ListView.builder(
                itemCount: s.kontakte.length,
                itemBuilder: (_, i) {
                  final k = s.kontakte[i];
                  return ListTile(
                    dense: true,
                    title: Text('${k.rufzeichen}  ${k.name}'),
                    subtitle: Text('ID ${k.id}'),
                    trailing: IconButton(icon: const Icon(Icons.close, size: 18), tooltip: 'Löschen', onPressed: () => s.kontaktLoeschen(i)),
                  );
                },
              ),
            ),
        ]),
      ),
      N8Block(
        title: '${s.sprechgruppen.length} von $sprechgruppenMax Sprechgruppen',
        icon: Icons.groups_outlined,
        actions: [
          TextButton.icon(
              icon: const Icon(Icons.restart_alt),
              label: const Text('Standard'),
              onPressed: () {
                for (final g in standardSprechgruppen()) {
                  s.sprechgruppeSetzen(g);
                }
              }),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(width: 140, child: TextField(controller: tg, decoration: const InputDecoration(labelText: 'TG'), keyboardType: TextInputType.number)),
            SizedBox(width: 240, child: TextField(controller: tgName, decoration: const InputDecoration(labelText: 'Name (16 Zeichen)'))),
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Hinzufügen'),
              onPressed: () {
                final n = int.tryParse(tg.text.trim());
                if (n == null || n <= 0 || n > 0xFFFFFF) {
                  toast(context, 'TG: Zahl von 1 bis 16777215', error: true);
                  return;
                }
                s.sprechgruppeSetzen(Sprechgruppe(n, tgName.text.trim().isEmpty ? 'TG $n' : tgName.text.trim()));
                tg.clear();
                tgName.clear();
              },
            ),
          ]),
          const SizedBox(height: 8),
          for (var i = 0; i < s.sprechgruppen.length; i++)
            ListTile(
              dense: true,
              title: Text('TG ${s.sprechgruppen[i].tg}  ${s.sprechgruppen[i].name}'),
              trailing: IconButton(icon: const Icon(Icons.close, size: 18), tooltip: 'Löschen', onPressed: () => s.sprechgruppeLoeschen(i)),
            ),
        ]),
      ),
    ]);
  }
}
