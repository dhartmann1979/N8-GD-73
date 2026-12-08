// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// DMR-Codec beim Flashen aus der Spenderfirmware holen (docs/codec.md).
//
// Die N8-Firmware bringt keinen eigenen DMR-Sprachcodec mit. Beim Flashen schneidet die App ihn aus der
// Originalfirmware v1.06 aus, die der Nutzer selbst geladen hat (Prüfung per SHA-256), und hängt ihn als
// "Codec-Slot" hinter das N8-Abbild. Die Firmware (firmware/n8/codec.c) prüft den Slot, kopiert ihn in den RAM und
// schließt ihn an. Im Repository und in den Releases steht kein Byte davon, nur wo er in der Datei liegt.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;

import 'stock.dart';

/// Lage des Codecs in GD-73_v1.06.bin (eigene Analyse, docs/originalfirmware-analyse.md).
class CodecSource {
  /// Code-Teil: in v1.06 im RAM ab 0x16EB0, in der Datei ab 0x4E9B0.
  static const codeOffset = 0x4E9B0, codeLength = 81040, codeRam = 0x16EB0, codeCrc = 0x8774E876;

  /// Tabellen: in v1.06 im Modem-SRAM ab 0x180011B0, in der Datei ab 0x3C0E0.
  static const dataOffset = 0x3C0E0, dataLength = 11492, dataAddr = 0x180011B0, dataCrc = 0x9BBE3FD0;
}

/// Größe des Slot-Kopfs: "N8CODEC1", dann sechs 32-Bit-Werte (Längen, CRC-32, Adressen).
const codecSlotHeader = 32;

class CodecException implements Exception {
  final String message;
  CodecException(this.message);
  @override
  String toString() => message;
}

/// Baut den Codec-Slot aus der Spenderfirmware. Wirft [CodecException], wenn die Datei nicht v1.06 ist.
int _pad4(int n) => (n + 3) & ~3;

Uint8List buildCodecSlot(Uint8List donor) {
  if (donor.length != stock106.size || sha256Of(donor) != stock106.sha256Hex) {
    throw CodecException('Spender ist nicht GD-73 v1.06 (SHA-256 weicht ab)');
  }
  final code = Uint8List.sublistView(donor, CodecSource.codeOffset, CodecSource.codeOffset + CodecSource.codeLength);
  final data = Uint8List.sublistView(donor, CodecSource.dataOffset, CodecSource.dataOffset + CodecSource.dataLength);
  if (getCrc32(code) != CodecSource.codeCrc || getCrc32(data) != CodecSource.dataCrc) {
    throw CodecException('Codec-Teil der v1.06 hat eine andere Prüfsumme');
  }
  final payload = _pad4(code.length) + _pad4(data.length);
  final nBlocks = (payload + 1023) ~/ 1024;
  // Hinter den Tabellen: CRC-32 jedes 1-KB-Blocks des Nutzteils ("N8BLK1", Anzahl, Werte). Die Firmware zeigt
  // damit im CODEC-TEST, ab welchem Block der Flash anders aussieht (ab 1.4.1).
  final out = Uint8List(codecSlotHeader + payload + 8 + 4 * nBlocks);
  final h = ByteData.sublistView(out);
  out.setRange(0, 8, ascii.encode('N8CODEC1'));
  h.setUint32(8, code.length, Endian.little);
  h.setUint32(12, data.length, Endian.little);
  h.setUint32(16, CodecSource.codeCrc, Endian.little);
  h.setUint32(20, CodecSource.dataCrc, Endian.little);
  h.setUint32(24, CodecSource.codeRam, Endian.little);
  h.setUint32(28, CodecSource.dataAddr, Endian.little);
  out.setRange(codecSlotHeader, codecSlotHeader + code.length, code);
  out.setRange(codecSlotHeader + _pad4(code.length), codecSlotHeader + _pad4(code.length) + data.length, data);
  final t = codecSlotHeader + payload;
  out.setRange(t, t + 6, ascii.encode('N8BLK1'));
  h.setUint16(t + 6, nBlocks, Endian.little);
  for (var b = 0; b < nBlocks; b++) {
    final from = codecSlotHeader + 1024 * b;
    final to = b + 1 < nBlocks ? from + 1024 : codecSlotHeader + payload;
    h.setUint32(t + 8 + 4 * b, getCrc32(Uint8List.sublistView(out, from, to)), Endian.little);
  }
  return out;
}

/// N8-Abbild mit Codec-Slot: Abbild, mit 0xFF bis zur nächsten 4-KB-Grenze aufgefüllt, dann der Slot.
/// Ein Abbild, das schon einen Slot trägt, wird vorher auf das reine Abbild gekürzt.
Uint8List withCodecSlot(Uint8List n8Image, Uint8List donor) {
  final base = stripCodecSlot(n8Image);
  final slot = buildCodecSlot(donor);
  final at = (base.length + 0xFFF) & ~0xFFF;
  final out = Uint8List(at + slot.length)..fillRange(0, at, 0xFF);
  out.setRange(0, base.length, base);
  out.setRange(at, out.length, slot);
  return out;
}

/// Lage eines angehängten Slots (Versatz in der Datei) oder null.
int? findCodecSlot(Uint8List image) {
  final magic = ascii.encode('N8CODEC1');
  for (var at = 0x1000; at + codecSlotHeader <= image.length; at += 0x1000) {
    var ok = true;
    for (var i = 0; i < 8 && ok; i++) {
      ok = image[at + i] == magic[i];
    }
    if (ok && ByteData.sublistView(image, at + 8, at + 12).getUint32(0, Endian.little) == CodecSource.codeLength) {
      return at;
    }
  }
  return null;
}

/// Abbild ohne angehängten Slot (die Füllbytes davor bleiben, der Slot kommt wieder an dieselbe Stelle).
Uint8List stripCodecSlot(Uint8List image) {
  final at = findCodecSlot(image);
  return at == null ? image : Uint8List.sublistView(image, 0, at);
}
