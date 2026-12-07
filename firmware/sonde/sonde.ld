/* SPDX-License-Identifier: MIT */
/* Copyright (c) 2026 Die N8schicht */
/* Speicher der Sonde: Programm im Flash ab 0x0301A000 (dort startet der Bootloader die Anwendung), Daten und Stapel
 * im SRAM 0x10000-0x57FFF des HR_C7000. Die Sonde bleibt klein und braucht keinen Heap. */
MEMORY
{
	FLASH (rx)  : ORIGIN = 0x0301A000, LENGTH = 920K
	RAM   (rwx) : ORIGIN = 0x00020000, LENGTH = 192K
}

ENTRY(sonde_entry)

SECTIONS
{
	.text : {
		KEEP(*(.entry))
		*(.text .text.*)
		*(.rodata .rodata.*)
		. = ALIGN(4);
	} > FLASH

	.data : {
		__data_start = .;
		*(.data .data.*)
		. = ALIGN(4);
		__data_end = .;
	} > RAM AT > FLASH
	__data_load = LOADADDR(.data);

	.bss (NOLOAD) : {
		__bss_start = .;
		*(.bss .bss.* COMMON)
		. = ALIGN(4);
		__bss_end = .;
	} > RAM

	__stack_top = 0x00050000;

	/DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
