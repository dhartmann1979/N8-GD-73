<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# n8_gd73 – Kern

Reines Dart-Paket, von der App und der Kommandozeile genutzt.

| Datei | Was |
|---|---|
| `lib/src/protocol.dart` | Konstanten, Prüfsumme, Paketbau, Aufteilung ([Protokoll](../../docs/update-protokoll.md)) |
| `lib/src/libusb.dart` | libusb-1.0 über `dart:ffi` |
| `lib/src/flasher.dart` | Ablauf des Updates, `Transport`-Schnittstelle |
| `lib/src/analyze.dart` | Ladeadresse, Funktionskarte gegen dm32uv-re |
| `lib/src/stock.dart` | Originalfirmware laden und prüfen |
| `bin/n8gd73.dart` | Kommandozeile |
| `test/sim_radio.dart` | simuliertes GD-73 für die Tests |

```sh
dart pub get
dart test
dart run bin/n8gd73.dart --help
```
