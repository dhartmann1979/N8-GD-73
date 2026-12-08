/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Copyright (c) 2026 Die N8schicht */
/* Einsprung der N8-GD-73-Firmware (übernommen aus der eigenen Sonde, firmware/sonde/entry.S).
 *
 * Der Bootloader springt auf 0x0301A000 und startet die Anwendung nur, wenn sie mit 2C 11 01 C0 beginnt
 * ("lrw r1, [Einsprung + 0xB0]; mtcr r1, psr"), an Einsprung + 0xB0 liegt der PSR-Wert. Danach:
 *  1. Watchdog füttern.
 *  2. Code und Daten ins SRAM kopieren und von dort laufen (Flash-Controller und Cache sind dann egal).
 *  3. Eigene Ausnahmetabelle (VBR): Jede CPU-Ausnahme landet in n8_fault (main.c). */

#define WDT_BASE 0x14010000

	.section .entry, "ax"
	.align	2
	.global	n8_entry
n8_entry:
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

	/* 1b. Selbsthaltung der Versorgung: GPIO B20 als Ausgang auf 1, so früh wie möglich (wie die Originalfirmware
	 * gleich nach dem Start; ohne das bleibt das Gerät nur an, solange Ein/Aus gedrückt ist). Vorher die
	 * Pin-Funktion in CLK_MGR 0x038 (Bits 19, 20) setzen, wie es die Originalfirmware beim Einschalten tut. */
	lrw	r2, 0x11000038
	ldw	r3, (r2, 0)
	lrw	r1, 0x00180000
	or	r3, r1
	stw	r3, (r2, 0)
	lrw	r2, 0x14100000
	lrw	r1, 0x00100000
	ldw	r3, (r2, 0)
	or	r3, r1
	stw	r3, (r2, 0)
	ldw	r3, (r2, 4)
	or	r3, r1
	stw	r3, (r2, 4)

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

/* Gemeinsamer Eingang aller Ausnahmen, liegt im RAM. Nummer aus PSR (Bits 23:16) und EPC an n8_fault, mit
 * frischem Stapel. Danach wieder Ausnahmen an (sonst wäre die nächste ein Doppelfehler), Interrupts bleiben aus.
 * n8_fault kehrt nicht zurück. */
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
	lrw	r3, n8_fault
	jsr	r3
7:	br	7b
