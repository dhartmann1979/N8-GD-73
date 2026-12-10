/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Copyright (c) 2026 Die N8schicht */
/* N8-Optik für die Originalfirmware v1.06: gemeinsame Teile von Display-Schicht (optik.c) und Bildaufbau
 * (compose.c). compose.c läuft auch im Simulator auf dem PC (sim/). */
#pragma once
#include <stdint.h>

#define OPTIK_VERSION "2.0.0"
#define OPTIK_TICK_MS 20
#define OPTIK_PRIO 45 /* unter allen Tasks der Originalfirmware (dort 18 … 38) */

struct optik_state {
	uint32_t now_ms;    /* Zeit seit Start des N8-Tasks */
	uint8_t contrast;   /* zuletzt gesetzter Kontrast (Befehl 0x81) */
	uint8_t display_off;
	uint8_t logo;	    /* Startbild anzeigen, bis die Originalfirmware wieder zeichnet */
};
extern struct optik_state optik;

void optik_init(void);
/* Aus dem Bild der Originalfirmware (8 Seiten zu 132 Spalten) das N8-Bild in gfx_fb zusammensetzen. */
void optik_compose(const uint8_t stock[8][132]);
/* 1: compose.c will auch ohne neues Bild der Originalfirmware neu zeichnen (Animation läuft) */
int optik_animating(void);
