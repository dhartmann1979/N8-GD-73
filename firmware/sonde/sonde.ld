/* SPDX-License-Identifier: MIT */
/* Copyright (c) 2026 Die N8schicht */
/* Speicher der Sonde. Im Flash ab 0x0301A000 (dort startet der Bootloader die Anwendung) liegt nur der Einsprung
 * (.entry) und dahinter das Ladeabbild. Ab 0.3 läuft alles andere, Code wie Daten, aus dem SRAM (0x10000-0x57FFF):
 * Der Einsprung kopiert es dorthin. So hängt die Sonde nicht davon ab, in welchem Zustand der Bootloader den
 * Flash-Controller (XIP, Einzelbit-Modus, Teiler) und den Cache hinterlässt. */
MEMORY
{
	FLASH (rx)  : ORIGIN = 0x0301A000, LENGTH = 920K
	RAM   (rwx) : ORIGIN = 0x00020000, LENGTH = 192K
}

ENTRY(sonde_entry)

SECTIONS
{
	.entry : {
		KEEP(*(.entry))
		. = ALIGN(4);
	} > FLASH

	/* Code, Konstanten und Daten: im Flash abgelegt, im RAM ausgeführt */
	.ram : {
		__ram_start = .;
		*(.text .text.*)
		*(.rodata .rodata.*)
		*(.data .data.*)
		. = ALIGN(4);
		__ram_end = .;
	} > RAM AT > FLASH
	__ram_load = LOADADDR(.ram);

	.bss (NOLOAD) : {
		__bss_start = .;
		*(.bss .bss.* COMMON)
		. = ALIGN(4);
		__bss_end = .;
	} > RAM

	/* Ausnahmetabelle der Sonde (VBR), 1-KB-ausgerichtet, wird beim Start gefüllt */
	.vectors (NOLOAD) : ALIGN(1024) {
		__vectors = .;
		. += 512;
	} > RAM

	__stack_top = 0x00050000;

	/DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
