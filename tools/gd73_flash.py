#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
"""N8-GD-73 Flasher – Firmware-Update für das Radioddity GD-73 über USB.

Nachbau des Herstellerprogramms „UsbUpgrade.exe“ (Radioddity-Paket v1.05), plattformübergreifend
mit pyusb/libusb. Protokoll: docs/update-protokoll.md.

Update-Modus am Funkgerät:
  1. Funkgerät aus, USB-Kabel ab.
  2. PTT halten und einschalten – die rote LED leuchtet. Tasten loslassen.
  3. USB-Kabel (USB-A auf Micro-USB) anstecken.

Beispiele:
  gd73_flash.py id                         # Chip-ID lesen (Verbindungstest, schreibt nichts)
  gd73_flash.py write GD_73_V1.05A.bin     # Firmware schreiben
  gd73_flash.py write firmware.bin --dry-run --dump pakete.bin   # nur Pakete bauen, kein Gerät nötig

STATUS: Das Protokoll ist aus dem Herstellerprogramm übernommen, am Gerät noch NICHT getestet.
Der Bootloader liegt unterhalb der Anwendung (0x03000000..0x0301A000) und wird nicht beschrieben,
der Update-Modus bleibt also nach einem Fehlversuch erreichbar – trotzdem auf eigenes Risiko.
"""
import argparse
import sys
import time

VID, PID = 0x1206, 0x0227          # 4614 / 551 im Herstellerprogramm
EP_OUT, EP_IN = 0x02, 0x81         # Ep02 schreiben, Ep01 lesen

# Modus-Befehle (ein Byte), MainForm.ChipMode
MODE_UPGRADE, MODE_READ_ID, MODE_EXECUTE_APP, MODE_ACTIVATE = 0x31, 0x32, 0x33, 0x34
# Paketarten, MainForm.Upgrade
SOH, STX, EOT, ACK, NAK, CANCEL, CHAR_C = 0x01, 0x02, 0x04, 0x06, 0x15, 0x18, 0x43
MAGIC = b"h!"                      # 0x68 0x21
PACKET = 64                        # jede USB-Übertragung ist 64 Byte lang
CHUNK = 53                         # Nutzdaten je Datenpaket
TRAILER = 0x10


def checksum(buf: bytes) -> int:
    """Internet-Prüfsumme (RFC 1071) über 16-Bit-Wörter in Big Endian, wie PcCheckSum()."""
    s, i, n = 0, 0, len(buf)
    while n > 1:
        s += (buf[i] << 8) | buf[i + 1]
        i += 2
        n -= 2
    if n == 1:
        s += buf[i] << 8
    while s >> 16:
        s = (s & 0xFFFF) + (s >> 16)
    return s ^ 0xFFFF


class PacketBuilder:
    """Baut Pakete wie UsbProcessSendDate(). Der 64-Byte-Puffer bleibt zwischen Paketen bestehen,
    hinter dem Endbyte stehen also Reste des vorigen Pakets – genau wie beim Original."""

    def __init__(self):
        self.buf = bytearray(PACKET)

    def build(self, opt: int, count: int, data: bytes, ack: int = 0) -> bytes:
        if len(data) > CHUNK:
            raise ValueError("höchstens %d Byte je Paket" % CHUNK)
        b = self.buf
        length = len(data) + 2                       # „DataLen“: Nutzdaten + 2
        b[0:2] = MAGIC
        b[2], b[3] = opt, ack
        b[4] = b[5] = 0
        b[6], b[7] = length & 0xFF, length >> 8
        b[8], b[9] = count & 0xFF, (count >> 8) & 0xFF
        b[10:10 + len(data)] = data
        b[length + 8] = TRAILER
        c = checksum(bytes(b[:length + 9]))
        b[4], b[5] = c >> 8, c & 0xFF
        return bytes(b)


def plan(image: bytes):
    """Liefert (Paketart, Zähler, Daten) für Kopf und alle Datenpakete."""
    yield SOH, 0, str(len(image)).encode("ascii")
    total = len(image)
    if total % CHUNK:
        total += CHUNK - total % CHUNK
    count = 1
    for off in range(0, total, CHUNK):
        last = off + CHUNK == total
        yield (EOT if last else STX), count, image[off:off + CHUNK]
        count += 1


class Radio:
    def __init__(self, timeout_ms=1000):
        try:
            import usb.core
            import usb.util
        except ImportError:
            sys.exit("pyusb fehlt: pip install pyusb  (unter Windows zusätzlich libusb, z. B. per Zadig)")
        self.usb = usb
        self.dev = usb.core.find(idVendor=VID, idProduct=PID)
        if self.dev is None:
            sys.exit("Kein GD-73 im Update-Modus gefunden (USB %04x:%04x). PTT halten und einschalten, "
                     "dann das Kabel anstecken." % (VID, PID))
        try:
            if self.dev.is_kernel_driver_active(0):
                self.dev.detach_kernel_driver(0)
        except (NotImplementedError, usb.core.USBError):
            pass
        self.dev.set_configuration(1)
        usb.util.claim_interface(self.dev, 0)
        self.timeout = timeout_ms

    def send(self, data: bytes):
        self.dev.write(EP_OUT, data, 2000)

    def recv(self, timeout=None) -> bytes:
        try:
            return bytes(self.dev.read(EP_IN, 1024, timeout or self.timeout))
        except self.usb.core.USBTimeoutError:
            return b""

    def read_id(self, tries=5) -> str:
        for _ in range(tries):
            time.sleep(0.03)
            self.send(bytes([MODE_READ_ID]))
            time.sleep(0.03)
            r = self.recv(200)
            s = r.split(b"\0")[0].decode("ascii", "replace").strip()
            if s.lower().startswith("0x"):
                return s.upper()
        raise RuntimeError("Chip-ID nicht lesbar")

    def enter_upgrade(self, tries=5):
        for _ in range(tries):
            time.sleep(0.03)
            self.send(bytes([MODE_UPGRADE]))
            time.sleep(0.03)
            r = self.recv(200)
            if r[:2] == MAGIC and len(r) > 2 and r[2] == CHAR_C:
                return
        raise RuntimeError("Funkgerät meldet sich nicht zum Update (kein „C“)")

    def write_image(self, image: bytes, progress=None):
        pb = PacketBuilder()
        steps = list(plan(image))
        for n, (opt, count, data) in enumerate(steps):
            pkt = pb.build(opt, count, data)
            for attempt in range(5):
                self.send(pkt)
                r = self.recv(3000)
                if r[:2] != MAGIC:
                    continue
                if opt == SOH:
                    if r[2] == SOH:
                        break
                    if r[2] == CANCEL:
                        raise RuntimeError("Funkgerät hat den Dateikopf abgelehnt (CANCEL)")
                else:
                    if r[3] == ACK:
                        echo = r[8] | (r[9] << 8) if len(r) > 9 else -1
                        if echo != count:
                            raise RuntimeError("Paketzähler stimmt nicht: gesendet %d, bestätigt %d" % (count, echo))
                        break
                    if r[3] == EOT:
                        raise RuntimeError("Funkgerät hat abgebrochen (EOT)")
            else:
                raise RuntimeError("Keine Bestätigung für Paket %d" % count)
            if progress:
                progress(n + 1, len(steps))

    def run_app(self):
        self.send(bytes([MODE_EXECUTE_APP]))


def main():
    ap = argparse.ArgumentParser(description="N8-GD-73 Flasher (Radioddity GD-73, USB-Update-Modus)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("id", help="Chip-ID lesen")
    w = sub.add_parser("write", help="Firmware schreiben")
    w.add_argument("image")
    w.add_argument("--dry-run", action="store_true", help="nur Pakete bauen, nichts senden")
    w.add_argument("--dump", help="gebaute Pakete in diese Datei schreiben (64 Byte je Paket)")
    w.add_argument("--start", action="store_true", help="danach die Firmware starten (Befehl 0x33, ungetestet)")
    a = ap.parse_args()

    if a.cmd == "id":
        print(Radio().read_id())
        return

    image = open(a.image, "rb").read()
    if len(image) > 0x00100000 - 0x0001A000:
        sys.exit("Abbild zu groß für den Anwendungsbereich")
    if a.dry_run or a.dump:
        pb = PacketBuilder()
        pk = [pb.build(o, c, d) for o, c, d in plan(image)]
        print("%d Byte → %d Pakete" % (len(image), len(pk)))
        if a.dump:
            open(a.dump, "wb").write(b"".join(pk))
        if a.dry_run:
            return
    r = Radio()
    print("Chip-ID:", r.read_id())
    r.enter_upgrade()

    def bar(i, n):
        sys.stdout.write("\r%3d %% (%d/%d)" % (i * 100 // n, i, n))
        sys.stdout.flush()
    r.write_image(image, bar)
    print("\nFertig.")
    if a.start:
        r.run_app()


if __name__ == "__main__":
    main()
