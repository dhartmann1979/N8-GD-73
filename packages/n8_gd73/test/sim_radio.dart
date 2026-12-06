// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Die N8schicht
//
// Simuliertes GD-73 im Update-Modus: prüft jedes Paket (Magie, Länge, Endbyte, Prüfsumme, Zähler) und setzt das
// Abbild wieder zusammen – Gegenstück zu Gd73Flasher für die Tests.

import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:n8_gd73/n8_gd73.dart';

class SimRadio implements Transport {
  final String id;
  final Queue<Uint8List> _out = Queue();
  final BytesBuilder image = BytesBuilder();
  int? announced;
  bool inUpgrade = false, finished = false, started = false;
  int expect = 1;
  int? corruptCounterAt; // für Fehlertests: bestätigt diesen Zähler falsch
  final List<String> errors = [];

  SimRadio({this.id = '0X0200F2B2'});

  Uint8List _reply(int opt, int ack, int count) {
    final b = Uint8List(64);
    b[0] = 0x68;
    b[1] = 0x21;
    b[2] = opt;
    b[3] = ack;
    b[8] = count & 0xFF;
    b[9] = count >> 8;
    return b;
  }

  @override
  Future<void> send(List<int> d) async {
    if (d.length == 1) {
      switch (d[0]) {
        case Cmd.readId:
          _out.add(Uint8List.fromList(ascii.encode('${id.toLowerCase()}\u0000')));
        case Cmd.upgrade:
          inUpgrade = true;
          _out.add(Uint8List.fromList([0x68, 0x21, Pkt.charC]));
        case Cmd.executeApp:
          started = true;
      }
      return;
    }
    if (!inUpgrade) return errors.add('Paket ohne Update-Modus');
    if (d.length != 64) errors.add('Paketlänge ${d.length}');
    if (d[0] != 0x68 || d[1] != 0x21) errors.add('Magie');
    final len = d[6] | d[7] << 8, count = d[8] | d[9] << 8, opt = d[2];
    if (d[len + 8] != 0x10) errors.add('Endbyte fehlt bei $count');
    if (checksum(d, len + 9) != 0) errors.add('Prüfsumme falsch bei $count');
    final data = d.sublist(10, 10 + len - 2);
    if (opt == Pkt.soh) {
      announced = int.parse(ascii.decode(data));
      _out.add(_reply(Pkt.soh, 0, 0));
      return;
    }
    if (count != expect) errors.add('Zähler $count statt $expect');
    image.add(data);
    expect++;
    if (opt == Pkt.eot) finished = true;
    _out.add(_reply(0, Pkt.ack, corruptCounterAt == count ? count + 7 : count));
  }

  @override
  Future<Uint8List> receive({int timeoutMs = 1000}) async => _out.isEmpty ? Uint8List(0) : _out.removeFirst();

  @override
  Future<void> close() async {}
}
