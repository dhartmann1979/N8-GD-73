# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Die N8schicht
#
# N8-GD-73-Firmware bauen: make (csky-elf-gcc im PATH oder CROSS=/pfad/csky-elf-)
# Ergebnis: build/n8-gd73.bin, wird mit dem N8-GD-73-Flasher geschrieben.
# make sim: Oberfläche auf dem PC durchspielen und Bildschirmfotos nach build/sim/*.png schreiben.

CROSS ?= csky-elf-
CC := $(CROSS)gcc
OBJCOPY := $(CROSS)objcopy
SIZE := $(CROSS)size
B := build

CFLAGS := -mcpu=ck803s -mlittle-endian -mno-high-registers -msoft-float -Os -std=c11 -Wall -Wextra -Werror \
	-ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns -ffunction-sections -fdata-sections -fno-common
LDFLAGS := -nostdlib -nostartfiles -T n8.ld -Wl,--gc-sections -Wl,-Map=$(B)/n8-gd73.map -Wl,--no-warn-rwx-segments

SRC := main.c board.c lcd.c gfx.c keys.c keys_hw.c ui.c usb.c rf.c audio.c cal.c dmr.c contacts.c dmr_hw.c led.c adc.c bat.c si2c.c codec.c voice.c cp.c cp_store.c
HDR := $(wildcard *.h) font.h

# Vocoder (C++, vocoder/src aus N8Crosslink). Die Bibliothek liegt fertig im Repo (vocoder/libn8voc.a), damit die
# CI ohne C++-Compiler auskommt; neu bauen mit: make voc-lib CXX_CROSS=/opt/csky-cxx/bin/csky-elf-
VOC_LIB := vocoder/libn8voc.a
CXX_CROSS ?= $(CROSS)
VOC_CXXFLAGS := -mcpu=ck803s -mlittle-endian -mno-high-registers -msoft-float -O2 -std=c++17 -ffreestanding \
	-fno-exceptions -fno-rtti -fno-threadsafe-statics -nostdinc++ -DN8_TARGET -ffunction-sections -fdata-sections \
	-ffile-prefix-map=$(CURDIR)=. -Ivocoder/shim -Ivocoder/src -Ivocoder
VOC_SRC := $(sort $(wildcard vocoder/src/*.cc)) vocoder/voc_glue.cc
VOC_OBJ := $(patsubst %.cc,$(B)/voc/%.o,$(notdir $(VOC_SRC)))

all: $(B)/n8-gd73.bin

font.h: font.py
	python3 font.py > $@

$(B)/n8-gd73.elf: entry.S $(SRC) $(HDR) $(VOC_LIB) n8.ld Makefile | $(B)
	$(CC) $(CFLAGS) $(LDFLAGS) entry.S $(SRC) $(VOC_LIB) -lgcc -o $@
	$(SIZE) $@

$(B)/n8-gd73.bin: $(B)/n8-gd73.elf
	$(OBJCOPY) -O binary $< $@
	python3 ../sonde/check_image.py $@

sim: $(B)/sim/n8sim
	cd $(B)/sim && mkdir -p anim && ./n8sim >/dev/null

$(B)/sim/n8sim: sim/sim.c gfx.c keys.c ui.c dmr.c contacts.c bat.c cp.c $(HDR) | $(B)
	mkdir -p $(B)/sim
	cc -std=c11 -Wall -Wextra -Werror -O1 -I. sim/sim.c gfx.c keys.c ui.c dmr.c contacts.c bat.c cp.c -o $@

test: $(B)
	cc -std=c11 -Wall -Wextra -Werror -O1 -I. test/dmr_test.c dmr.c contacts.c -o $(B)/dmr_test
	$(B)/dmr_test
	cc -std=c11 -Wall -Wextra -Werror -O1 -I. test/cp_test.c cp.c ui.c gfx.c keys.c dmr.c contacts.c bat.c -o $(B)/cp_test
	$(B)/cp_test $(B)/cp_default.bin
	if command -v g++ >/dev/null; then $(MAKE) voc-test; else echo "kein g++: Vocoder-Test übersprungen"; fi

voc-test: | $(B)
	mkdir -p $(B)/voch
	for f in $(VOC_SRC); do g++ -std=c++17 -O2 -nostdinc++ -fno-exceptions -fno-rtti -Ivocoder/shim -Ivocoder/src -Ivocoder -c $$f -o $(B)/voch/$$(basename $$f .cc).o || exit 1; done
	cc -O1 -c test/voc_test.c -o $(B)/voch/voc_test.o
	g++ $(B)/voch/*.o -o $(B)/voc_test
	$(B)/voc_test | tee $(B)/voc_test.txt
	grep -q "0x$$(sed -n 's/.*VOC_BENCH_HASH 0x\([0-9A-F]*\).*/\1/p' vocoder/voc.h)" $(B)/voc_test.txt

voc-lib: | $(B)
	mkdir -p $(B)/voc
	for f in $(VOC_SRC); do $(CXX_CROSS)g++ $(VOC_CXXFLAGS) -c $$f -o $(B)/voc/$$(basename $$f .cc).o || exit 1; done
	$(CROSS)ar rcsD $(VOC_LIB).new $(VOC_OBJ)
	mv $(VOC_LIB).new $(VOC_LIB)

$(B):
	mkdir -p $@

clean:
	rm -rf $(B)

.PHONY: all sim test clean voc-lib voc-test
