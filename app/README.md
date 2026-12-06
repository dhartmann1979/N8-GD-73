<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# N8-GD-73 Flasher (App)

Flutter-App für Windows, Linux und macOS im N8-Design. Die ganze Logik steckt im Kern [`../packages/n8_gd73`](../packages/n8_gd73).

| Datei | Was |
|---|---|
| `lib/main.dart` | Kopfzeile, Menübaum, Seitenwahl |
| `lib/ui/pages.dart` | Übersicht, Verbindung, Firmware flashen, Analyse, Protokoll, Über & Impressum |
| `lib/ui/theme.dart` | N8-Design (wie N8-GD-88) |
| `lib/src/state.dart` | Zustand: Chip-ID, gewählte Datei, Protokoll |
| `lib/src/worker.dart` | USB-Aufträge in einem eigenen Isolate |

```sh
flutter pub get
flutter test
flutter build linux     # windows / macos auf dem jeweiligen System
```

Screenshots für die Doku: `N8_START_PAGE=flash build/linux/x64/release/bundle/n8-gd73` öffnet direkt eine Seite
(`home`, `connect`, `flash`, `analyse`, `log`, `about`) und wählt die zwischengespeicherte Originalfirmware.
