<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# GD-73 USB-Update-Protokoll

Quelle: `UsbUpgrade.exe` aus `Usb_Upgrade_v1.00.exe` (Radioddity-Paket v1.05). Das Programm ist .NET mit
LibUsbDotNet und liegt samt PDB bei; die Abläufe stehen in `MainForm` (`UsbReadChipID`, `UsbStepIntoChipMode`,
`UsbWriteFileHeader`, `UsbWriteFlash`, `UsbProcessSendDate`, `PcCheckSum`). Umsetzung in Dart: `packages/n8_gd73/lib/src/protocol.dart` (Pakete, Prüfsumme), `flasher.dart` (Ablauf), `libusb.dart` (USB über dart:ffi).

**Am Gerät noch nicht getestet.**

## USB

| | |
|---|---|
| VID / PID | `0x1206` / `0x0227` (dezimal 4614 / 551) |
| Konfiguration / Interface | 1 / 0 |
| Endpunkte | OUT `0x02`, IN `0x81` (Bulk) |
| Treiber | Windows: libusb-win32 (`usblib_hrc7000.exe`) oder WinUSB per Zadig. Linux/macOS: libusb direkt |

## Ein-Byte-Befehle

| Byte | Bedeutung | Antwort |
|---|---|---|
| `0x31` | in den Update-Modus | `68 21 43` („h!C“) |
| `0x32` | Chip-ID lesen | ASCII, beginnt mit `0x` (z. B. `0X0200F2B2`) |
| `0x33` | Anwendung starten | – (ungetestet) |
| `0x34`, Paket `35 …` | Aktivierung mit 16-Byte-Code je Chip-ID | `68 21 35` – Werksfunktion, wird nicht gebraucht |

## Paket (immer 64 Byte)

```
 0  1   2    3    4    5    6     7     8     9    10 … 10+n-1   10+n   …63
'h' '!' opt  ack  ck_hi ck_lo len_lo len_hi cnt_lo cnt_hi  Daten (n)    0x10   Reste
```

- `len` = n + 2, n ≤ 53. Das Endbyte `0x10` steht bei Offset `len + 8`.
- `ck` = Internet-Prüfsumme (RFC 1071, 16-Bit-Wörter Big Endian, Einerkomplement) über die ersten `len + 9` Byte,
  gerechnet mit `ck = 0`. Ein empfangenes Paket ist richtig, wenn dieselbe Summe mit eingesetztem `ck` 0 ergibt.
- Der 64-Byte-Puffer wird nicht gelöscht: hinter dem Endbyte stehen Reste des vorigen Pakets. Das Original überträgt
  immer die vollen 64 Byte.

| opt | Name | Inhalt |
|---|---|---|
| `0x01` | SOH | Dateikopf, Zähler 0, Daten = Dateigröße als Dezimaltext (`"436668"`). Antwort `68 21 01`, Abbruch `68 21 18` |
| `0x02` | STX | Datenpaket, 53 Byte, Zähler ab 1 |
| `0x04` | EOT | letztes Datenpaket (Rest, 1 … 53 Byte) |

Antwort auf STX/EOT: `68 21 ?? 06 … cnt_lo cnt_hi` – ACK in Byte 3, Byte 8/9 wiederholen den Zähler.
Byte 3 = `0x04` heißt Abbruch durch das Funkgerät.

## Ablauf

1. Chip-ID lesen (`0x32`) – dient nur als Verbindungstest.
2. `0x31` senden, auf `h!C` warten.
3. SOH mit der Dateigröße.
4. Abbild in 53-Byte-Stücken, STX … STX, zuletzt EOT. Nach jedem Paket auf ACK warten.
5. Optional `0x33` (Anwendung starten) oder Funkgerät aus- und einschalten.

Das Abbild ist die reine Anwendung ab 0x0301A000 ohne Kopf, wie `GD_73_V1.05A.bin`.

## Abweichungen zwischen N8-Flasher und Original

- Stimmt der vom Funkgerät bestätigte Zähler nicht, bricht der N8-Flasher ab. Das Original zählt dann einfach nicht
  weiter und schickt das nächste Stück mit dem alten Zähler.
- `n8gd73 packets <datei> -o pakete.bin` baut alle Pakete ohne Gerät, zum Vergleich mit einem USB-Mitschnitt des
  Originals (Wireshark/USBPcap). Die Tests prüfen den Ablauf gegen ein simuliertes Funkgerät (`test/sim_radio.dart`).
