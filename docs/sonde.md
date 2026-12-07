<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Die N8-GD-73-Sonde

Die Sonde ist die erste eigene Firmware für das GD-73. Sie zeigt nichts auf dem Display und funkt nicht. Sie meldet
sich per USB, und der Rechner liest damit Register und Pins des laufenden Funkgeräts. So finden wir am Gerät heraus,
welche Taste, LED und welcher Baustein an welchem Pin hängt. Das ist die Grundlage für die eigentliche N8-Firmware.

Quellcode: [`firmware/sonde`](../firmware/sonde). Das fertige Abbild liegt in der App und in jedem Release
(`n8-gd73-sonde.bin`, etwa 2,5 KB).

![Seite Sonde in der App](screenshots/sonde.png)

## Sicherheit

| Punkt | Verhalten |
|---|---|
| Pins | Die Sonde ändert keinen Pin. Alle GPIO bleiben, wie der Bootloader sie hinterlässt. Schreiben tut nur der Rechner, auf Befehl |
| Sender | Die Sonde schaltet keinen Sender. Pins, die Sender oder Endstufe schalten könnten, erst anfassen, wenn eine Dummy-Last dranhängt |
| Takt | bleibt, wie der Bootloader ihn einstellt (der Bootloader nutzt USB selbst) |
| Watchdog | Die Sonde füttert ihn, falls der Bootloader ihn scharf gelassen hat |
| Bootloader | bleibt unberührt. Zurück zur Originalfirmware geht es immer: PTT halten, einschalten, v1.06 schreiben |
| Schreiben | `schreiben` geht ohne `--force` nur in die Peripherie (0x11000000–0x1415FFFF), nie in Flash oder RAM |

## Ablauf

1. Funkgerät aus, **PTT halten und einschalten** (rote LED), USB anstecken.
2. App: *Firmware › Sonde: am Gerät messen › Sonde wählen › Schreiben*. Kommandozeile:
   `n8gd73 write n8-gd73-sonde.bin`. Das dauert wenige Sekunden.
3. Funkgerät aus- und **ohne PTT** wieder einschalten. Das Display bleibt dunkel, das ist richtig.
4. App: *Verbinden*. Die Sonde meldet sich als „N8-GD-73 Sonde 0.2“ (USB `1209:0001`, pid.codes-Test-ID).
5. *Pins beobachten › Starten*, dann nacheinander jede Taste drücken, den Regler drehen, Kopfhörer und Ladekabel
   stecken. Jede Änderung erscheint mit Pin, Index und Pegel, etwa `PTB13 (45): 1 → 0, Eingang`.
6. Die Messwerte kopieren und schicken.

Linux: Die udev-Regel aus [linux-udev.md](linux-udev.md) erlaubt den Zugriff ohne root; sie enthält auch `1209:0001`.
Windows bindet WinUSB von selbst (MS-OS-Beschreibung in der Sonde), ein Treiber ist nicht nötig.

## Fehlersuche: die Sonde meldet sich nicht

Nach dem Einschalten ohne PTT zeigt `lsusb`, wer am USB hängt. Die App und `n8gd73 sonde` sagen das unter Linux
selbst.

| `lsusb` zeigt | Bedeutung |
|---|---|
| `1209:0001` | Die Sonde läuft. Fehlt nur der Zugriff: `sudo packaging/linux/install-udev.sh`, Kabel neu stecken |
| `1206:0227` | Der Bootloader ist im Update-Modus geblieben, die Sonde lief nicht (oder PTT war gedrückt) |
| nichts | Der Bootloader hat die Sonde gestartet, aber USB kommt nicht hoch. `dmesg` zeigt, ob der Rechner etwas sieht |

Seit 0.2 schaltet die Sonde das USB-Pad ausdrücklich ein und überlässt die Pull-ups dem USB-Kern (GGPIO). Ein
Bootloader, der sich vor dem Sprung in die Anwendung abmeldet, kann sie fest abgeschaltet haben.

## Kommandozeile

```sh
n8gd73 sonde info                          # Version, USB-Kern, Taktfreigaben
n8gd73 sonde gpio                          # alle 96 GPIO beobachten, Änderungen fortlaufend
n8gd73 sonde lesen 0x14100000 4            # Worte lesen
n8gd73 sonde bytes 0x0301A000 64           # Bytes lesen
n8gd73 sonde schreiben 0x14100000 0x2000 --maske 0x2000   # nur Bit 13 setzen
```

## Protokoll

USB Full Speed, herstellerspezifische Schnittstelle, Bulk OUT `0x02` und Bulk IN `0x81`, je höchstens 64 Byte.

| Richtung | Aufbau |
|---|---|
| Anfrage | `cmd`, `seq`, 2 Byte frei, Argumente (Little Endian) |
| Antwort | `cmd`, `seq`, `status` (0 = gut, 1 = unbekannt, 2 = Länge), 0, Daten |

| cmd | Name | Argumente | Antwort |
|---|---|---|---|
| 1 | INFO | – | Version (u16), 0, GSNPSID, DSTS, CLK_MGR 0x02C, ab 0.2 GGPIO, Text |
| 2 | READ32 | Adresse (u32), Anzahl (1–14) | Worte |
| 3 | WRITE32 | Adresse, Wert, Maske | alter Wert, neuer Wert |
| 4 | READ8 | Adresse, Anzahl (1–60) | Bytes |

## Grundlagen

| Fakt | Quelle |
|---|---|
| Der Bootloader startet die Anwendung bei 0x0301A000 nur, wenn sie mit `2C 11 01 C0` beginnt | Anfang der Originalfirmware; dieselbe Prüfung wie bei anderen HR_C7000-Ladern ([RadioFoundry](https://github.com/radiofoundry/radiofoundry), `docs/spec/hardware-db25d.md` 2) |
| USB-Kern Synopsys DWC2 bei 0x13000000, feste Endpunktrichtungen, 122 Worte FIFO, Taktfreigaben in CLK_MGR 0x02C | RadioFoundry, `docs/spec/hardware-dm32.md` 3.11 (Datenblatt) |
| GPIO-Bänke A/B/C bei 0x14020000, 0x14100000, 0x14110000 | RadioFoundry, `docs/spec/hardware-dm32.md` 3 und 3.9 |
| Watchdog bei 0x14010000, Schlüssel und Futterwert | RadioFoundry, `docs/spec/hardware-dm32.md` 3.5 |

Der USB-Treiber der Sonde ist eigener Code: ohne Interrupts, im Polling, ohne DMA.

## Bauen

```sh
make -C firmware/sonde CROSS=/pfad/zu/csky-elf-      # GCC 14.2 für C-SKY
cp firmware/sonde/build/n8-gd73-sonde.bin app/assets/firmware/
```

Den Compiler gibt es fertig im öffentlichen Image `ghcr.io/radiofoundry/rfoundry-csky-gcc14:20261011b`. Die CI baut
die Sonde damit und prüft, dass das Abbild in der App dasselbe ist.
