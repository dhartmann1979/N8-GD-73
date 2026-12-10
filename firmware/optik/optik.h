/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Copyright (c) 2026 Die N8schicht */
/* N8-Optik für die Originalfirmware v1.06: gemeinsame Teile von Display-Schicht (optik.c) und Bildaufbau
 * (compose.c). compose.c läuft auch im Simulator auf dem PC (sim/). */
#pragma once
#include <stdint.h>

#define OPTIK_VERSION "2.1.0"
#define OPTIK_TICK_MS 20
#define OPTIK_PRIO 45 /* unter allen Tasks der Originalfirmware (dort 18 … 38) */

struct optik_state {
	uint32_t now_ms;    /* Zeit seit Start des N8-Tasks */
	uint8_t contrast;   /* zuletzt gesetzter Kontrast (Befehl 0x81) */
	uint8_t display_off;
	uint8_t logo;	    /* Startbild anzeigen, bis die Originalfirmware wieder zeichnet */
};
extern struct optik_state optik;

/* Was die Originalfirmware seit dem letzten Löschen des Bildes an Menüteilen gezeichnet hat (Stufe 2). Die Einträge
 * kommen aus den umgebogenen Aufrufen von Titel, Menüzeile und Bildlaufleiste (optik.c, hooks.txt). */
#define SCENE_ITEMS 2
#define SCENE_TEXT 24
struct optik_scene {
	uint8_t title_seen;  /* Titelzeile gezeichnet */
	uint8_t scroll_seen; /* Bildlaufleiste gezeichnet: Liste mit Menüzeilen */
	uint8_t foreign;     /* Text mit Zeichen außerhalb ASCII (Chinesisch): dann bleibt das Originalbild */
	uint8_t n_items;
	char title[SCENE_TEXT];
	struct {
		uint8_t page, inv;
		char s[SCENE_TEXT];
	} item[SCENE_ITEMS];
	uint16_t total, pos; /* Einträge der Liste und gewählter Eintrag (0 …) */
	/* Hauptanzeige (Stufe 3): Text, den die Originalfirmware je Seite zuletzt in eine 16 Punkte hohe Zeile geschrieben
	 * hat, mit Prüfsumme der Zeile direkt danach. Stimmt die Prüfsumme im Bild noch, zeichnet compose.c die Zeile neu. */
	struct {
		uint8_t valid, foreign, inv;
		char s[SCENE_TEXT];
		uint32_t sum;
	} line[8];
	uint32_t seq_end;    /* Zeichenzähler nach dem letzten Menüteil: zeichnet danach noch etwas, bleibt das Original */
};

void optik_init(void);
/* Aus dem Bild der Originalfirmware (8 Seiten zu 132 Spalten) das N8-Bild in gfx_fb zusammensetzen. */
void optik_compose(const uint8_t stock[8][132], const struct optik_scene *sc, uint32_t seq);
/* Prüfsumme einer Textzeile auf Seite page (Seiten page-1 … page+1) im Bild der Originalfirmware */
uint32_t optik_line_sum(const uint8_t sh[8][132], int page);
/* 1: compose.c will auch ohne neues Bild der Originalfirmware neu zeichnen (Animation läuft) */
int optik_animating(void);
