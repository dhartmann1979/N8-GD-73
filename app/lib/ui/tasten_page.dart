// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Firmware › Tasten-Assistent: führt durch alle Tasten und Buchsen des GD-73 und erkennt über die Sonde, an welchem
// Pin jede hängt (direkt oder in der Tastenmatrix). Die Skizze ist eine eigene Zeichnung nach dem Handbuch, kein
// Herstellerbild.

import 'dart:io';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:n8_gd73/n8_gd73.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../src/state.dart';
import 'pages.dart';
import 'theme.dart';

class TastenPage extends StatelessWidget {
  final AppState s;
  const TastenPage({super.key, required this.s});

  Future<void> _speichern(BuildContext context) async {
    try {
      final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
      final f = File(p.join(dir.path, 'gd73-tastenbelegung.txt'));
      await f.writeAsString(s.tastenText);
      if (context.mounted) toast(context, 'Gespeichert: ${f.path}');
    } catch (e) {
      if (context.mounted) toast(context, 'Speichern ging nicht: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = s.sonde != null && s.sondeInfo != null;
    final e = s.tastenAktuell;
    return N8Page(title: 'Tasten-Assistent', children: [
      const N8Note(
          'Der Assistent zeigt auf der Skizze, welche Taste du drücken sollst, und erkennt selbst, an welchem Pin sie '
          'hängt. Die Fronttasten sitzen in einer Matrix: Dafür schaltet die Sonde nacheinander vier Spalten-Pins '
          '(B7, B13, B24, B27) kurz auf 0 und stellt sie beim Anhalten wieder zurück. Voraussetzung: Die Sonde läuft '
          'und ist unter „Sonde: am Gerät messen“ verbunden.',
          icon: Icons.touch_app_outlined),
      N8Pair(
        N8Block(
          title: 'GD-73',
          icon: Icons.phone_android,
          child: SizedBox(
            height: 520,
            child: Center(
              child: AspectRatio(
                aspectRatio: 360 / 520,
                child: LayoutBuilder(builder: (context, c) {
                  final sk = Gd73Skizze(
                    aktuell: e?.id,
                    zuordnung: s.tastenZuordnung,
                  );
                  return GestureDetector(
                    onTapDown: (d) {
                      final id = sk.treffer(d.localPosition, c.biggest);
                      if (id == null) return;
                      final i = gd73Bedienelemente.indexWhere((x) => x.id == id);
                      if (i >= 0) s.tastenWaehlen(i);
                    },
                    child: CustomPaint(painter: sk, size: c.biggest),
                  );
                }),
              ),
            ),
          ),
        ),
        N8Block(
          title: 'Ablauf',
          icon: Icons.checklist,
          actions: [
            FilledButton.icon(
              icon: Icon(s.tastenLaeuft ? Icons.stop : Icons.play_arrow),
              label: Text(s.tastenLaeuft ? 'Anhalten' : 'Starten'),
              onPressed: on ? (s.tastenLaeuft ? s.tastenStoppen : s.tastenStarten) : null,
            ),
          ],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KV('Sonde', on ? 'verbunden' : 'nicht verbunden', color: on ? n8Good : n8Bad),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: n8Panel2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: e == null ? n8Good : n8Blue),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e == null ? 'Fertig' : (e.stecker ? 'Einstecken: ${e.name}' : 'Drücken: ${e.name}'),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: n8Blue)),
                if (e != null && e.hinweis.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(e.hinweis, style: const TextStyle(color: n8Dim)),
                ],
                const SizedBox(height: 8),
                Text(e == null ? 'Alle Bedienelemente durch. Tabelle kopieren und schicken.' : s.tastenStatus),
              ]),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 8, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.skip_next),
                label: const Text('Überspringen'),
                onPressed: e == null ? null : s.tastenUeberspringen,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.undo),
                label: const Text('Zurück'),
                onPressed: s.tastenIndex == 0 ? null : () => s.tastenWaehlen(s.tastenIndex - 1),
              ),
              TextButton.icon(
                icon: const Icon(Icons.restart_alt),
                label: const Text('Neu beginnen'),
                onPressed: s.tastenZuruecksetzen,
              ),
            ]),
            const SizedBox(height: 16),
            const Text('Tipp: Auf ein Element in der Skizze klicken, um es (nochmal) zu messen.',
                style: TextStyle(color: n8Dim)),
          ]),
        ),
      ),
      N8Block(
        title: 'Ergebnis',
        icon: Icons.table_chart_outlined,
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Kopieren'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: s.tastenText));
              toast(context, 'Tabelle kopiert');
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.save_alt),
            label: const Text('Speichern'),
            onPressed: () => _speichern(context),
          ),
        ],
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Bedienelement')),
            DataColumn(label: Text('Ort')),
            DataColumn(label: Text('Pin')),
          ],
          rows: [
            for (final x in gd73Bedienelemente)
              DataRow(cells: [
                DataCell(Text(x.name)),
                DataCell(Text(switch (x.ort) {
                  Ort.front => 'Front',
                  Ort.links => 'links',
                  Ort.rechts => 'rechts',
                  Ort.oben => 'oben',
                  Ort.unten => 'unten',
                })),
                DataCell(Text(switch (s.tastenZuordnung[x.id]) {
                  null => '–',
                  final t when t.isEmpty => 'keine Änderung',
                  final t => t.map((y) => y.text).join('; '),
                })),
              ]),
          ],
        ),
      ),
    ]);
  }
}

/// Eigene Skizze des GD-73 (Vorderansicht mit Seitentasten und Oberseite), nach dem Bild im Handbuch gezeichnet.
class Gd73Skizze extends CustomPainter {
  final String? aktuell;
  final Map<String, List<Treffer>> zuordnung;
  Gd73Skizze({required this.aktuell, required this.zuordnung});

  // Alles in einem 360 × 520-Raster, wird auf die Fläche skaliert
  static const _w = 360.0;
  static final Rect _body = Rect.fromLTWH(80, 60, 200, 420);
  static final Map<String, Rect> _elemente = {
    'ptt': Rect.fromLTWH(62, 170, 18, 90),
    'seite': Rect.fromLTWH(64, 272, 16, 40),
    'lauter': Rect.fromLTWH(280, 160, 16, 40),
    'leiser': Rect.fromLTWH(280, 206, 16, 40),
    'ein': Rect.fromLTWH(280, 262, 16, 46),
    'menu': Rect.fromLTWH(100, 372, 50, 34),
    'auf': Rect.fromLTWH(155, 372, 50, 34),
    'esc': Rect.fromLTWH(210, 372, 50, 34),
    'p1': Rect.fromLTWH(100, 414, 50, 34),
    'ab': Rect.fromLTWH(155, 414, 50, 34),
    'p2': Rect.fromLTWH(210, 414, 50, 34),
    'kopfhoerer': Rect.fromLTWH(196, 38, 30, 22),
  };
  static const Map<String, String> _beschriftung = {
    'ptt': 'PTT',
    'seite': 'S',
    'lauter': '+',
    'leiser': '–',
    'ein': '⏻',
    'menu': 'MENU',
    'auf': '▲',
    'esc': 'ESC',
    'p1': 'P1',
    'ab': '▼',
    'p2': 'P2',
    'kopfhoerer': '🎧',
  };

  /// Welches Element liegt unter [pos]? (Fläche [size])
  String? treffer(Offset pos, Size size) {
    final k = size.width / _w;
    final q = Offset(pos.dx / k, pos.dy / k);
    for (final e in _elemente.entries) {
      if (e.value.inflate(6).contains(q)) return e.key;
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / _w;
    canvas.scale(k, k);
    final line = Paint()
      ..color = n8Line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final fill = Paint()..color = n8Panel2;

    // Antenne links oben, Gehäuse
    final ant = RRect.fromRectAndRadius(const Rect.fromLTWH(92, 10, 46, 70), const Radius.circular(18));
    canvas.drawRRect(ant, fill);
    canvas.drawRRect(ant, line);
    final body = RRect.fromRectAndRadius(_body, const Radius.circular(34));
    canvas.drawRRect(body, fill);
    canvas.drawRRect(body, line..color = n8Dim);
    line.color = n8Line;

    // Taschenlampe und Status-LED oben rechts (nur Zeichnung)
    canvas.drawCircle(const Offset(246, 52), 6, Paint()..color = n8Dim.withValues(alpha: 0.5));
    canvas.drawCircle(const Offset(264, 70), 4, Paint()..color = n8Good.withValues(alpha: 0.7));
    _text(canvas, 'LED', const Offset(290, 64), 10, n8Dim);

    // Lautsprecher-Schlitze
    for (var i = 0; i < 4; i++) {
      final y = 110.0 + i * 14;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(118, y, 124, 5), const Radius.circular(3)),
          Paint()..color = n8Line);
    }
    // Display
    final disp = RRect.fromRectAndRadius(const Rect.fromLTWH(112, 200, 136, 150), const Radius.circular(6));
    canvas.drawRRect(disp, Paint()..color = const Color(0xFF0A1420));
    canvas.drawRRect(disp, line);
    _text(canvas, '128 × 64', const Offset(180, 275), 12, n8Dim, center: true);

    // USB unten
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(165, 474, 30, 10), const Radius.circular(3)),
        Paint()..color = n8Dim.withValues(alpha: 0.6));
    _text(canvas, 'USB', const Offset(180, 500), 10, n8Dim, center: true);

    // Bedienelemente
    for (final e in _elemente.entries) {
      final t = zuordnung[e.key];
      final Color c;
      if (e.key == aktuell) {
        c = n8Blue;
      } else if (t == null) {
        c = n8Panel;
      } else if (t.isEmpty) {
        c = n8Warn.withValues(alpha: 0.6);
      } else {
        c = n8Good.withValues(alpha: 0.75);
      }
      final r = RRect.fromRectAndRadius(e.value, const Radius.circular(7));
      canvas.drawRRect(r, Paint()..color = c);
      canvas.drawRRect(r, Paint()
        ..color = e.key == aktuell ? Colors.white : n8Dim
        ..style = PaintingStyle.stroke
        ..strokeWidth = e.key == aktuell ? 2.5 : 1.2);
      final txt = _beschriftung[e.key] ?? '';
      final vertical = e.value.width < 20;
      final fg = e.key == aktuell || (t != null && t.isNotEmpty) ? Colors.black : Colors.white;
      if (vertical) {
        canvas.save();
        canvas.translate(e.value.center.dx, e.value.center.dy);
        canvas.rotate(-1.5708);
        _text(canvas, txt, Offset.zero, 10, fg, center: true);
        canvas.restore();
      } else {
        _text(canvas, txt, e.value.center, 12, fg, center: true);
      }
      // Pin neben Seitentasten
      if (t != null && t.isNotEmpty && e.value.width < 20) {
        final pin = t.first.spalte == null ? 'P${t.first.pin}' : '${t.first.spalte}×${t.first.pin}';
        final left = e.value.left < 100;
        _text(canvas, pin, Offset(left ? e.value.left - 26 : e.value.right + 26, e.value.center.dy), 10, n8Good,
            center: true);
      }
    }
  }

  void _text(Canvas canvas, String s, Offset at, double size, Color color, {bool center = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center ? at - Offset(tp.width / 2, tp.height / 2) : at - Offset(0, tp.height / 2));
  }

  @override
  bool shouldRepaint(Gd73Skizze old) => old.aktuell != aktuell || true;
}
