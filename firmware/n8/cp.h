// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Codeplug der N8-Firmware: ein Abbild "N8CP" mit Grundeinstellungen (N8S1), Kanalliste (N8C1) und Kontakten (N8K1).
// Aufbau in docs/spec/codeplug.md. Das CPS liest und schreibt es per USB (Befehle 7-11, cp_store.c), die Firmware legt
// es im Datenflash ab (oberste 64 KB, nie im Bereich des Abgleichs).
#pragma once
#include <stdint.h>

#define CP_MAX 24576u // 6 Sektoren zu 4 KB
#define CP_HDR 32u
#define CP_SET_LEN 128u
#define CP_CH_ENTRY 36u

enum cp_err {
	CP_OK = 0,
	CP_E_MAGIC = 1,	   // Kennung/Version des Abbilds
	CP_E_LEN = 2,	   // Länge oder Abschnitt außerhalb
	CP_E_CRC = 3,	   // Prüfsumme des Abbilds
	CP_E_SETTINGS = 4, // Einstellungsblock N8S1 kaputt
	CP_E_CHANNELS = 5, // Kanalblock N8C1 kaputt
	CP_E_CONTACTS = 6, // Kontaktblock N8K1 kaputt
	CP_E_FLASH = 7,	   // Datenflash antwortet nicht / unbekannte Größe
	CP_E_FOREIGN = 8,  // Bereich im Datenflash enthält fremde Daten: nichts gelöscht
	CP_E_VERIFY = 9,   // Zurücklesen stimmt nicht
};

// Abbild aus dem aktuellen Zustand bauen (Einstellungen, Kanäle, ohne Kontakte). Liefert die Länge.
uint32_t cp_build(uint8_t *img, uint32_t max);
// Abbild prüfen (alle Blöcke); 0 = in Ordnung, sonst enum cp_err
int cp_check(const uint8_t *img, uint32_t len);
// Geprüftes Abbild übernehmen: Einstellungen, Kanäle, Kontakte (fehlt N8K1: eingebaute Sprechgruppen)
int cp_apply(const uint8_t *img, uint32_t len);
uint32_t cp_image_len(const uint8_t *img); // aus dem Kopf, 0 = kein Abbild
uint16_t cp_crc(const uint8_t *img, uint32_t len);
int cp_patch_settings(uint8_t *img, uint32_t len); // Gerätezustand eintragen: 1 geändert, 0 gleich, -1 kein Block

void cp_save_poll(uint32_t now, int busy);
void cp_save_flush(uint32_t now); // vor dem Ausschalten // cp_store.c: Änderungen 5 s nach der letzten speichern (busy: z. B. Senden)

// cp_store.c (nur am Gerät)
void cp_boot(void);			 // beim Start: aus dem Datenflash laden, sonst aus dem Zustand bauen
int cp_usb(const uint8_t *in, uint32_t len, uint8_t *out, uint32_t *n); // Status (0 ok, 1 unbekannt, 2 Länge, 3 Fehler)
int cp_source(void);			 // 0 = eingebaut, 1 = aus dem Datenflash
