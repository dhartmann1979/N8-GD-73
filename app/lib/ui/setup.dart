// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Einrichtung der verschlüsselten Datenbank (Salz-Assistent) und Entsperren, übernommen vom N8-GD-88-CPS.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../main.dart' show N8Header;
import '../src/db.dart';
import 'theme.dart';

/// Schritt-für-Schritt-Assistent: Salz für die Verschlüsselung der Datenbank, optionales Passwort
class SetupWizard extends StatefulWidget {
  final void Function(DbConfig, String) onDone;
  const SetupWizard({super.key, required this.onDone});
  @override
  State<SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends State<SetupWizard> {
  int step = 0;
  final salt = TextEditingController(text: newSalt());
  final pw1 = TextEditingController(), pw2 = TextEditingController();
  bool usePassword = false;
  String? error;

  @override
  Widget build(BuildContext context) {
    final steps = <Step>[
      Step(
        title: const Text('Willkommen'),
        isActive: step >= 0,
        content: const Text(
            'N8-GD-73 speichert Grundeinstellungen, Profile, Kanäle, Pläne und das Protokoll in einer verschlüsselten Datenbank '
            '(SQLite3MultipleCiphers, ChaCha20-Poly1305). Dieser Assistent richtet den Schlüssel ein.'),
      ),
      Step(
        title: const Text('Salz'),
        isActive: step >= 1,
        content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Das Salz macht den Schlüssel einmalig. Es wurde zufällig erzeugt; du kannst auch ein eigenes '
              'eintragen (Base64, mindestens 16 Bytes). Es wird neben der Datenbank gespeichert.'),
          const SizedBox(height: 12),
          TextField(controller: salt, decoration: const InputDecoration(labelText: 'Salz (Base64)')),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.casino_outlined),
              label: const Text('Neu erzeugen'),
              onPressed: () => setState(() => salt.text = newSalt()),
            ),
          ),
        ]),
      ),
      Step(
        title: const Text('Passwort (optional)'),
        isActive: step >= 2,
        content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: usePassword,
            onChanged: (v) => setState(() => usePassword = v),
            title: const Text('Datenbank zusätzlich mit Passwort schützen'),
            subtitle: const Text('Dann wird das Passwort bei jedem Start abgefragt. Ohne Passwort bleibt die Datei '
                'verschlüsselt, der Schlüssel hängt aber nur am Salz.'),
          ),
          if (usePassword) ...[
            TextField(controller: pw1, obscureText: true, decoration: const InputDecoration(labelText: 'Passwort')),
            const SizedBox(height: 8),
            TextField(controller: pw2, obscureText: true, decoration: const InputDecoration(labelText: 'Wiederholen')),
          ],
          if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: n8Bad))),
        ]),
      ),
      Step(
        title: const Text('Fertig'),
        isActive: step >= 3,
        content: const Text('Die Datenbank wird jetzt angelegt. Danach geht es mit der Übersicht weiter.'),
      ),
    ];
    return Scaffold(
      body: Column(children: [
        const N8Header(subtitle: 'Einrichtung'),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Stepper(
                currentStep: step,
                steps: steps,
                onStepTapped: (i) => setState(() => step = i < step ? i : step),
                onStepCancel: step == 0 ? null : () => setState(() => step--),
                onStepContinue: () {
                  setState(() => error = null);
                  if (step == 1) {
                    try {
                      if (base64Decoded(salt.text.trim()).length < 16) throw const FormatException();
                    } catch (_) {
                      toast(context, 'Das Salz muss Base64 mit mindestens 16 Bytes sein.', error: true);
                      return;
                    }
                  }
                  if (step == 2 && usePassword) {
                    if (pw1.text.length < 6) return setState(() => error = 'Mindestens 6 Zeichen.');
                    if (pw1.text != pw2.text) return setState(() => error = 'Die Passwörter sind verschieden.');
                  }
                  if (step < 3) return setState(() => step++);
                  widget.onDone(DbConfig(salt.text.trim(), usePassword), usePassword ? pw1.text : '');
                },
                controlsBuilder: (context, d) => Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Row(children: [
                    FilledButton(onPressed: d.onStepContinue, child: Text(step == 3 ? 'Datenbank anlegen' : 'Weiter')),
                    const SizedBox(width: 12),
                    if (step > 0) TextButton(onPressed: d.onStepCancel, child: const Text('Zurück')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

List<int> base64Decoded(String s) => base64Decode(s);

class UnlockPage extends StatefulWidget {
  final String? Function(String) onUnlock;
  const UnlockPage({super.key, required this.onUnlock});
  @override
  State<UnlockPage> createState() => _UnlockPageState();
}

class _UnlockPageState extends State<UnlockPage> {
  final pw = TextEditingController();
  String? error;
  void _go() => setState(() => error = widget.onUnlock(pw.text));
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(children: [
      const N8Header(subtitle: 'Anmelden'),
      Expanded(
        child: Center(
          child: SizedBox(
            width: 380,
            child: N8Block(
              title: 'Datenbank entsperren',
              icon: Icons.lock_outline,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(controller: pw, obscureText: true, autofocus: true, onSubmitted: (_) => _go(),
                    decoration: InputDecoration(labelText: 'Passwort', errorText: error)),
                const SizedBox(height: 12),
                FilledButton(onPressed: _go, child: const Text('Entsperren')),
              ]),
            ),
          ),
        ),
      ),
    ]),
  );
}

