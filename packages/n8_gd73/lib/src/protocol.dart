// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// USB-Update-Protokoll des Radioddity GD-73, übernommen aus „UsbUpgrade.exe“ (Radioddity-Paket v1.05).
// Beschreibung: docs/update-protokoll.md. Am Gerät noch nicht getestet.

import 'dart:convert';
import 'dart:typed_data';

/// USB-Kennung im Update-Modus (4614 / 551 im Herstellerprogramm).
const int gd73Vid = 0x1206;
const int gd73Pid = 0x0227;
const int epOut = 0x02;
const int epIn = 0x81;

/// Ein-Byte-Befehle (MainForm.ChipMode).
abstract final class Cmd {
  static const int upgrade = 0x31;
  static const int readId = 0x32;
  static const int executeApp = 0x33;
  static const int activate = 0x34;
}

/// Paketarten (MainForm.Upgrade).
abstract final class Pkt {
  static const int soh = 0x01;
  static const int stx = 0x02;
  static const int eot = 0x04;
  static const int ack = 0x06;
  static const int nak = 0x15;
  static const int cancel = 0x18;
  static const int charC = 0x43;
}

const int packetSize = 64;
const int chunkSize = 53;
const int trailer = 0x10;
const int magic0 = 0x68, magic1 = 0x21; // „h!“

/// Ladeadresse der Anwendung und Ende des 1-MB-Programmflashs.
const int appBase = 0x0301A000;
const int flashEnd = 0x03100000;
const int maxImageSize = flashEnd - appBase;

/// Internet-Prüfsumme (RFC 1071), 16-Bit-Wörter Big Endian – wie PcCheckSum().
int checksum(List<int> buf, [int? length]) {
  var n = length ?? buf.length;
  var s = 0, i = 0;
  while (n > 1) {
    s += ((buf[i] & 0xFF) << 8) | (buf[i + 1] & 0xFF);
    i += 2;
    n -= 2;
  }
  if (n == 1) s += (buf[i] & 0xFF) << 8;
  while (s >> 16 != 0) {
    s = (s & 0xFFFF) + (s >> 16);
  }
  return s ^ 0xFFFF;
}

/// Baut Pakete wie UsbProcessSendDate(). Der 64-Byte-Puffer bleibt zwischen den Paketen bestehen,
/// hinter dem Endbyte stehen also Reste des vorigen Pakets – genau wie beim Original.
class PacketBuilder {
  final Uint8List _buf = Uint8List(packetSize);

  Uint8List build(int opt, int count, List<int> data, {int ack = 0}) {
    if (data.length > chunkSize) {
      throw ArgumentError('höchstens $chunkSize Byte je Paket');
    }
    final b = _buf;
    final len = data.length + 2;
    b[0] = magic0;
    b[1] = magic1;
    b[2] = opt;
    b[3] = ack;
    b[4] = 0;
    b[5] = 0;
    b[6] = len & 0xFF;
    b[7] = len >> 8;
    b[8] = count & 0xFF;
    b[9] = (count >> 8) & 0xFF;
    b.setRange(10, 10 + data.length, data);
    b[len + 8] = trailer;
    final c = checksum(b, len + 9);
    b[4] = c >> 8;
    b[5] = c & 0xFF;
    return Uint8List.fromList(b);
  }
}

/// Ein Schritt des Schreibvorgangs: Paketart, Zähler, Nutzdaten.
class Step {
  final int opt;
  final int count;
  final Uint8List data;
  const Step(this.opt, this.count, this.data);
}

/// Dateikopf (SOH, Größe als Dezimaltext) und alle Datenpakete (STX …, zuletzt EOT).
List<Step> plan(Uint8List image) {
  final steps = <Step>[Step(Pkt.soh, 0, Uint8List.fromList(ascii.encode('${image.length}')))];
  var total = image.length;
  if (total % chunkSize != 0) total += chunkSize - total % chunkSize;
  var count = 1;
  for (var off = 0; off < total; off += chunkSize) {
    final last = off + chunkSize == total;
    final end = off + chunkSize > image.length ? image.length : off + chunkSize;
    steps.add(Step(last ? Pkt.eot : Pkt.stx, count, Uint8List.sublistView(image, off, end)));
    count++;
  }
  return steps;
}

/// Alle Pakete eines Abbilds hintereinander (64 Byte je Paket), zum Vergleich mit einem USB-Mitschnitt.
Uint8List buildAllPackets(Uint8List image) {
  final pb = PacketBuilder();
  final out = BytesBuilder(copy: false);
  for (final s in plan(image)) {
    out.add(pb.build(s.opt, s.count, s.data));
  }
  return out.toBytes();
}

bool isMagic(List<int> r) => r.length >= 3 && r[0] == magic0 && r[1] == magic1;

/// Die eigentliche Antwort in einer Lesung: ab dem ersten „h!“. Das GD-73 schickt, während es Flash schreibt,
/// volle 64-Byte-Pakete aus Nullbytes; liest man mehr als 64 Byte auf einmal, hängt die Bestätigung hinten an diesen
/// Nullen (gemessen 12/2026). Ohne „h!“ bleibt die Lesung, wie sie ist.
Uint8List antwortAus(Uint8List r) {
  for (var i = 0; i + 2 < r.length; i++) {
    if (r[i] == magic0 && r[i + 1] == magic1) return i == 0 ? r : Uint8List.sublistView(r, i);
  }
  return r;
}
