// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// Oberfläche im N8-Stil, zeichnet in den Bildspeicher (gfx). Ohne Hardware, läuft auch im Simulator.
#pragma once
#include <stdint.h>
#include "keys.h"

struct ui_status {
	uint32_t clock_action; // aus clock_setup
	int timer;	       // Zeitquelle: 2 = APB-Zeitgeber, 1 = Kerntimer, 0 = geschätzt
	int usb;	       // 1 = vom Rechner konfiguriert
	uint32_t faults;
	int rf;		       // 1 = AT1846S antwortet
	uint16_t rf_id;
	int rssi_raw;
	int rssi_reg; // AT1846S 0x1B ganz (INFO zeigt beide Bytes)
	int sq_thr;   // Rauschsperre: Öffnungsschwelle als Rohwert (0 = aus)
	int rf44;     // AT1846S 0x44 zurückgelesen (Lautstärke im FM-Betrieb), -1 = unbekannt
	int route;    // B18: 1 = Ton analog vom AT1846S, 0 = aus dem HR_C7000
};

enum ui_request { UI_REQ_NONE, UI_REQ_POWER_OFF, UI_REQ_CONTRAST, UI_REQ_LIGHT, UI_REQ_INVERT, UI_REQ_VOLUME, UI_REQ_CODECTEST, UI_REQ_FMAUDIO };

// Sendezustand für die Fußzeile (main.c entscheidet, ui.c zeigt an)
enum ui_tx { UI_TX_IDLE, UI_TX_ON, UI_TX_OFF_MENU, UI_TX_BAND, UI_TX_NO_CAL, UI_TX_TIMEOUT, UI_TX_NO_RF, UI_TX_DMR_OFF, UI_TX_NO_ID, UI_TX_NO_CODEC };
#define UI_VOL_MAX 16 // 0 = aus, 1..16 in 3-dB-Schritten (audio.c)
#define UI_MIC_MAX 10 // Mikrofonverstärkung 1..10 (rf.c; 7..10 = Original-Stufen 2..6)
#define UI_TX_LIMIT_S 180u // Freifunk: höchstens 180 s am Stück

// Kanalliste (AFU) und Grundeinstellungen aus dem Codeplug des CPS (cp.c, docs/spec/codeplug.md)
#define UI_CH_MAX 200
struct ui_chan {
	uint32_t hz;
	char name[17];
	uint8_t tx, dmr, ts, cc; // tx = 0: nur hören
	uint32_t tg;
	uint16_t power_mw; // Höchstleistung des Kanals, 0 = wie im Menü
	uint16_t ctcss;	   // Sendeton in 0,1 Hz, 0 = keiner
};
int ui_channel_ctcss(void); // Sendeton des gewählten Kanals in 0,1 Hz (nur AFU-FM), 0 = keiner
void ui_set_channels(const struct ui_chan *c, int n); // n = 0: eingebaute Liste
int ui_channel_count(void);
const struct ui_chan *ui_channel_at(int i);
struct ui_settings {
	int freifunk;	  // Betriebsart nach dem Einschalten
	int squelch;	  // 0..9
	int light_s;	  // Sekunden bis Licht aus, 0 = immer an
	int power_mw;	  // 500 ... 2000
	uint32_t dmr_id;
	char callsign[9], line1[17], line2[17];
	// Gerätezustand (Menü/Tasten), im Einstellungsblock ab Byte 78; has_state = 0: unverändert lassen
	int has_state, volume, mic, fm_analog, contrast, channel, pmr_dmr;
};
void ui_get_settings(struct ui_settings *s);
void ui_apply_settings(const struct ui_settings *s);

void ui_init(uint32_t now);
void ui_event(enum key k, enum key_event e, uint32_t now);
void ui_tick(uint32_t now); // z. B. lange gedrückte Ein/Aus-Taste
// Empfangspegel in dBm für das S-Meter (unter -200: kein Wert, z. B. solange der RF-Teil fehlt)
void ui_rssi(int dbm);
void ui_draw(const struct ui_status *st, uint32_t now);
enum ui_request ui_take_request(void);
uint8_t ui_contrast(void);
void ui_mic_level(int raw); // beim Senden: Mikrofonpegel roh (-1: keiner) statt S-Meter
int ui_light(void);
int ui_light_timeout(void); // Sekunden bis Licht aus; 0 = immer aus, -1 = immer an
int ui_inverted(void);
int ui_volume(void);	      // 0..UI_VOL_MAX
#define UI_POWER_N 5
int ui_power(void);	      // 0 = 0,5 W (Abgleich klein) ... 4 = 2 W (Abgleich groß); Freifunk immer 0
int ui_fm_analog(void); // Menü FM-TON: 0 = über den HR_C7000 (Vorgabe), 1 = analog direkt vom AT1846S
int ui_mic(void);	      // 1..UI_MIC_MAX
void ui_battery(int raw, int charging); // Akku-Messwert (ADC, -1 = keiner) und Ladegerät
int ui_audio_test(void);       // Menü › Audio-Test: Schalter (AT_* in audio.h), sonst -1
int ui_battery_percent(void); // -1 ohne Messwert
int ui_charging(void);
int ui_squelch(void);	      // 0 = aus (immer offen), 1..9
int ui_dmr_tx_enabled(void); // Menü DMR-SENDEN (nach dem Einschalten immer AUS)
uint32_t ui_dmr_id(void);     // eigene DMR-ID aus dem Codeplug, 0 = keine
uint32_t ui_channel_tg(void); // Sprechgruppe des gewählten DMR-Kanals
int ui_tx_enabled(void);      // Menü SENDEN (nach dem Einschalten immer AUS)
int ui_tx_channel_ok(void);   // gewählter Kanal darf senden
int ui_ptt(void);	      // PTT gedrückt und Hauptanzeige sichtbar
void ui_tx(enum ui_tx s, uint32_t secs); // secs: verbleibende Sendezeit
void ui_squelch_open(int open);
const char *ui_menu_item(void); // markierter Menüpunkt (Simulator)
int ui_hint(void);     // unbestätigter Hinweis (LED blitzt gelb)
int ui_led_test(void); // Menü › LED-Test aktiv: 0..4, sonst -1
void ui_cal(int ok, int dac);
struct dmr_call;
void ui_dmr(const struct dmr_call *c); // laufender oder letzter DMR-Ruf (NULL: keiner)
struct dmr_hw_raw;
void ui_dmr_raw(const struct dmr_hw_raw *r); // Rohwerte für Menü › DMR-Test (NULL: Basisband aus)
// Ergebnis Menü › Codec-Test (Codec aus der Spenderfirmware, docs/codec.md)
struct ui_codec {
	int slot;     // 0 fehlt, 1 falsch, 2 Anschluss passt nicht, 3 bereit
	int runs;     // Durchläufe der Echtheitsprüfung
	uint32_t ret[3];
	uint32_t ms;
	int chip_ack; // Sicherheitschip hat auf 0x7A geantwortet
	int flag;
	uint32_t key;
	uint32_t addr;	// Slot-Adresse im Flash
	uint32_t word0; // erstes Wort dort (0xFFFFFFFF = leer, nichts mitgeschrieben)
	int dec_err;	  // Decoder-Probe: Fehlerzahl des letzten Rahmens, -1 = nicht gelaufen
	uint32_t dec_ms10; // Zeit für 10 Rahmen (200 ms Sprache) in ms
	int dec_peak;	  // größter Betrag der Samples
	int reason, blocks, first_bad, bad; // bei FALSCH (codec_diag)
	uint32_t code_crc;
};
void ui_codec_result(const struct ui_codec *r);
void ui_audio_mode(int m); // AUDIO-TEST: 2 = Takt der Hardware, 1 = eigene Uhr
int ui_channel_cc(void);			   // Farbcode des DMR-Kanals
int ui_channel_dmr(void);	   // gewählter Kanal ist DMR	      // Abgleich gelesen, DAC-Wert kleine Leistung für den Kanal
uint32_t ui_freq_hz(void); // gewählte Empfangsfrequenz

// Für Simulator und Tests: Bildschirm direkt wählen
enum ui_screen { SCR_BOOT, SCR_MAIN, SCR_MENU, SCR_KEYTEST, SCR_DISPLAY, SCR_INFO, SCR_OFF, SCR_CONTACTS, SCR_TGS, SCR_DMRTEST, SCR_CODECTEST, SCR_LEDTEST, SCR_AUDIOTEST };
void ui_show(enum ui_screen s);
