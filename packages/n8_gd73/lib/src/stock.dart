// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Offizielle GD-73-Firmware von Radioddity laden und prüfen. Die Herstellerdateien werden nicht im Repository
// verteilt, sondern beim Nutzer geladen.

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Eine Originalfirmware aus einem Update-Paket von Radioddity.
class StockRelease {
  final String version, date, url, fileName, sha256Hex, changes;
  final int size;
  const StockRelease(
      {required this.version,
      required this.date,
      required this.url,
      required this.fileName,
      required this.size,
      required this.sha256Hex,
      required this.changes});
  String get label => 'v$version';
}

/// v1.06 vom 27.01.2021: neueste Firmware von Radioddity.
const StockRelease stock106 = StockRelease(
  version: '1.06',
  date: '27.01.2021',
  url: 'https://radioddity.s3.amazonaws.com/2021-01-27_GD-73_v1.06_update_package.zip',
  fileName: 'GD-73_v1.06.bin',
  size: 436748,
  sha256Hex: '382ffc7484b427d5a63bb899ef9a773208522fd13593b8439d440fc576031894',
  changes: 'Beim Suchlauf auf Digitalkanälen zeigt das Display den Kanalnamen statt der Frequenz.',
);

/// v1.05A vom 15.05.2020: erste am GD-73 mit dem N8-Flasher geschriebene Firmware.
const StockRelease stock105 = StockRelease(
  version: '1.05',
  date: '15.05.2020',
  url: 'https://radioddity.s3.amazonaws.com/2020-05-15%20GD-73%20v1.05%20update%20package.zip',
  fileName: 'GD_73_V1.05A.bin',
  size: 436668,
  sha256Hex: '3d919ad56212a12935a7b1ed86950affd45d86e3e2da2c5f1cf413b04d591edc',
  changes: 'Sendezeitschlitz bei Zugangsregel „Color Code“, Absender-ID bei SMS, Unterstützung für GD-Flash-Chip.',
);

/// Alle bekannten Originalfirmwares, die neueste zuerst.
const List<StockRelease> stockReleases = [stock106, stock105];
const StockRelease stockLatest = stock106;

/// Welche Originalfirmware hat diese Prüfsumme? Null bei einer fremden Datei.
StockRelease? stockReleaseOf(String sha256Hex) {
  for (final r in stockReleases) {
    if (r.sha256Hex == sha256Hex) return r;
  }
  return null;
}

class StockFirmware {
  final StockRelease release;
  final Uint8List bytes;
  final String sha256Hex;
  StockFirmware(this.release, this.bytes, this.sha256Hex);
  bool get verified => sha256Hex == release.sha256Hex && bytes.length == release.size;
}

String sha256Of(List<int> data) => sha256.convert(data).toString();

/// Holt die Firmware-Datei aus dem ZIP-Paket von Radioddity.
StockFirmware extractStock(Uint8List zipBytes, [StockRelease release = stockLatest]) {
  final arc = ZipDecoder().decodeBytes(zipBytes);
  for (final f in arc.files) {
    if (f.isFile && f.name.endsWith(release.fileName)) {
      final data = Uint8List.fromList(f.content);
      return StockFirmware(release, data, sha256Of(data));
    }
  }
  throw StateError('${release.fileName} nicht im Paket gefunden');
}

Future<StockFirmware> downloadStock(
    {StockRelease release = stockLatest,
    http.Client? client,
    void Function(int got, int? total)? progress}) async {
  final c = client ?? http.Client();
  try {
    final resp = await c.send(http.Request('GET', Uri.parse(release.url)));
    if (resp.statusCode != 200) throw StateError('Download fehlgeschlagen: HTTP ${resp.statusCode}');
    final b = BytesBuilder(copy: false);
    await for (final chunk in resp.stream) {
      b.add(chunk);
      progress?.call(b.length, resp.contentLength);
    }
    return extractStock(b.toBytes(), release);
  } finally {
    if (client == null) c.close();
  }
}

/// Startet der Bootloader diese Datei beim Einschalten? Er prüft die ersten 4 Byte auf 2C 11 01 C0, den Anfang der
/// Originalfirmware („lrw r1, …; mtcr r1, psr“). Fehlen sie, bleibt das Funkgerät im Update-Modus. Die N8-GD-73-Sonde
/// beginnt genauso.
bool hasLoaderSignature(Uint8List b) => b.length >= 4 && b[0] == 0x2c && b[1] == 0x11 && b[2] == 0x01 && b[3] == 0xc0;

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
