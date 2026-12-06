// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Offizielle GD-73-Firmware v1.05 von Radioddity laden und prüfen. Die Herstellerdateien werden nicht im
// Repository verteilt, sondern beim Nutzer geladen.

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

const String stockUrl =
    'https://radioddity.s3.amazonaws.com/2020-05-15%20GD-73%20v1.05%20update%20package.zip';
const String stockName = 'GD_73_V1.05A.bin';
const int stockSize = 436668;
const String stockSha256 = '3d919ad56212a12935a7b1ed86950affd45d86e3e2da2c5f1cf413b04d591edc';

class StockFirmware {
  final Uint8List bytes;
  final String sha256Hex;
  StockFirmware(this.bytes, this.sha256Hex);
  bool get verified => sha256Hex == stockSha256;
}

String sha256Of(List<int> data) => sha256.convert(data).toString();

/// Holt die Firmware-Datei aus dem ZIP-Paket von Radioddity.
StockFirmware extractStock(Uint8List zipBytes) {
  final arc = ZipDecoder().decodeBytes(zipBytes);
  for (final f in arc.files) {
    if (f.isFile && f.name.endsWith(stockName)) {
      final data = Uint8List.fromList(f.content);
      return StockFirmware(data, sha256Of(data));
    }
  }
  throw StateError('$stockName nicht im Paket gefunden');
}

Future<StockFirmware> downloadStock({http.Client? client, void Function(int got, int? total)? progress}) async {
  final c = client ?? http.Client();
  try {
    final resp = await c.send(http.Request('GET', Uri.parse(stockUrl)));
    if (resp.statusCode != 200) throw StateError('Download fehlgeschlagen: HTTP ${resp.statusCode}');
    final b = BytesBuilder(copy: false);
    await for (final chunk in resp.stream) {
      b.add(chunk);
      progress?.call(b.length, resp.contentLength);
    }
    return extractStock(b.toBytes());
  } finally {
    if (client == null) c.close();
  }
}

/// Beginnt die Datei mit dem HR_C7000-Startcode der Originalfirmware? Eigene Abbilder dürfen anders beginnen –
/// das ist nur ein Hinweis, keine Sperre.
bool startsLikeStock(Uint8List b) {
  const start = [0x2c, 0x11, 0x01, 0xc0, 0x20, 0x64, 0xec, 0x11];
  if (b.length < 0x1000) return false;
  for (var i = 0; i < start.length; i++) {
    if (b[i] != start[i]) return false;
  }
  return true;
}
