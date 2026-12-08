// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Firmware › Sonde: die N8-GD-73-Sonde schreiben, verbinden, GPIO beobachten, Register lesen und schreiben.

import 'package:material_ui/material_ui.dart';
import 'package:n8_gd73/n8_gd73.dart';

import '../src/state.dart';
import 'pages.dart';
import 'theme.dart';

class SondePage extends StatefulWidget {
  final AppState s;
  const SondePage({super.key, required this.s});
  @override
  State<SondePage> createState() => _SondePageState();
}

class _SondePageState extends State<SondePage> {
  final adr = TextEditingController(text: '0x14100000');
  final anzahl = TextEditingController(text: '4');
  final wert = TextEditingController(text: '0x00000000');
  final maske = TextEditingController(text: '0xFFFFFFFF');

  AppState get s => widget.s;

  int? _zahl(TextEditingController c) {
    try {
      return parseZahl(c.text);
    } on FormatException {
      return null;
    }
  }

  Future<void> _schreiben(BuildContext context) async {
    final a = _zahl(adr), v = _zahl(wert), m = _zahl(maske);
    if (a == null || v == null || m == null) return toast(context, 'Adresse, Wert und Maske als Zahl eingeben', error: true);
    if (!schreibenErlaubt(a)) {
      return toast(context, 'Schreiben nur in der Peripherie (0x11000000–0x1415FFFF)', error: true);
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Register schreiben?'),
        content: Text('${adr.text} wird geändert (Maske ${maske.text}). Ein falscher Wert kann das Funkgerät '
            'hängen lassen; dann aus- und einschalten. Pins, die Sender oder Endstufe schalten, nicht anfassen, '
            'solange keine Dummy-Last angeschlossen ist.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Schreiben')),
        ],
      ),
    );
    if (ok == true) s.sondeSchreiben(a, v, m);
  }

  @override
  Widget build(BuildContext context) {
    final on = s.sonde != null && s.sondeInfo != null;
    return N8Page(title: 'Sonde: am Gerät messen', children: [
      const N8Note(
          'Die Sonde ist die erste eigene Firmware für das GD-73. Sie zeigt nichts auf dem Display und funkt nicht. '
          'Sie meldet sich per USB, und diese Seite liest damit Register und Pins des laufenden Funkgeräts. So finden '
          'wir heraus, welche Taste, LED und welcher Baustein an welchem Pin hängt. Die Sonde selbst ändert keinen Pin; '
          'nur „Schreiben“ hier tut das.',
          icon: Icons.biotech_outlined),
      N8Pair(
        N8Block(
          title: '1. Sonde aufs Funkgerät',
          icon: Icons.system_update_alt,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Funkgerät in den Update-Modus bringen (PTT halten und einschalten), dann die Sonde schreiben. '
                'Danach das Funkgerät aus- und wieder einschalten. Das Display bleibt dunkel, das ist richtig.'),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 8, children: [
              FilledButton.icon(
                icon: const Icon(Icons.biotech_outlined),
                label: const Text('Sonde wählen'),
                onPressed: s.busy ? null : s.useSonde,
              ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.flash_on),
                label: const Text('Schreiben'),
                onPressed: s.busy || s.firmware?.isSonde != true ? null : () => s.flash(),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: const Text('Starten (0x33)'),
                onPressed: s.busy ? null : s.startApp,
              ),
            ]),
            const SizedBox(height: 8),
            const Text('„Starten“ bittet den Bootloader im Update-Modus, die Sonde ohne Aus- und Einschalten zu starten, '
                'und sieht 15 s zu, was am USB passiert. Das Ergebnis steht im Protokoll.',
                style: TextStyle(color: n8Dim)),
            const SizedBox(height: 12),
            KV('Gewählt', s.firmware?.name ?? 'keine'),
            const SizedBox(height: 8),
            const Text('Zurück zur Originalfirmware: PTT halten, einschalten, unter Firmware flashen v1.06 schreiben.',
                style: TextStyle(color: n8Dim)),
          ]),
        ),
        N8Block(
          title: '2. Verbinden',
          icon: Icons.usb,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Das Funkgerät mit laufender Sonde per USB anschließen (ohne PTT einschalten).'),
            const SizedBox(height: 12),
            KV('Status', on ? 'verbunden' : s.sonde != null ? 'verbinde …' : 'getrennt', color: on ? n8Good : n8Dim),
            KV('Sonde', s.sondeInfo ?? '–'),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 8, children: [
              FilledButton.icon(
                icon: Icon(on ? Icons.link_off : Icons.link),
                label: Text(on ? 'Trennen' : 'Verbinden'),
                onPressed: on ? s.sondeTrennen : (s.sonde == null ? s.sondeVerbinden : null),
              ),
            ]),
          ]),
        ),
      ),
      N8Pair(
        N8Block(
          title: '3. Pins beobachten',
          icon: Icons.visibility_outlined,
          actions: [
            FilledButton.icon(
              icon: Icon(s.gpioLaeuft ? Icons.stop : Icons.play_arrow),
              label: Text(s.gpioLaeuft ? 'Anhalten' : 'Starten'),
              onPressed: on ? () => s.gpioBeobachten(!s.gpioLaeuft) : null,
            ),
          ],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Liest alle 96 GPIO 20-mal je Sekunde. Drück nacheinander jede Taste, dreh den Regler, steck '
                'Kopfhörer oder Ladekabel: Jede Änderung erscheint unten mit Pin und Pegel.'),
            const SizedBox(height: 12),
            SelectableText(s.gpioTabelle.isEmpty ? '–' : s.gpioTabelle,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
          ]),
        ),
        N8Block(
          title: '4. Register',
          icon: Icons.memory,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(flex: 3, child: TextField(controller: adr, decoration: const InputDecoration(labelText: 'Adresse'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: anzahl, decoration: const InputDecoration(labelText: 'Worte'))),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: on
                    ? () {
                        final a = _zahl(adr), n = _zahl(anzahl);
                        if (a == null || n == null || n < 1 || n > 256) return toast(context, 'Adresse und 1–256 Worte', error: true);
                        s.sondeLesen(a & ~3, n);
                      }
                    : null,
                child: const Text('Lesen'),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(controller: wert, decoration: const InputDecoration(labelText: 'Wert'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: maske, decoration: const InputDecoration(labelText: 'Maske'))),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: on ? () => _schreiben(context) : null, child: const Text('Schreiben')),
            ]),
            const SizedBox(height: 8),
            const Text('GPIO A 0x14020000, B 0x14100000, C 0x14110000: +0x00 Ausgang, +0x04 Richtung, +0x50 Pegel.',
                style: TextStyle(color: n8Dim)),
          ]),
        ),
      ),
      N8Block(
        title: 'Messwerte',
        icon: Icons.receipt_long_outlined,
        actions: [
          TextButton(onPressed: s.sondeZeilen.isEmpty ? null : () => setState(s.sondeZeilen.clear), child: const Text('Leeren')),
        ],
        child: s.sondeZeilen.isEmpty
            ? const Text('Noch nichts gemessen.', style: TextStyle(color: n8Dim))
            : SelectableText(s.sondeZeilen.join('\n'), style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
      ),
    ]);
  }
}
