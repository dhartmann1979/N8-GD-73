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
| `0x33` | Anwendung starten | – (am Gerät noch ungetestet; `n8gd73 start` sendet ihn und beobachtet den USB) |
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
Am GD-73 gemessen (Paket 1): `68 21 00 06 84 d8 02 00 01 00 10` – ein normales Paket mit leerer Nutzlast (Länge 2),
ACK, Zähler 1, Endbyte 0x10.

Solange die Bestätigung noch nicht bereit ist, liefert das GD-73 auf jede Lesung ein volles 64-Byte-Paket aus
**Nullbytes**. Das ist kein Fehler: weiter lesen, bis das ACK kommt.

**Wichtig: höchstens 64 Byte je Lesung.** Fordert man mehr an (das Herstellerprogramm nimmt 1024), wartet libusb
unter Linux nach jedem vollen Null-Paket auf weitere. Die kurze Bestätigung landet dann hinten an den Nullen oder
geht bei einer Zeitüberschreitung ganz verloren – so verlor 0.3.4 fast jede Bestätigung und kam nur über
Wiederholungen nach 6 s voran. Der N8-Flasher liest deshalb Paket für Paket (64 Byte), sucht die Antwort ab dem
ersten `h!` und behält auch Daten, die bei einer Zeitüberschreitung schon angekommen sind.
Byte 3 = `0x04` heißt Abbruch durch das Funkgerät.

## Ablauf

1. Chip-ID lesen (`0x32`) – dient nur als Verbindungstest.
2. `0x31` senden, auf `h!C` warten.
3. SOH mit der Dateigröße.
4. Abbild in 53-Byte-Stücken, STX … STX, zuletzt EOT. Nach jedem Paket auf ACK warten – mit dem Zeitverhalten des
   Originals:
   - Lesen mit 60 ms Zeitlimit. Eine Antwort ohne ACK (etwa ein nachlaufendes `h!C` nach dem Dateikopf) wird nur
     gezählt; das Paket geht dann **nicht** noch einmal raus. Abbruch nach 100 solchen Antworten.
   - Nullbytes und leere Lesungen heißen „beschäftigt“: weiter warten. Nach 50 ms ohne gültige Antwort wird dasselbe
     Paket wiederholt (das Original: ~6 s), nach 30 s abgebrochen. Auf der Kommandozeile einstellbar:
     `n8gd73 write <datei> --resend-ms 10 --gap-ms 3`.
   - Zwischen zwei Paketen 3 ms Pause.
   - Eine späte Bestätigung eines früheren Pakets (nach einer Wiederholung) wird übersprungen.

Am GD-73 gemessen (0.3.5): Die meisten Pakete sind nach 2–3 ms bestätigt. Einzelne (1, 6, 8, 11, 20, 21, 28, 31, 36, …)
beantwortet das Funkgerät nie, solange man nur liest; nach einer Wiederholung kommt die Bestätigung sofort.

**Erster vollständiger Lauf (0.3.6, 07.12.2026):** v1.05 auf einem GD-73 mit v1.06 geschrieben (Downgrade), Chip-ID
`0X34009550`. 8240 Pakete in 2926 s (49 min), 2571 davon mit Wiederholung, insgesamt 9567 Wiederholungen bei 300 ms
Abstand. Die meisten brauchten eine Wiederholung, einzelne bis zu sieben (2,1 s). Danach startete die Firmware normal.

Folgerungen:
- Das Funkgerät übernimmt jedes Paket nur einmal, auch wenn es mehrfach ankommt. Wiederholungen sind sicher.
- Fast die ganze Laufzeit war Warten auf die nächste Wiederholung. Seit 0.4.0 wird deshalb nach 50 ms nachgeschickt.
- Am Ende steht im Protokoll eine Verteilung („Wiederholungen je Paket: 1×: …, 2×: …“) und die Wartezeit dafür.

**Zweiter Lauf (0.4.0, 50 ms):** v1.06 geschrieben, 8241 Pakete in 428 s (7 min), davon 389,5 s Warten. 2542 Pakete
mit Wiederholung, insgesamt 7634; Verteilung 1×: 966, 2×: 511, 3×: 346, 4×: 209, 5+×: 510.

| Abstand | Laufzeit | Pakete mit Wiederholung | Wiederholungen je betroffenes Paket |
|---|---|---|---|
| 300 ms (0.3.6) | 2926 s | 2571 | 3,7 |
| 50 ms (0.4.0) | 428 s | 2542 | 3,0 |

Die Zahl der nötigen Wiederholungen bleibt fast gleich, die Wartezeit schrumpft mit dem Abstand. Das Funkgerät
braucht also weitere Sendungen, keine Zeit. Seit 0.4.1 wird nach 10 ms nachgeschickt.
   - Der Zähler steigt nur, wenn das Funkgerät ihn bestätigt.
5. Optional `0x33` (Anwendung starten) oder Funkgerät aus- und einschalten. `n8gd73 write <datei> --start` und
   `n8gd73 start` senden 0x33, lesen 300 ms lang mögliche Antworten und sehen danach unter Linux 15 s zu, ob der
   Bootloader `1206:0227` verschwindet und die Sonde `1209:0001` erscheint ([sonde.md](sonde.md), Messplan).

Das Abbild ist die reine Anwendung ab 0x0301A000 ohne Kopf, wie `GD-73_v1.06.bin` und `GD_73_V1.05A.bin`.

## Originalfirmwares

| Version | Datum | Datei | Größe | SHA-256 |
|---|---|---|---|---|
| v1.06 | 27.01.2021 | `GD-73_v1.06.bin` | 436.748 Byte | `382ffc74…76031894` |
| v1.05A | 15.05.2020 | `GD_73_V1.05A.bin` | 436.668 Byte | `3d919ad5…4d591edc` |

Beide beginnen mit demselben Startcode und laden nach 0x0301A000. Flasher und App laden die Pakete direkt bei
Radioddity und prüfen die Prüfsumme. Beide Richtungen (Update und Downgrade) funktionieren.

## Abweichungen zwischen N8-Flasher und Original

- 0.3.2 hat Nullbytes als fremde Antworten gezählt und nach 100 davon abgebrochen („Keine Bestätigung für Paket 5“).
  Seit 0.3.4 zählen sie als „beschäftigt“ und laufen über die Zeitgrenzen.
- Seit 0.3.2 sonst keine Abweichung im Ablauf: Der N8-Flasher wartet, wiederholt und zählt wie das Original. Er meldet aber jede
  Abweichung (fremde Antwort, Wiederholung, falsch bestätigter Zähler) und die Antwort auf Paket 1 im Protokoll.
- 0.3.1 hat bei jeder fremden Antwort sofort wiederholt und nur 3 s gewartet. Am GD-73 brach das Schreiben dadurch
  bei Paket 2 ab („Keine Bestätigung für Paket 2“).
- `n8gd73 packets <datei> -o pakete.bin` baut alle Pakete ohne Gerät, zum Vergleich mit einem USB-Mitschnitt des
  Originals (Wireshark/USBPcap). Die Tests prüfen den Ablauf gegen ein simuliertes Funkgerät (`test/sim_radio.dart`).
