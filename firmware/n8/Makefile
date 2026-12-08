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

SRC := main.c board.c lcd.c gfx.c keys.c keys_hw.c ui.c usb.c rf.c audio.c cal.c dmr.c contacts.c dmr_hw.c
HDR := $(wildcard *.h) font.h

all: $(B)/n8-gd73.bin

font.h: font.py
	python3 font.py > $@

$(B)/n8-gd73.elf: entry.S $(SRC) $(HDR) n8.ld Makefile | $(B)
	$(CC) $(CFLAGS) $(LDFLAGS) entry.S $(SRC) -lgcc -o $@
	$(SIZE) $@

$(B)/n8-gd73.bin: $(B)/n8-gd73.elf
	$(OBJCOPY) -O binary $< $@
	python3 ../sonde/check_image.py $@

sim: $(B)/sim/n8sim
	cd $(B)/sim && mkdir -p anim && ./n8sim >/dev/null

$(B)/sim/n8sim: sim/sim.c gfx.c keys.c ui.c dmr.c contacts.c $(HDR) | $(B)
	mkdir -p $(B)/sim
	cc -std=c11 -Wall -Wextra -Werror -O1 -I. sim/sim.c gfx.c keys.c ui.c dmr.c contacts.c -o $@

test: $(B)
	cc -std=c11 -Wall -Wextra -Werror -O1 -I. test/dmr_test.c dmr.c contacts.c -o $(B)/dmr_test
	$(B)/dmr_test

$(B):
	mkdir -p $@

clean:
	rm -rf $(B)

.PHONY: all sim test clean
