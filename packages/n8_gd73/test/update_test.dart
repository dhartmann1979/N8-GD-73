// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
import 'package:n8_gd73/n8_gd73.dart';
import 'package:test/test.dart';

void main() {
  test('Versionen vergleichen', () {
    expect(compareVersions('1.0.10', '1.0.9'), greaterThan(0));
    expect(compareVersions('v1.1.0', '1.0.2'), greaterThan(0));
    expect(compareVersions('1.0.2', '1.0.2'), 0);
    expect(compareVersions('0.6.18', '1.0.0'), lessThan(0));
  });

  test('Release aus der GitHub-API lesen', () {
    final r = GithubRelease.fromJson({
      'tag_name': 'v1.1.0',
      'name': 'N8-GD-73 v1.1.0',
      'html_url': 'https://github.com/x',
      'published_at': '2026-12-08T18:00:00Z',
      'assets': [
        {'name': 'n8-gd73.bin', 'browser_download_url': 'https://a/n8-gd73.bin', 'size': 3, 'digest': 'sha256:abc'},
        {'name': 'N8-GD-73-linux-x64.tar.gz', 'browser_download_url': 'https://a/l.tgz', 'size': 9},
      ],
    });
    expect(r.version, '1.1.0');
    expect(r.asset('n8-gd73.bin')!.sha256Hex, 'abc');
    expect(r.asset(appAssetFor('linux')!)!.url, 'https://a/l.tgz');
    expect(r.asset('fehlt'), isNull);
  });

  test('Firmware-Beschreibung', () {
    final m = FirmwareManifest.fromJson({'version': '1.1.0', 'cps_format': 1, 'sha256': 'ff', 'size': 10});
    expect(m.cpsFormat, cpsFormat);
    expect(FirmwareManifest.fromJson(m.toJson()).sha256Hex, 'ff');
  });
}
