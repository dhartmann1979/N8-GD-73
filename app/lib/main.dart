// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// N8-GD-73: Firmware-Flasher für das Radioddity GD-73 im N8-Design (Windows, Linux, macOS)
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'src/db.dart';
import 'src/state.dart';
import 'ui/cps_pages.dart';
import 'ui/setup.dart';
import 'ui/sonde_page.dart';
import 'ui/tasten_page.dart';
import 'ui/pages.dart';
import 'ui/theme.dart';

const appVersion = '1.8.0';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = p.join((await getApplicationSupportDirectory()).path, 'N8-GD-73');
  Directory(dir).createSync(recursive: true);
  runApp(N8App(dataDir: dir, startPage: Platform.environment['N8_START_PAGE'] ?? 'home'));
}

class N8App extends StatefulWidget {
  final String dataDir;
  final String startPage;
  /// Für Tests: ohne Datenbank direkt starten
  final AppState? state;
  const N8App({super.key, required this.dataDir, this.startPage = 'home', this.state});
  @override
  State<N8App> createState() => _N8AppState();
}

class _N8AppState extends State<N8App> {
  AppState? state;
  DbConfig? config;

  @override
  void initState() {
    super.initState();
    state = widget.state;
    if (state == null) {
      config = N8Db.loadConfig(widget.dataDir);
      if (config != null && !config!.password) _open('');
    }
  }

  String? _open(String password) {
    try {
      final db = N8Db.open(widget.dataDir, config!, password);
      final s = AppState(widget.dataDir, db: db, dbConfig: config);
      // Für Screenshots der Doku: N8_START_PAGE wählt eine Seite und die zwischengespeicherte Originalfirmware
      if (widget.startPage != 'home') s.useStock();
      final rf = Platform.environment['N8_RELAIS_DATEI'];
      if (rf != null && File(rf).existsSync()) s.relaisAusText(File(rf).readAsStringSync(), 'Beispieldatei');
      setState(() => state = s);
      final from = db.setting('updatedFrom');
      if (from != null && from != appVersion) {
        s.say('App aktualisiert: $from → $appVersion.');
        db.setSetting('updatedFrom', appVersion);
      }
      // Wie der N8-Client: beim Start nach neuer App und Firmware auf GitHub sehen (nicht bei Doku-Screenshots)
      if (widget.startPage == 'home') s.checkUpdates();
      if (widget.startPage == 'update') s.checkUpdates(manual: true); // Doku-Bild: ohne Selbst-Update
      return null;
    } catch (e) {
      return '$e';
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (state != null) {
      home = Shell(state: state!, startPage: widget.startPage);
    } else if (config == null) {
      home = SetupWizard(onDone: (c, pw) {
        N8Db.saveConfig(widget.dataDir, c);
        config = c;
        _open(pw);
      });
    } else {
      home = UnlockPage(onUnlock: _open);
    }
    return MaterialApp(
      title: 'N8-GD-73',
      debugShowCheckedModeBanner: false,
      theme: n8Theme(),
      home: home,
    );
  }
}

/// Die Kopfzeile wie beim ADN-FRN-Server: Logo, Titel, rechts Status
class N8Header extends StatelessWidget {
  final String subtitle;
  final List<Widget> trailing;
  const N8Header({super.key, this.subtitle = '', this.trailing = const []});
  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(
          color: Color(0xFF0E1424),
          border: Border(bottom: BorderSide(color: n8Blue, width: 2)),
        ),
        child: Row(children: [
          Image.asset('assets/n8_logo.png', height: 30, filterQuality: FilterQuality.medium),
          const SizedBox(width: 14),
          const Text('GD-73 Flasher', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(width: 12),
            Expanded(child: Text('·  $subtitle', style: const TextStyle(color: n8Dim), overflow: TextOverflow.ellipsis)),
          ] else
            const Spacer(),
          ...trailing,
        ]),
      );
}

class NavItem {
  final String id, label;
  final IconData icon;
  const NavItem(this.id, this.label, this.icon);
}

class NavGroup {
  final String label;
  final IconData icon;
  final List<NavItem> items;
  const NavGroup(this.label, this.icon, this.items);
}

const navTree = [
  NavGroup('Übersicht', Icons.dashboard_outlined, [NavItem('home', 'Übersicht', Icons.dashboard_outlined)]),
  NavGroup('Gerät', Icons.settings_input_component_outlined, [
    NavItem('connect', 'Verbindung', Icons.usb),
    NavItem('betriebsart', 'Betriebsart AFU / Freifunk', Icons.swap_horiz),
  ]),
  NavGroup('CPS', Icons.list_alt, [
    NavItem('grundeinstellungen', 'Grundeinstellungen', Icons.tune),
    NavItem('kanaele', 'Kanäle', Icons.radio),
    NavItem('kontakte', 'Kontakte & Sprechgruppen', Icons.contacts_outlined),
    NavItem('plaene', 'Band- & Frequenzpläne', Icons.table_chart_outlined),
    NavItem('relais', 'Relais & RepeaterMap', Icons.cell_tower),
  ]),
  NavGroup('Firmware', Icons.memory, [
    NavItem('flash', 'Firmware flashen', Icons.system_update_alt),
    NavItem('analyse', 'Firmware-Analyse', Icons.analytics_outlined),
    NavItem('sonde', 'Sonde: am Gerät messen', Icons.biotech_outlined),
    NavItem('tasten', 'Tasten-Assistent', Icons.touch_app_outlined),
  ]),
  NavGroup('System', Icons.settings_outlined, [
    NavItem('update', 'Aktualisierung', Icons.system_update),
    NavItem('sicherheit', 'Datenbank & Sicherheit', Icons.lock_outline),
    NavItem('log', 'Protokoll', Icons.receipt_long_outlined),
    NavItem('about', 'Über & Impressum', Icons.info_outline),
  ]),
];

class Shell extends StatefulWidget {
  final AppState state;
  final String startPage;
  const Shell({super.key, required this.state, this.startPage = 'home'});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  String page = 'home';
  final Set<String> open = {}; // Gruppen standardmäßig zugeklappt

  @override
  void initState() {
    super.initState();
    page = widget.startPage;
    for (final g in navTree) {
      if (g.items.any((i) => i.id == page)) open.add(g.label);
    }
  }

  void go(String id) => setState(() {
        page = id;
        for (final g in navTree) {
          if (g.items.any((i) => i.id == id)) open.add(g.label);
        }
      });

  Widget _page(AppState s) => switch (page) {
        'connect' => ConnectPage(s: s),
        'betriebsart' => BetriebsartPage(s: s),
        'grundeinstellungen' => GrundeinstellungenPage(s: s),
        'kanaele' => KanaelePage(s: s, go: go),
        'kontakte' => KontaktePage(s: s),
        'plaene' => PlaenePage(s: s, go: go),
        'relais' => RelaisPage(s: s),
        'sicherheit' => SicherheitPage(s: s),
        'flash' => FlashPage(s: s),
        'analyse' => AnalysePage(s: s),
        'sonde' => SondePage(s: s),
        'tasten' => TastenPage(s: s),
        'log' => LogPage(s: s),
        'update' => UpdatePage(s: s),
        'about' => const AboutPage(version: appVersion),
        _ => HomePage(s: s, go: go),
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Scaffold(
        body: Column(children: [
          N8Header(subtitle: s.status, trailing: [
            if (s.busy)
              const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
            BetriebsartBadge(s.g.betriebsart),
            const SizedBox(width: 16),
            Icon(Icons.usb, size: 18, color: s.chipId == null ? n8Dim : n8Blue),
            const SizedBox(width: 6),
            Text(s.chipId == null ? 'kein Funkgerät' : 'GD-73 ${s.chipId}', style: const TextStyle(color: n8Dim)),
          ]),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                width: 250,
                decoration: const BoxDecoration(border: Border(right: BorderSide(color: n8Line))),
                child: Material(
                  color: const Color(0xFF0E1424),
                  child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
                  for (final g in navTree)
                    if (g.items.length == 1)
                      _leaf(g.items.first, 0)
                    else ...[
                      ListTile(
                        dense: true,
                        leading: Icon(g.icon, size: 20, color: n8Dim),
                        title: Text(g.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: Icon(open.contains(g.label) ? Icons.expand_more : Icons.chevron_right, size: 18),
                        onTap: () => setState(() => open.contains(g.label) ? open.remove(g.label) : open.add(g.label)),
                      ),
                      if (open.contains(g.label)) for (final i in g.items) _leaf(i, 1),
                    ],
                  ]),
                ),
              ),
              Expanded(child: _page(s)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _leaf(NavItem i, int depth) {
    final sel = page == i.id;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(
        color: sel ? n8Blue.withValues(alpha: 0.15) : null,
        borderRadius: BorderRadius.circular(6),
        border: sel ? const Border(left: BorderSide(color: n8Blue, width: 3)) : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(left: 12.0 + depth * 18, right: 8),
          leading: Icon(i.icon, size: 18, color: sel ? n8Blue : n8Dim),
          title: Text(i.label, style: TextStyle(color: sel ? n8Blue : null)),
          onTap: () => go(i.id),
        ),
      ),
    );
  }
}
