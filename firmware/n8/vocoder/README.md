<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Copyright (c) 2026 Die N8schicht -->
# N8schicht-Vocoder in der N8-GD-73-Firmware

Software-AMBE+2 (half-rate, DMR) der N8schicht, hier nur der **Decoder** (Empfang).

| | |
|---|---|
| Herkunft | Repo **N8Crosslink**, `third_party/n8schicht-vocoder/src`, Version 2.0.0 (N8Crosslink-Commit `5da1e6d5`) |
| Ursprung | Ableger des Codecs aus DroidStar (Doug McLain, AD8DP), Teile aus mbelib (ISC-Hinweise siehe dort) |
| Lizenz | **GPL-3.0-or-later** (`LICENSE`); deshalb steht `firmware/n8` seit 0.8 unter GPL-3.0-or-later |
| Dateien | `src/`: unverändert übernommen (nur die Dateien, die der Decoder braucht); `shim/`: eigene kleine Ersatz-Header (`<array>`, `<cmath>` …), weil es auf dem Gerät keine C++-Bibliothek gibt; `voc_glue.cc`, `voc.h`: eigene C-Schnittstelle und der Benchmark |
| Speicher | Zustand 6,6 KB (fest im SRAM, kein `new`), Code und Tabellen gut 100 KB |

## Bauen

Die CI hat keinen C++-Compiler für C-SKY. Deshalb liegt die fertige Bibliothek `libn8voc.a` im Repo; die Firmware
linkt sie. Neu bauen (nach Änderungen an `src/`, `shim/` oder `voc_glue.cc`):

```
make -C firmware/n8 voc-lib CROSS=/opt/csky-elf/bin/csky-elf- CXX_CROSS=/opt/csky-cxx/bin/csky-elf-
```

`csky-elf-g++` entsteht wie der C-Compiler (GCC 14.2, siehe `docs/sonde.md`), nur mit `--enable-languages=c,c++`
und `make all-gcc` (ohne libstdc++). Die Bibliothek ist reproduzierbar (gleiche Quellen → gleiche Bytes).

## Prüfen

`make -C firmware/n8 test` übersetzt dieselben Quellen mit denselben Ersatz-Headern für den PC, dekodiert 250
Prüfrahmen und vergleicht den Prüfwert mit `VOC_BENCH_HASH` in `voc.h`. Am PC ist die Ausgabe bitgleich zur
> Ab Firmware 1.3.0 nicht mehr gelinkt: am Gerät 226,8 ms je Rahmen (zu langsam), DMR-Sprache kommt aus dem Codec
> der Spenderfirmware v1.06 ([docs/codec.md](../../../docs/codec.md)).

Original-Bibliothek von N8Crosslink (geprüft am 08.12.2026). Am Gerät rechnete **Menü › Vocoder-Test** (bis 1.2.1) dieselben 250
Rahmen und zeigt Rechenzeit, ob der Prüfwert gleich ist und ob der Tonpuffer läuft.
