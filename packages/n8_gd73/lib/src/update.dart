// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Aktualisierung über GitHub-Releases (wie beim N8-Client): neueste Version abfragen, neueste N8-Firmware laden,
// das Paket der App für dieses System laden. Ohne Anmeldung über die öffentliche GitHub-API.

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

const String githubRepo = 'dhartmann1979/N8-GD-73';

/// Format der Daten, die das CPS ins Gerät schreibt bzw. die die Firmware erwartet. Steigt nur, wenn eine neue
/// Firmware ein neues CPS braucht. Eine Firmware mit demselben Format darf die App ohne eigenes Update schreiben.
const int cpsFormat = 1;

/// Name der Beschreibung, die jedes Release neben der Firmware trägt (Version, CPS-Format, Prüfsumme).
const String firmwareManifestName = 'n8-gd73-firmware.json';
const String firmwareAssetName = 'n8-gd73.bin';

class ReleaseAsset {
  final String name, url;
  final int size;
  final String? sha256Hex; // von GitHub, sofern angegeben ("digest": "sha256:…")
  const ReleaseAsset(this.name, this.url, this.size, this.sha256Hex);
}

class GithubRelease {
  final String tag, name, body, htmlUrl;
  final DateTime? published;
  final List<ReleaseAsset> assets;
  const GithubRelease(this.tag, this.name, this.body, this.htmlUrl, this.published, this.assets);

  /// Version ohne führendes "v"
  String get version => tag.startsWith('v') ? tag.substring(1) : tag;

  ReleaseAsset? asset(String name) {
    for (final a in assets) {
      if (a.name == name) return a;
    }
    return null;
  }

  static GithubRelease fromJson(Map<String, dynamic> j) {
    final assets = <ReleaseAsset>[];
    for (final a in (j['assets'] as List? ?? const [])) {
      final m = a as Map<String, dynamic>;
      final digest = m['digest'] as String?;
      assets.add(ReleaseAsset(m['name'] as String, m['browser_download_url'] as String, (m['size'] as num?)?.toInt() ?? 0,
          digest != null && digest.startsWith('sha256:') ? digest.substring(7) : null));
    }
    return GithubRelease(
      j['tag_name'] as String? ?? '',
      j['name'] as String? ?? '',
      j['body'] as String? ?? '',
      j['html_url'] as String? ?? '',
      DateTime.tryParse(j['published_at'] as String? ?? ''),
      assets,
    );
  }
}

/// Versionen vergleichen ("1.0.10" > "1.0.9"). Negativ: a älter, 0: gleich, positiv: a neuer.
int compareVersions(String a, String b) {
  List<int> parts(String v) => [
        for (final s in (v.startsWith('v') ? v.substring(1) : v).split(RegExp(r'[.+-]')))
          int.tryParse(s) ?? 0
      ];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

/// Beschreibung der Firmware in einem Release.
class FirmwareManifest {
  final String version, sha256Hex;
  final int cpsFormat, size;
  const FirmwareManifest(this.version, this.cpsFormat, this.sha256Hex, this.size);
  static FirmwareManifest fromJson(Map<String, dynamic> j) => FirmwareManifest(j['version'] as String? ?? '',
      (j['cps_format'] as num?)?.toInt() ?? 0, j['sha256'] as String? ?? '', (j['size'] as num?)?.toInt() ?? 0);
  Map<String, dynamic> toJson() => {'version': version, 'cps_format': cpsFormat, 'sha256': sha256Hex, 'size': size};
}

/// Name des App-Pakets im Release für ein System (Platform.operatingSystem).
String? appAssetFor(String os) => switch (os) {
      'linux' => 'N8-GD-73-linux-x64.tar.gz',
      'windows' => 'N8-GD-73-windows-x64.zip',
      'macos' => 'N8-GD-73-macos.zip',
      _ => null,
    };

class UpdateClient {
  final http.Client _c;
  UpdateClient([http.Client? c]) : _c = c ?? http.Client();

  static const _headers = {'Accept': 'application/vnd.github+json', 'User-Agent': 'N8-GD-73-App'};

  /// Das neueste reguläre Release (keine Vorabversion).
  Future<GithubRelease> latest() async {
    final r = await _c
        .get(Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest'), headers: _headers)
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw StateError('GitHub antwortet ${r.statusCode}');
    return GithubRelease.fromJson(jsonDecode(r.body) as Map<String, dynamic>);
  }

  /// Datei laden, mit Fortschritt (geladen, gesamt).
  Future<Uint8List> download(String url, {void Function(int got, int total)? progress}) async {
    final req = http.Request('GET', Uri.parse(url))..headers['User-Agent'] = 'N8-GD-73-App';
    final res = await _c.send(req).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw StateError('Download: HTTP ${res.statusCode}');
    final total = res.contentLength ?? 0;
    final b = BytesBuilder(copy: false);
    await for (final chunk in res.stream) {
      b.add(chunk);
      progress?.call(b.length, total);
    }
    return b.takeBytes();
  }

  /// Manifest der Firmware lesen. Ältere Releases ohne Manifest: CPS-Format 1 (alles bis 1.0.x).
  Future<FirmwareManifest?> firmwareManifest(GithubRelease rel) async {
    final m = rel.asset(firmwareManifestName);
    final fw = rel.asset(firmwareAssetName);
    if (m == null) {
      return fw == null ? null : FirmwareManifest(rel.version, 1, fw.sha256Hex ?? '', fw.size);
    }
    final bytes = await download(m.url);
    return FirmwareManifest.fromJson(jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);
  }

  /// Firmware eines Releases laden und prüfen (Prüfsumme aus Manifest bzw. von GitHub).
  Future<Uint8List> firmware(GithubRelease rel, FirmwareManifest man, {void Function(int, int)? progress}) async {
    final a = rel.asset(firmwareAssetName);
    if (a == null) throw StateError('Release ${rel.tag} enthält keine Firmware');
    final bytes = await download(a.url, progress: progress);
    final want = man.sha256Hex.isNotEmpty ? man.sha256Hex : (a.sha256Hex ?? '');
    final got = sha256.convert(bytes).toString();
    if (want.isNotEmpty && want != got) throw StateError('Prüfsumme der Firmware weicht ab');
    return bytes;
  }

  void close() => _c.close();
}
