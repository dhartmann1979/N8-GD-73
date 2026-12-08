// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Die Flash-Seite als Funkdisplay im Stil der N8-Firmware, nach dem Vorbild des N8-GD-88-CPS: Statusleiste,
// Gerätezeile, Firmware-Zeile mit Version alt → neu und Segmentbalken, Codec-Zeile, nächster Schritt, Softkeys.
// Eigenständig gezeichnet, keine Kopie eines Geräts.
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Was die Firmware-Zeile gerade tut
enum FlashLineState { open, ready, writing, done, error }

// Farben des Displays
const _lcdBg = Color(0xFF060A14);
const _lcdText = Color(0xFFE6EEF8);
const _lcdGreen = Color(0xFF30C860);
const _lcdSeg = Color(0xFF1C2A3D);
const _mono = TextStyle(fontFamily: 'monospace', fontFamilyFallback: ['Consolas', 'Menlo', 'DejaVu Sans Mono']);

class FlashDisplay extends StatelessWidget {
  /// Gerät: Chip-ID aus dem Update-Modus oder null
  final String? device;
  final String? from, to, fileLabel;
  final FlashLineState state;
  final double? progress;
  final String? codec;
  final bool codecOk;
  final String message;
  final String? note;
  final bool error, running;
  final VoidCallback? onQuery, onHelp;
  final bool querying;

  const FlashDisplay({
    super.key,
    required this.device,
    required this.from,
    required this.to,
    required this.fileLabel,
    required this.state,
    required this.progress,
    required this.codec,
    required this.codecOk,
    required this.message,
    this.note,
    required this.error,
    required this.running,
    required this.onQuery,
    required this.querying,
    this.onHelp,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        // Die Schrift wächst mit dem Display, damit es auf großen Fenstern wie ein Display wirkt und auf kleinen passt
        final h = c.maxHeight.isFinite ? c.maxHeight : 480.0;
        final f = (h / 19 < c.maxWidth / 27 ? h / 19 : c.maxWidth / 27).clamp(12.0, 24.0);
        return Container(
          decoration: BoxDecoration(
            color: _lcdBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: n8Line, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: DefaultTextStyle(
            style: _mono.copyWith(color: _lcdText, fontSize: f),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _statusBar(f),
              Padding(padding: EdgeInsets.fromLTRB(f * 0.7, f * 0.5, f * 0.7, 0), child: _deviceLine(f)),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Divider(height: f * 0.9, thickness: 1, color: n8Line),
                    Padding(padding: EdgeInsets.symmetric(horizontal: f * 0.7), child: _fwLine(f)),
                    Divider(height: f * 0.9, thickness: 1, color: n8Line),
                    if (codec != null)
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: f * 0.7),
                        child: _kv('CODEC', codec!, f, color: codecOk ? _lcdGreen : n8Warn),
                      ),
                  ],
                ),
              ),
              if (note != null && note!.isNotEmpty)
                Padding(
                  padding: EdgeInsets.fromLTRB(f * 0.7, 0, f * 0.7, f * 0.3),
                  child: Text('› $note',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: f * 0.7, color: n8Dim)),
                ),
              _message(f),
              _softkeys(f),
            ]),
          ),
        );
      });

  Widget _statusBar(double f) {
    final (String st, Color sc) = error
        ? ('FEHLER', n8Bad)
        : state == FlashLineState.writing
            ? ('UPDATE', n8Warn)
            : state == FlashLineState.done
                ? ('FERTIG', _lcdGreen)
                : ('BEREIT', _lcdGreen);
    return Container(
      color: n8Blue,
      padding: EdgeInsets.symmetric(horizontal: f * 0.4, vertical: f * 0.15),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700, fontSize: f * 0.85),
        child: Row(children: [
          _badge(st, sc, f * 0.85, fg: Colors.black),
          SizedBox(width: f * 0.5),
          Icon(Icons.usb, size: f, color: Colors.black),
          SizedBox(width: f * 0.2),
          const Expanded(child: Text('USB 1206:0227', overflow: TextOverflow.ellipsis)),
          const Text('GD-73'),
        ]),
      ),
    );
  }

  Widget _deviceLine(double f) => Row(children: [
        Text('GERÄT ', style: TextStyle(color: n8Dim, fontSize: f * 0.8)),
        Expanded(
          child: Text(device != null ? 'Update-Modus · Chip $device' : 'noch nicht abgefragt',
              overflow: TextOverflow.ellipsis, style: TextStyle(color: device != null ? _lcdText : n8Dim)),
        ),
        SizedBox(
          height: f * 1.4,
          child: TextButton.icon(
            onPressed: running || querying ? null : onQuery,
            style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: f * 0.4), visualDensity: VisualDensity.compact),
            icon: querying
                ? SizedBox(width: f * 0.8, height: f * 0.8, child: const CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.refresh, size: f),
            label: Text('Abfragen', style: TextStyle(fontSize: f * 0.7)),
          ),
        ),
      ]);

  Widget _fwLine(double f) {
    final (label, color) = switch (state) {
      FlashLineState.open => ('OFFEN', n8Dim),
      FlashLineState.ready => ('BEREIT', n8Blue),
      FlashLineState.writing => ('SCHREIBT', n8Warn),
      FlashLineState.done => ('FERTIG', _lcdGreen),
      FlashLineState.error => ('FEHLER', n8Bad),
    };
    final active = state == FlashLineState.writing;
    final p = state == FlashLineState.done ? 1.0 : (progress ?? 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: f * 0.3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: state == FlashLineState.done ? _lcdGreen : (active ? n8Warn : null),
            border: Border.all(color: state == FlashLineState.done ? _lcdGreen : (active ? n8Warn : n8Dim)),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text('FW',
              style: TextStyle(
                  fontSize: f * 1.1,
                  fontWeight: FontWeight.w700,
                  color: state == FlashLineState.done || active ? Colors.black : _lcdText)),
        ),
        SizedBox(width: f * 0.5),
        Expanded(
          child: Text(fileLabel ?? 'Firmware wählen',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: f * 1.05, fontWeight: FontWeight.w600, color: fileLabel == null ? n8Dim : null)),
        ),
        _badge(label, color, f * 0.8),
      ]),
      SizedBox(height: f * 0.3),
      Row(children: [
        Text('ALT ', style: TextStyle(color: n8Dim, fontSize: f * 0.75)),
        Flexible(
            child: Text(from ?? '–', overflow: TextOverflow.ellipsis, style: TextStyle(color: n8Dim, fontSize: f * 0.9))),
        Text('  →  ', style: TextStyle(color: n8Dim, fontSize: f * 0.9)),
        Text('NEU ', style: TextStyle(color: n8Dim, fontSize: f * 0.75)),
        Flexible(
          flex: 2,
          child: Text(to ?? '–',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: to == null ? n8Dim : _lcdGreen, fontSize: f * 0.9, fontWeight: FontWeight.w600)),
        ),
      ]),
      SizedBox(height: f * 0.35),
      Row(children: [
        Expanded(
          child: SegmentBar(
              value: p,
              height: f * 0.8,
              color: state == FlashLineState.error ? n8Bad : (p >= 1 ? _lcdGreen : n8Blue)),
        ),
        SizedBox(
          width: f * 3.2,
          child: Text(active || p > 0 ? '${(p * 100).round()} %' : '',
              textAlign: TextAlign.right, style: TextStyle(fontSize: f * 0.85)),
        ),
      ]),
    ]);
  }

  /// Der nächste Schritt oder die letzte Meldung, unten über den Softkeys
  Widget _message(double f) {
    final color = error ? n8Bad : n8Blue;
    return Container(
      margin: EdgeInsets.fromLTRB(f * 0.7, 0, f * 0.7, f * 0.6),
      padding: EdgeInsets.fromLTRB(f * 0.6, f * 0.4, f * 0.6, f * 0.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(error ? 'FEHLER' : (running ? 'LÄUFT' : 'NÄCHSTER SCHRITT'),
            style: TextStyle(fontSize: f * 0.65, color: n8Dim, letterSpacing: 1)),
        SizedBox(height: f * 0.2),
        Text(message,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: f * 0.85, color: color, height: 1.3)),
      ]),
    );
  }

  Widget _kv(String k, String v, double f, {Color color = _lcdText}) => Row(children: [
        Text('$k ', style: TextStyle(color: n8Dim, fontSize: f * 0.8)),
        Expanded(child: Text(v, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: f * 0.9))),
      ]);

  Widget _softkeys(double f) => Container(
        color: n8Panel2,
        padding: EdgeInsets.symmetric(horizontal: f * 0.3),
        child: Row(children: [
          TextButton.icon(
            onPressed: onHelp,
            icon: Icon(Icons.help_outline, size: f),
            label: Text('Hilfe', style: _mono.copyWith(fontSize: f * 0.8)),
          ),
          const Spacer(),
        ]),
      );

  Widget _badge(String text, Color color, double size, {Color? fg}) => Container(
        padding: EdgeInsets.symmetric(horizontal: size * 0.35, vertical: size * 0.05),
        decoration: BoxDecoration(
          color: fg == null ? null : color,
          border: Border.all(color: fg == null ? color : Colors.black.withValues(alpha: 0.4)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: fg ?? color)),
      );
}

/// Ein Balken aus Segmenten wie das S-Meter der N8-Firmware
class SegmentBar extends StatelessWidget {
  final double value;
  final double height;
  final Color color;
  final int segments;
  const SegmentBar({super.key, required this.value, required this.height, required this.color, this.segments = 24});
  @override
  Widget build(BuildContext context) {
    final lit = (value.clamp(0.0, 1.0) * segments).ceil();
    return SizedBox(
      height: height,
      child: Row(children: [
        for (var i = 0; i < segments; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          Expanded(child: Container(color: i < lit ? color : _lcdSeg)),
        ],
      ]),
    );
  }
}
