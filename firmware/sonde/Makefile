# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Die N8schicht
#
# N8-GD-73-Sonde bauen: make (csky-elf-gcc im PATH oder CROSS=/pfad/csky-elf-)
# Ergebnis: build/n8-gd73-sonde.bin, wird mit dem N8-GD-73-Flasher geschrieben.

CROSS ?= csky-elf-
CC := $(CROSS)gcc
OBJCOPY := $(CROSS)objcopy
SIZE := $(CROSS)size
B := build

CFLAGS := -mcpu=ck803s -mlittle-endian -mno-high-registers -msoft-float -Os -std=c11 -Wall -Wextra -Werror \
	-ffreestanding -fno-builtin -ffunction-sections -fdata-sections -fno-common
LDFLAGS := -nostdlib -nostartfiles -T sonde.ld -Wl,--gc-sections -Wl,-Map=$(B)/n8-gd73-sonde.map \
	-Wl,--no-warn-rwx-segments

all: $(B)/n8-gd73-sonde.bin

$(B)/n8-gd73-sonde.elf: entry.S sonde.c font5x7.h sonde.ld Makefile | $(B)
	$(CC) $(CFLAGS) $(LDFLAGS) entry.S sonde.c -lgcc -o $@
	$(SIZE) $@

$(B)/n8-gd73-sonde.bin: $(B)/n8-gd73-sonde.elf
	$(OBJCOPY) -O binary $< $@
	python3 check_image.py $@

$(B):
	mkdir -p $@

clean:
	rm -rf $(B)

.PHONY: all clean
