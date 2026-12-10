// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Erster Schritt des Patches: Der Startcode der Originalfirmware ruft am Ende ihre Hauptfunktion auf. Der Patch
// biegt diesen Aufruf auf n8_start um: Unseren RAM-Bereich löschen (die Originalfirmware löscht nur ihren eigenen),
// dann weiter wie gehabt. Läuft vor dem Betriebssystem, Interrupts sind aus.
#include <stdint.h>

#define V106_MAIN 0x0002ACF0u // Hauptfunktion der Originalfirmware (im RAM)

extern uint32_t __bss_start[], __bss_end[];

void n8_start(void) {
	for (uint32_t *p = __bss_start; p < __bss_end; p++) *p = 0;
	((void (*)(void))V106_MAIN)();
	for (;;) {
	}
}

// Der Compiler setzt Strukturkopien in Aufrufe dieser beiden um.
#include <stddef.h>
void *memcpy(void *d, const void *s, size_t n) {
	uint8_t *a = d;
	const uint8_t *b = s;
	while (n--) *a++ = *b++;
	return d;
}
void *memset(void *d, int v, size_t n) {
	uint8_t *a = d;
	while (n--) *a++ = (uint8_t)v;
	return d;
}
