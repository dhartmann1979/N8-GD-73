<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Die N8schicht -->
# Radioddity GD-73 – Hardware und Herstellerfirmware

Stand: 06.12.2026. Alles hier stammt aus dem offiziellen Radioddity-Paket v1.05 (2020-05-15) und aus öffentlichen
Quellen. Gesichert heißt: am Abbild nachgerechnet. **?** heißt: noch offen.

## Kurzfassung

| | |
|---|---|
| SoC | **HR_C7000** (C-SKY CK803S, Little Endian) mit eingebautem DMR-Teil – derselbe Chip wie im Baofeng DM-32UV und im GD-88 |
| Interner Name | **SD530K** (Codeplug-Vorlagen der CPS: `SD530K136MHZ.rdt` … `SD530K480MHZ.rdt`, je 139.284 Byte) |
| Firmware-Abbild | `GD-73_v1.06.bin` (neueste, 436.748 Byte, SHA-256 `382ffc74…76031894`) und `GD_73_V1.05A.bin` (436.668 Byte, SHA-256 `3d919ad5…4d591edc`), **unverschlüsselt** |
| Ladeadresse der Anwendung | **0x0301A000** (gesichert, siehe unten) |
| Bootloader | 0x03000000 … 0x03019FFF (104 KB), wird vom Update nicht beschrieben |
| Update-Weg | USB direkt am Funkgerät (Micro-USB), **libusb-Bulk, VID 0x1206 / PID 0x0227**, kein serielles Kabel |
| Update-Modus | PTT halten und einschalten, rote LED leuchtet, dann USB anstecken (Handbuch S. 59) |
| CPS-Zugang | ebenfalls libusb (CPS nutzt `usb_open`, `usb_claim_interface` …), nativer MFC-Code |
| Betriebssystem | uC/OS (Texte `QUEUSEMA`, `TMR NONE`, `POOLHEAP` im Abbild), wie DM-32UV |
| Kennung im Abbild | `HTMicroChip`, `walkie-talkie-C7000` (UTF-16) |
| Ausführungen | **GD-73A** UHF 406,1–470 MHz, 2 W / 0,5 W · **GD-73E** PMR446, fest 0,5 W (Radioddity). Kein VHF |
| RF-Chip | **AT1846S** (Foto der Platine, 07.12.2026) – derselbe Chip wie im DM-1701/MD-UV380; RadioFoundry hat dafür `drivers/rf/at1846s` |
| SPI-Flash | **ST M25PE16** (Aufdruck `25PE16VG`), 16 Mbit = 2 MB (Foto) |
| Systemtakt | **24-MHz-Quarz**, CPU 168 MHz, Peripherie 42 MHz, USB 48 MHz (aus der Originalfirmware, [Analyse](originalfirmware-analyse.md)) |
| Referenzoszillator | TCXO neben dem AT1846S, Aufdruck „…00AN“ (Radioddity nennt 29.00AN); gehört zum RF-Teil, nicht zum Systemtakt |
| Display | **128 × 64 monochrom**, Controller mit ST7565/UC1701-Befehlssatz, SPI (SSI 0x140E0000), A0 = GPIO C6, Reset = GPIO C2 ([Analyse](originalfirmware-analyse.md)) |
| Weitere | zweiter SOIC-8 (GigaDevice) = externer SPI-Datenflash an SSI 0x140A0000, Chip-Select GPIO A18 (Startbilder, Daten); AT1846S an Software-I2C A7/A8, Adresse 0x71; 32,768-kHz-Quarz oben |

## Ladeadresse 0x0301A000

Die ersten 0x40 Byte des GD-73-Abbilds sind byte-gleich mit dem Programmflash des DM-32UV ab 0x03001000 (gemeinsamer
Startcode des HR_C7000-SDK). Daraus folgt noch keine Adresse. Gesichert ist sie über die absoluten Zeiger:

- Im Abbild stehen 2.148 Wörter im Bereich 0x030xxxxx. **2.114 davon (98,4 %)** zeigen in 0x0301A000 … 0x030849BC.
- Mit der Basis 0x0301A000 zeigen Zeiger genau auf alle sechs Menütexte „Zone“, „Channel“, „Contact“, „Scan“,
  „Talk“, „Power“ (Datei-Offsets 0x42748 … 0x43680). Keine andere 4-KB-Basis trifft mehr als zwei.
- RAM-Zeiger liegen in 0x00010000 … 0x0005EB4C, Zeiger ins Modem-SRAM (0x1800xxxx) gibt es 396 – dieselbe
  Speicheraufteilung wie beim DM-32UV (`platform/hrc7000/common.ld` in RadioFoundry).

Nachrechnen: `dart run bin/n8gd73.dart analyze ../../stock/GD_73_V1.05A.bin` in `packages/n8_gd73`, oder in der App unter *Firmware › Firmware-Analyse*.

## Gemeinsamer Code mit dem DM-32UV

`n8gd73 analyze … --dm32re <pfad>` sucht die 2.776 Funktionen (≥ 20 Byte) der analysierten DM-32UV-Firmware
([awkaplan/dm32uv-re](https://github.com/awkaplan/dm32uv-re), Build DM32.00.01.048) im GD-73-Abbild:
**168 Treffer, davon 85 byte-gleich** → `data/gd73_function_map.json`.

- Wenig Treffer insgesamt: GD-73 (2020) und DM-32 (2024+) sind mit anderen Compilerständen gebaut, Aufrufe sind
  relativ kodiert. Die Karte ist ein Startpunkt, kein Beweis für Funktionsnamen.
- Auffällig: ein zusammenhängender Block **0x03069000 … 0x03073000** deckt sich fast vollständig mit dem DM-32
  (u. a. `vocoder_frame_params_decode`, `dmr_block_decode_tag6_dispatch`). Vermutlich die gemeinsame
  Hersteller-Bibliothek für Modem/Vokoder. Das ist der Teil, den eine eigene Firmware aus dem Original übernehmen
  muss (siehe RadioFoundry „codec slot“). **Zu prüfen.**
- Seit 0.5.3 disassembliert unser eigener C-SKY-Compiler das Abbild (Anleitung in
  [originalfirmware-analyse.md](originalfirmware-analyse.md)). Damit lässt sich die Karte über Aufrufgraphen erweitern.

## Update-Protokoll

Vollständig aus `UsbUpgrade.exe` (.NET, mit PDB) übernommen: [update-protokoll.md](update-protokoll.md).
Wichtig: keine Verschlüsselung, keine Signatur, nur eine 16-Bit-Prüfsumme je Paket.

## Offene Punkte

1. Platinenfotos: RF-Chip (BK4819? AT1846S?), Display-Controller und Auflösung, SPI-Flash-Typ und -Größe.
2. Ob der Bootloader die Anwendung prüft (Länge, Prüfsumme) – im Abbild selbst steht kein Kopf.
3. Codeplug-Protokoll der CPS (libusb, gleiche VID/PID?) und Aufbau der 139.284-Byte-`.rdt`.
4. Vokoder-Bereich genau abgrenzen (Einsprungpunkte Encoder/Decoder/FEC wie beim DM-32: `codec-dm32.md` in RadioFoundry).
