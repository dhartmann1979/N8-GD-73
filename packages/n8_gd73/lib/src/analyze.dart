// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Analyse der Herstellerfirmware: Ladeadresse über absolute Zeiger, Funktionskarte gegen die DM-32UV-Analyse
// (awkaplan/dm32uv-re, meta/functions.json + data/firmware/DM32.00.01.048.bin).

import 'dart:convert';
import 'dart:typed_data';

class BaseResult {
  final int base;
  final int pointersInside;
  final int pointersTotal;
  final List<String> anchors;
  BaseResult(this.base, this.pointersInside, this.pointersTotal, this.anchors);
  double get share => pointersTotal == 0 ? 0 : pointersInside / pointersTotal;
}

int _u32(Uint8List b, int i) => b[i] | b[i + 1] << 8 | b[i + 2] << 16 | b[i + 3] << 24;

int indexOfBytes(Uint8List hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}

/// Sucht die 4-KB-Basis, unter der die meisten Zeiger auf bekannte Menütexte zeigen.
BaseResult findBase(Uint8List g, {List<String> anchors = const ['Zone', 'Channel', 'Contact', 'Scan', 'Talk', 'Power']}) {
  final words = <int, int>{};
  for (var i = 0; i + 3 < g.length; i += 4) {
    final w = _u32(g, i);
    words[w] = (words[w] ?? 0) + 1;
  }
  final found = <String>[];
  final offs = <int>[];
  for (final a in anchors) {
    final o = indexOfBytes(g, ascii.encode(a));
    if (o >= 0) {
      found.add(a);
      offs.add(o);
    }
  }
  var best = 0x03000000, bestHits = -1;
  for (var b = 0x03000000; b < 0x03100000; b += 0x1000) {
    final hits = offs.where((o) => words.containsKey(b + o)).length;
    if (hits > bestHits) {
      bestHits = hits;
      best = b;
    }
  }
  var total = 0, inside = 0;
  words.forEach((w, n) {
    if (w >= 0x03000000 && w < 0x03200000) {
      total += n;
      if (w >= best && w < best + g.length) inside += n;
    }
  });
  return BaseResult(best, inside, total, found);
}

class FunctionMatch {
  final String name, subsystem, confidenceDm32;
  final int dm32, gd73, size;
  final double diff;
  FunctionMatch(this.name, this.dm32, this.gd73, this.size, this.diff, this.subsystem, this.confidenceDm32);
  Map<String, Object> toJson() => {
        'name': name,
        'dm32': '0x${dm32.toRadixString(16).padLeft(8, '0')}',
        'gd73': '0x${gd73.toRadixString(16)}',
        'size': size,
        'diff': double.parse(diff.toStringAsFixed(3)),
        'subsystem': subsystem,
        'confidence_dm32': confidenceDm32,
      };
}

/// Sucht jede DM-32-Funktion (≥ 20 Byte) im GD-73-Abbild; erlaubt bis [maxDiff] abweichende 16-Bit-Wörter.
List<FunctionMatch> functionMap(Uint8List g, int base, Uint8List dm32, String functionsJson, {double maxDiff = 0.25}) {
  final fns = (jsonDecode(functionsJson) as Map<String, dynamic>)['functions'] as List;
  // Index über 8-Byte-Stücke an geraden Adressen
  final idx = <int, List<int>>{};
  int key(Uint8List b, int i) {
    var h = 0;
    for (var k = 0; k < 8; k++) {
      h = (h * 257 + b[i + k]) & 0x1FFFFFFFFFFFFF;
    }
    return h;
  }

  for (var i = 0; i + 8 < g.length; i += 2) {
    (idx[key(g, i)] ??= []).add(i);
  }
  bool same8(Uint8List a, int ai, Uint8List b, int bi) {
    for (var k = 0; k < 8; k++) {
      if (a[ai + k] != b[bi + k]) return false;
    }
    return true;
  }

  final out = <FunctionMatch>[];
  for (final f in fns.cast<Map<String, dynamic>>()) {
    final a = int.parse(f['addr'] as String, radix: 16);
    final s = (f['size'] as num?)?.toInt() ?? 0;
    if (s < 20 || a < 0x03000000 || a - 0x03000000 + s > dm32.length) continue;
    final b = Uint8List.sublistView(dm32, a - 0x03000000, a - 0x03000000 + s);
    final cands = <int>{};
    for (var k = 0; k + 8 < b.length && k < 64; k += 2) {
      final l = idx[key(b, k)];
      if (l == null) continue;
      for (final p in l.take(20)) {
        if (same8(g, p, b, k)) cands.add(p - k);
      }
    }
    int? bp;
    double? br;
    for (final p in cands) {
      if (p < 0 || p + s > g.length) continue;
      var diff = 0;
      for (var j = 0; j + 1 < s; j += 2) {
        if (g[p + j] != b[j] || g[p + j + 1] != b[j + 1]) diff++;
      }
      final r = diff / (s / 2);
      if (br == null || r < br) {
        br = r;
        bp = p;
      }
    }
    if (bp != null && br! <= maxDiff) {
      out.add(FunctionMatch(f['name'] as String, a, base + bp, s, br, f['subsystem'] as String,
          f['confidence'] as String));
    }
  }
  return out;
}
