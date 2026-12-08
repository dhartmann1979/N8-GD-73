/* SPDX-License-Identifier: MIT */
/* Copyright (c) 2026 Die N8schicht */
/* Einsprung der N8-GD-73-Sonde.
 *
 * Der Bootloader des GD-73 springt auf das erste Byte der Anwendung (0x0301A000). Beim normalen Einschalten tut er
 * das nur, wenn die Anwendung mit 2C 11 01 C0 beginnt, also "lrw r1, [Einsprung + 0xB0]; mtcr r1, psr". Sonst
 * bleibt er im Update-Modus. Gleiche Prüfung wie bei anderen HR_C7000-Ladern (RadioFoundry,
 * docs/spec/hardware-db25d.md 2 und boot/README.md). Die Befehle stehen hier als Befehle, der Assembler erzeugt
 * daraus genau diese Bytes (check_image.py prüft das), und an Einsprung + 0xB0 liegt der PSR-Wert.
 *
 * Ab 0.3 macht der Einsprung den Start unabhängig vom Zustand, den der Bootloader hinterlässt:
 *  1. Watchdog sofort füttern (falls der Bootloader ihn scharf gelassen hat).
 *  2. Code und Daten ins SRAM kopieren und von dort laufen: Flash-Controller und Cache sind dann egal.
 *  3. Eine eigene Ausnahmetabelle (VBR) setzen. Jede CPU-Ausnahme landet in sonde_fault (sonde.c): Die Sonde merkt
 *     sich Nummer, Adresse und Startschritt und startet ihren USB-Teil neu, statt im Bootloader zu verschwinden. */

#define WDT_BASE 0x14010000

	.section .entry, "ax"
	.align	2
	.global	sonde_entry
sonde_entry:
	lrw	r1, [psr_start]		/* 2C 11 */
	mtcr	r1, psr			/* 01 C0 20 64: Supervisor, Ausnahmen an, Interrupts aus */
	br	start
	.org	0xB0
psr_start:
	.long	0x80000100

start:
	/* 1. Watchdog füttern: Schlüssel, Futter, Sperre */
	lrw	r2, WDT_BASE
	lrw	r3, 0x5ADA7200
	stw	r3, (r2, 0x00)
	lrw	r3, 0x55AADD22
	stw	r3, (r2, 0x14)
	movi	r3, 0
	stw	r3, (r2, 0x00)

	lrw	r0, __stack_top
	mov	sp, r0

	/* 2. Code, Konstanten und Daten aus dem Flash ins RAM, dann .bss löschen */
	lrw	r1, __ram_load
	lrw	r2, __ram_start
	lrw	r3, __ram_end
1:	cmphs	r2, r3
	bt	2f
	ldw	r0, (r1, 0)
	stw	r0, (r2, 0)
	addi	r1, 4
	addi	r2, 4
	br	1b
2:	movi	r0, 0
	lrw	r2, __bss_start
	lrw	r3, __bss_end
3:	cmphs	r2, r3
	bt	4f
	stw	r0, (r2, 0)
	addi	r2, 4
	br	3b

	/* 3. Ausnahmetabelle: alle 128 Einträge auf fault_entry, dann VBR setzen */
4:	lrw	r1, fault_entry
	lrw	r2, __vectors
	movi	r3, 128
5:	stw	r1, (r2, 0)
	addi	r2, 4
	subi	r3, 1
	bnez	r3, 5b
	lrw	r2, __vectors
	mtcr	r2, vbr

	/* main liegt im RAM, weiter weg als ein Sprung reicht */
	lrw	r3, main
	jsr	r3
6:	br	6b

/* Gemeinsamer Eingang aller Ausnahmen, liegt im RAM. Nummer aus PSR (Bits 23:16) und EPC an sonde_fault, mit
 * frischem Stapel. Danach wieder Ausnahmen an (sonst wäre die nächste ein Doppelfehler), Interrupts bleiben aus.
 * sonde_fault kehrt nicht zurück. */
	.section .text.fault, "ax"
	.align	2
	.global	fault_entry
fault_entry:
	mfcr	r0, psr
	lsri	r0, r0, 16
	andi	r0, r0, 0xff
	mfcr	r1, epc
	lrw	r2, __stack_top
	mov	sp, r2
	lrw	r2, 0x80000100
	mtcr	r2, psr
	lrw	r3, sonde_fault
	jsr	r3
7:	br	7b
