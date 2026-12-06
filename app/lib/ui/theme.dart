// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Das N8-Design: Nachtblau-Schwarz, N8-Blau #5ac8fa als Akzent, Kopfzeile nach dem Vorbild des ADN-FRN-Servers
import 'package:material_ui/material_ui.dart';

const n8Blue = Color(0xFF5AC8FA);
const n8Bg = Color(0xFF0B0F1A);
const n8Panel = Color(0xFF111827);
const n8Panel2 = Color(0xFF172133);
const n8Line = Color(0xFF243247);
const n8Dim = Color(0xFF9AAABE);
const n8Warn = Color(0xFFFAB000);
const n8Bad = Color(0xFFE83030);
const n8Good = Color(0xFF30C860);

ThemeData n8Theme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: n8Blue,
    brightness: Brightness.dark,
    primary: n8Blue,
    onPrimary: Colors.black,
    surface: n8Panel,
    error: n8Bad,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: n8Bg,
    dividerColor: n8Line,
    cardTheme: const CardThemeData(
      color: n8Panel,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        side: BorderSide(color: n8Line),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: n8Panel2,
      isDense: true,
      border: OutlineInputBorder(borderSide: BorderSide(color: n8Line)),
      enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: n8Line)),
      focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: n8Blue, width: 1.5)),
    ),
    dataTableTheme: const DataTableThemeData(
      headingTextStyle: TextStyle(color: n8Blue, fontWeight: FontWeight.w600),
      dividerThickness: 0.5,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(backgroundColor: n8Blue, foregroundColor: Colors.black),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      contentTextStyle: TextStyle(color: Colors.white),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: n8Panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: n8Line),
      ),
    ),
  );
}

/// Ein Block mit Titel, wie im N8-Adminpanel
class N8Block extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Widget child;
  final List<Widget> actions;
  const N8Block({super.key, required this.title, required this.child, this.icon, this.actions = const []});

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            if (icon != null) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(icon, color: n8Blue, size: 20)),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
            ...actions,
          ]),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

class N8Note extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;
  const N8Note(this.text, {super.key, this.color = n8Blue, this.icon = Icons.info_outline});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      border: Border.all(color: color.withValues(alpha: 0.6)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color, size: 18),
      const SizedBox(width: 10),
      Expanded(child: Text(text)),
    ]),
  );
}

void toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? n8Bad : n8Panel2,
  ));
}
