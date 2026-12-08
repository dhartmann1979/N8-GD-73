<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Kontaktblock „N8K1“

Kontakte (DMR-ID → Rufzeichen, Name) und Sprechgruppen (TG → Name) für die N8-GD-73-Firmware ab 0.8. Das CPS baut den
Block, die Firmware prüft ihn beim Laden (`contacts_load`) und verwirft ihn ganz, wenn etwas nicht stimmt. Alle
Zahlen Little Endian, Texte ASCII (ä ö ü als 0x10 0x11 0x12), mit Nullen aufgefüllt, nicht zwingend nullterminiert.

| Versatz | Länge | Inhalt |
|---|---|---|
| 0 | 4 | Kennung `N8K1` |
| 4 | 1 | Version, 1 |
| 5 | 1 | reserviert, 0 |
| 6 | 2 | Anzahl Kontakte (höchstens 600) |
| 8 | 2 | Anzahl Sprechgruppen (höchstens 64) |
| 10 | 2 | reserviert, 0 |
| 12 | 24 × n | Kontakte: ID (4), Rufzeichen (8), Name (12) – **nach ID aufsteigend** |
| … | 20 × m | Sprechgruppen: TG (4), Name (16) – **nach TG aufsteigend** |
| Ende | 2 | CRC-16/CCITT-FALSE (Start 0xFFFF, Polynom 0x1021) über alles davor |

Die Sortierung ist Pflicht, weil die Firmware binär sucht; ein unsortierter Block wird abgelehnt. Größe bei vollen
Listen: 12 + 600 × 24 + 64 × 20 + 2 = 15 694 Byte.

Die Gegenstelle zum Bauen steht in `firmware/n8/contacts.c` (`contacts_build`), der Test in
`firmware/n8/test/dmr_test.c`.
