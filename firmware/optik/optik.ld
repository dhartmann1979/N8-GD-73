/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Copyright (c) 2026 Die N8schicht */
/* N8-Optik: eigener Code hinter der Originalfirmware v1.06 im Programmflash (läuft dort direkt, wie der größte Teil
 * der Originalfirmware), Variablen in einem Stück SRAM, das v1.06 nicht benutzt (docs/optik.md, „Speicher“).
 *   v1.06 im Flash: 0x0301A000 … 0x03084A0B (Datei), danach frei bis 0x03100000
 *   v1.06 im SRAM:  0x10000 … 0x552CF (Code, Daten, .bss), Startstapel bis 0x562CF; darüber frei */
MEMORY
{
	FLASH (rx)  : ORIGIN = 0x03085000, LENGTH = 0x03100000 - 0x03085000
	RAM   (rw)  : ORIGIN = 0x00056400, LENGTH = 0x00058000 - 0x00056400
}

SECTIONS
{
	.text : {
		KEEP(*(.text.n8_*))
		*(.text .text.*)
		*(.rodata .rodata.*)
		. = ALIGN(4);
		__optik_end = .;
	} > FLASH

	.data : { *(.data .data.* .sdata .sdata.*) } > RAM
	ASSERT(SIZEOF(.data) == 0, "N8-Optik darf keine vorbelegten Variablen haben (nichts kopiert sie ins RAM)")

	.bss (NOLOAD) : {
		__bss_start = .;
		*(.bss .bss.* .sbss .sbss.* COMMON)
		. = ALIGN(4);
		__bss_end = .;
	} > RAM

	/DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
