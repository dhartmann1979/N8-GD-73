# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Die N8schicht
#
# N8-Optik-Patch für die Originalfirmware GD-73 v1.06 bauen (docs/optik.md):
#   make            -> build/n8-gd73-optik.n8p (csky-elf-gcc im PATH oder CROSS=/pfad/csky-elf-)
#   make sim        -> Bildschirmfotos aus dem Simulator nach build/sim/*.png (Host-Compiler, python3 mit PIL)
# Die App wendet den Patch beim Flashen auf die Originalfirmware v1.06 an; im Repository steht nichts davon.

CROSS ?= csky-elf-
CC := $(CROSS)gcc
OBJCOPY := $(CROSS)objcopy
NM := $(CROSS)nm
SIZE := $(CROSS)size
B := build
VERSION := $(shell sed -n 's/.*OPTIK_VERSION "\(.*\)"/\1/p' optik.h)

CFLAGS := -mcpu=ck803s -mlittle-endian -mno-high-registers -msoft-float -Os -std=c11 -Wall -Wextra -Werror \
	-ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns -ffunction-sections -fdata-sections -fno-common
LDFLAGS := -nostdlib -nostartfiles -T optik.ld -Wl,--gc-sections -Wl,-Map=$(B)/optik.map -Wl,--no-warn-rwx-segments \
	-Wl,--undefined=n8_start -Wl,--undefined=n8_lcd_cmd -Wl,--undefined=n8_lcd_data -Wl,--undefined=n8_lcd_power_on \
	-Wl,--undefined=n8_boot_logo -Wl,--undefined=n8_clear \
	-Wl,--undefined=n8_title -Wl,--undefined=n8_item -Wl,--undefined=n8_scroll -Wl,--undefined=n8_label -Wl,--undefined=n8_ptext -Wl,-e,n8_start

SRC := start.c optik.c compose.c ../n8/gfx.c
HDR := $(wildcard *.h) ../n8/gfx.h ../n8/font.h

all: $(B)/n8-gd73-optik.n8p

$(B):
	mkdir -p $(B)

$(B)/font16.bin: font16.py ../n8/font.py | $(B)
	python3 font16.py $@

$(B)/optik.elf: $(SRC) $(HDR) optik.ld Makefile | $(B)
	$(CC) $(CFLAGS) $(LDFLAGS) $(SRC) -lgcc -o $@
	$(SIZE) $@

$(B)/optik.bin: $(B)/optik.elf
	$(OBJCOPY) -O binary -j .text $< $@

$(B)/optik.sym: $(B)/optik.elf
	$(NM) $< > $@

$(B)/n8-gd73-optik.n8p: $(B)/optik.bin $(B)/optik.sym $(B)/font16.bin hooks.txt mkpatch.py
	python3 mkpatch.py hooks.txt $(B)/optik.sym $(B)/optik.bin $(VERSION) $@

clean:
	rm -rf $(B)

.PHONY: all clean sim
