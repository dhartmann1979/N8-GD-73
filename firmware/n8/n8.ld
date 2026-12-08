/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Copyright (c) 2026 Die N8schicht */
/* Speicher der N8-GD-73-Firmware: Einsprung im Flash ab 0x0301A000, alles andere läuft aus dem SRAM
 * (0x10000-0x57FFF), der Einsprung kopiert es dorthin. Aufbau wie bei der Sonde.
 *
 * SRAM-Aufteilung (docs/codec.md):
 *   0x10000-0x23C8F  DMR-Codec aus dem Codec-Slot (codec.c), sonst frei
 *   0x24000-0x4FFFF  diese Firmware (Code, Daten, .bss, Ausnahmetabelle, Stapel von oben)
 *   0x50000-0x57FFF  Arbeitsspeicher des Codecs (Zustände, Puffer, Merker ab 0x57F00)
 * Hinter dem Abbild im Flash (nächste 4-KB-Grenze nach __image_end) hängt die App beim Flashen den Codec-Slot an. */
MEMORY
{
	FLASH (rx)  : ORIGIN = 0x0301A000, LENGTH = 920K
	RAM   (rwx) : ORIGIN = 0x00024000, LENGTH = 176K
}

ENTRY(n8_entry)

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
	__image_end = LOADADDR(.ram) + SIZEOF(.ram);

	.bss (NOLOAD) : {
		__bss_start = .;
		*(.bss .bss.* COMMON)
		. = ALIGN(4);
		__bss_end = .;
	} > RAM

	/* Ausnahmetabelle (VBR), 1-KB-ausgerichtet, wird beim Start gefüllt */
	.vectors (NOLOAD) : ALIGN(1024) {
		__vectors = .;
		. += 512;
	} > RAM

	__stack_top = 0x00050000;

	/DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
