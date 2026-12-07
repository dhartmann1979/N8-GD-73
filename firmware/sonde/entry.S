/* SPDX-License-Identifier: MIT */
/* Copyright (c) 2026 Die N8schicht */
/* Einsprung der N8-GD-73-Sonde.
 *
 * Der Bootloader des GD-73 springt auf das erste Byte der Anwendung (0x0301A000). Beim normalen Einschalten tut er
 * das nur, wenn die Anwendung mit denselben Bytes beginnt wie die Originalfirmware: 2C 11 01 C0, also
 * "lrw r1, [Einsprung + 0xB0]; mtcr r1, psr". Sonst bleibt er im Update-Modus. Diese Bytes stehen deshalb vorn, und
 * an Einsprung + 0xB0 liegt ein harmloser PSR-Wert (Supervisor, Interrupts aus). Gleiche Prüfung wie bei anderen
 * HR_C7000-Ladern (RadioFoundry, docs/spec/hardware-db25d.md 2 und boot/README.md). */
	.section .entry, "ax"
	.align	2
	.global	sonde_entry
sonde_entry:
	.short	0x112C, 0xC001, 0x6420	/* lrw r1, [. + 0xB0]; mtcr r1, psr */
	br	1f
	.org	0xB0
	.long	0x80000100		/* Supervisor, Ausnahmen an, Interrupts aus */
1:	psrclr	ie
	lrw	r0, __stack_top
	mov	sp, r0

	/* Initialisierte Daten aus dem Flash ins RAM, dann .bss löschen */
	lrw	r1, __data_load
	lrw	r2, __data_start
	lrw	r3, __data_end
2:	cmphs	r2, r3
	bt	3f
	ldw	r0, (r1, 0)
	stw	r0, (r2, 0)
	addi	r1, 4
	addi	r2, 4
	br	2b
3:	movi	r0, 0
	lrw	r2, __bss_start
	lrw	r3, __bss_end
4:	cmphs	r2, r3
	bt	5f
	stw	r0, (r2, 0)
	addi	r2, 4
	br	4b
5:	jbsr	main
6:	br	6b
