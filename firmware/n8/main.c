// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// N8-GD-73-Firmware: Hauptschleife. Stand 0.6: Display, Tasten, Oberfläche, USB-Diagnose, FM-Empfang mit Squelch
// und Lautstärke, Senden (nur wenn im Menü eingeschaltet, nur erlaubte Kanäle, kleine Leistung, höchstens 180 s).
#include <stdint.h>
#include "audio.h"
#include "board.h"
#include "cal.h"
#include "cp.h"
#include "dmr.h"
#include "dmr_hw.h"
#include "adc.h"
#include "led.h"
#include "gfx.h"
#include "hw.h"
#include "keys.h"
#include "lcd.h"
#include "rf.h"
#include "ui.h"
#include "usb.h"
#include "codec.h"
#include "voice.h"

enum { ST_START = 1, ST_TIMER = 2, ST_LCD = 3, ST_USB = 4, ST_RF = 6, ST_RUN = 5, ST_AUDIO = 7, ST_CAL = 8, ST_CODEC = 9, ST_CP = 10 };

volatile uint32_t fw_faults, fw_fault_vec, fw_fault_pc, fw_fault_stage;
static volatile uint32_t stage;
static uint32_t clock_action;
static struct dmr_hw_raw dmr_raw;
static struct dmr_call dmr_call;
static uint32_t codec_test_at;
// Rauschsperre wie die Originalfirmware: Öffnungsschwelle (in -dBm) aus dem Abgleich je Frequenzbereich, minus
// Stufe; Rohwert = 137 - Schwelle (Einheit von AT1846S 0x1B/0x49). Ohne Abgleich 120 dBm. Stufe 1 = empfindlich,
// jede Stufe 2 dB mehr (Original: 1 dB je Stufe bei 0..9, dort ohne "aus").
static int sq_thr_set = -1;
static int sq_open_raw(uint32_t hz, int sq) {
	int a = cal_sq(hz, 0);
	if (!a) a = 120;
	return 137 - a + 2 * (sq > 0 ? sq - 1 : 0);
}

int main(void);

// Aus fault_entry (entry.S). Merkt sich die Ausnahme und startet main neu; der Schritt, in dem sie passierte,
// wird beim nächsten Mal übersprungen (z. B. ein fehlender Kerntimer).
void n8_fault(uint32_t vec, uint32_t pc) {
	fw_faults++;
	fw_fault_vec = vec;
	fw_fault_pc = pc;
	fw_fault_stage = stage;
	wdt_feed();
	if (fw_faults > 32)
		for (;;) delay(100000);
	main();
	for (;;) {
	}
}

static int skip(uint32_t st) { return fw_faults && fw_fault_stage == st; }

// Kodierer vorbereiten wie beim ersten Empfang: Echtheitsprüfung, dann Decoder und Encoder
static int enc_prepare(void) {
	struct codec_auth a;
	codec_auth_run(&a);
	return codec_dec_init() && codec_enc_ready();
}

int main(void) {
	stage = ST_START;
	if (!fw_faults) clock_action = clock_setup();
	stage = ST_TIMER;
	if (!skip(ST_TIMER)) time_init();
	stage = ST_LCD;
	int lcd = !skip(ST_LCD);
	if (lcd) lcd_init(ui_contrast());
	keys_hw_init();
	led_init();
	adc_init();
	ui_init(millis());
	ui_rssi(-999); // bis der RF-Teil misst: S-Meter leer
	stage = ST_USB;
	if (!skip(ST_USB)) usb_init();
	stage = ST_RF;
	int rf = !skip(ST_RF) && rf_init();
	stage = ST_AUDIO;
	int audio = rf && !skip(ST_AUDIO);
	if (audio) audio_init();
	stage = ST_CAL;
	if (!skip(ST_CAL)) cal_load();
	stage = ST_CP;
	int cp = !skip(ST_CP);
	if (cp) {
		cp_boot(); // Codeplug aus dem Datenflash (Einstellungen, Kanäle, Kontakte, gespeicherter Gerätezustand)
		if (lcd) lcd_contrast(ui_contrast());
		if (audio) audio_fm_c7000(!ui_fm_analog()), audio_volume(ui_volume());
	}
	stage = ST_CODEC;
	if (!skip(ST_CODEC)) codec_load(); // Prüfung und Decoder erst beim ersten DMR-Ruf bzw. im CODEC-TEST
	uint32_t rx_hz = 0;
	int rx_dmr = 0;
	stage = ST_RUN;

	// Squelch: Mittel über 4 Messungen, öffnet ab Schwelle, schließt 3 Stufen darunter und erst nach 150 ms
	int rs[4] = {0}, rsi = 0, sq_open = 0, rs_fill = 1;
	uint32_t sq_below_at = 0;
	// Senden
	enum ui_tx tx = UI_TX_IDLE;
	uint32_t tx_start = 0;
	int ptt_prev = 0;
	// DMR senden
	static int16_t dtx_pcm[160];
	static uint8_t dtx_burst[27];
	int dtx = 0, dtx_ending = 0, dtx_timeout = 0, dtx_n = 0, dtx_f = 0;

	uint32_t next_keys = 0, next_draw = 0, next_rssi = 0, next_bat = 0, power_off_at = 0;
	struct ui_status st = {0};
	for (;;) {
		time_poll();
		uint32_t now = millis();
		usb_task();
		if (cp) cp_save_poll(now, tx == UI_TX_ON);
		if ((int32_t)(now - next_keys) >= 0) {
			next_keys = now + 5;
			keys_feed(keys_hw_scan(), now);
			enum key k;
			enum key_event e;
			while (keys_next(&k, &e)) ui_event(k, e, now);
			ui_tick(now);
			switch (ui_take_request()) {
			case UI_REQ_CONTRAST:
				if (lcd) lcd_contrast(ui_contrast());
				break;
			case UI_REQ_LIGHT:
				if (lcd) lcd_light(ui_light());
				break;
			case UI_REQ_VOLUME:
				if (audio) audio_volume(ui_volume());
				break;
			case UI_REQ_FMAUDIO:
				if (audio) audio_fm_c7000(!ui_fm_analog());
				break;
			case UI_REQ_INVERT:
				if (lcd) lcd_invert(ui_inverted());
				break;
			case UI_REQ_CODECTEST:
				codec_test_at = now + 200; // erst "PRÜFT" zeigen, dann prüfen
				break;
			case UI_REQ_POWER_OFF:
				if (cp) cp_save_flush(now);
				power_off_at = now + 300; // erst "AUS" zeigen
				break;
			default:
				break;
			}
			if (power_off_at && (int32_t)(now - power_off_at) >= 0) {
				power_off_at = 0;
				power_off();
			}
		}
		// ── Senden: nur bei gedrückter PTT, Menü SENDEN = AN, erlaubter Kanal, Abgleich vorhanden, 180 s ──
		int ptt = ui_ptt();
		if (tx == UI_TX_ON && dtx) {
			// DMR: Mikrofon -> Kodierer -> Sprachbursts; nach PTT los erst Endburst, dann Träger aus
			uint32_t on_ms = now - tx_start;
			if (!dtx_ending && (!ptt || on_ms >= UI_TX_LIMIT_S * 1000u)) {
				dmr_hw_tx_end();
				dtx_ending = 1;
				dtx_timeout = ptt;
			}
			int16_t m80[80];
			if (!dtx_ending && audio_mic_read(now, m80)) {
				for (int i = 0; i < 80; i++) dtx_pcm[dtx_n++] = m80[i];
				if (dtx_n == 160) {
					dtx_n = 0;
					if (codec_enc_frame(dtx_pcm, dtx_burst + 9 * dtx_f) == 0 && ++dtx_f == 3) {
						dtx_f = 0;
						dmr_hw_tx_voice(dtx_burst);
					}
				}
			}
			if (!dmr_hw_tx_active() || now - tx_start > (UI_TX_LIMIT_S + 5u) * 1000u) {
				rf_tx_off(rx_hz);
				if (audio) audio_mic_stop(), audio_tx(0), audio_volume(ui_volume());
				dtx = 0;
				tx = dtx_timeout || ptt ? UI_TX_TIMEOUT : UI_TX_IDLE;
				if (!ptt) tx = UI_TX_IDLE;
			}
		} else if (tx == UI_TX_ON) {
			uint32_t on_ms = now - tx_start;
			if (!ptt || on_ms >= UI_TX_LIMIT_S * 1000u) {
				rf_tx_off(rx_hz);
				if (audio) audio_tx(0), audio_volume(ui_volume()); // 0x44 war beim Senden auf dem Sendepegel
				tx = ptt ? UI_TX_TIMEOUT : UI_TX_IDLE; // nach Ablauf erst PTT loslassen
			}
		} else if (ptt && !ptt_prev && ui_channel_dmr()) {
			// DMR senden (ab 1.9.0, ungetestet): nur AFU-Simplex, Menü SENDEN und DMR-SENDEN an, DMR-ID im Codeplug
			uint16_t dac = cal_pa_level(ui_freq_hz(), ui_power());
			if (!ui_tx_enabled())
				tx = UI_TX_OFF_MENU;
			else if (!ui_dmr_tx_enabled())
				tx = UI_TX_DMR_OFF;
			else if (!ui_tx_channel_ok())
				tx = UI_TX_BAND;
			else if (!ui_dmr_id())
				tx = UI_TX_NO_ID;
			else if (!rf || !dmr_hw_active())
				tx = UI_TX_NO_RF;
			else if (!dac)
				tx = UI_TX_NO_CAL;
			else if (!codec_enc_ready() && !(codec_status() == CODEC_READY && enc_prepare()))
				tx = UI_TX_NO_CODEC;
			else {
				voice_stop();
				if (audio) audio_open(0), audio_tx(1), audio_mic_start(now);
				uint32_t tg = ui_channel_tg() ? ui_channel_tg() : 9u, id = ui_dmr_id();
				uint8_t lc[9] = {0x00, 0x00, 0x00, (uint8_t)(tg >> 16), (uint8_t)(tg >> 8), (uint8_t)tg,
						 (uint8_t)(id >> 16), (uint8_t)(id >> 8), (uint8_t)id};
				rx_hz = ui_freq_hz();
				if (rf_dmr_tx_on(rx_hz, dac)) {
					dmr_hw_tx_start(lc, ui_channel_cc(), now);
					dtx = 1, dtx_ending = 0, dtx_timeout = 0, dtx_n = 0, dtx_f = 0;
					tx = UI_TX_ON;
				} else {
					if (audio) audio_mic_stop(), audio_tx(0);
					tx = UI_TX_NO_RF;
				}
				tx_start = now;
			}
		} else if (ptt && !ptt_prev) {
			uint16_t dac = cal_pa_level(ui_freq_hz(), ui_power()) /* Freifunk: ui_power() = 0 = 0,5 W */;
			if (!ui_tx_enabled())
				tx = UI_TX_OFF_MENU;
			else if (!ui_tx_channel_ok())
				tx = UI_TX_BAND;
			else if (!rf)
				tx = UI_TX_NO_RF;
			else if (!dac)
				tx = UI_TX_NO_CAL;
			else {
				if (audio) audio_open(0);
				sq_open = 0;
				rx_hz = ui_freq_hz();
				rf_mic(ui_mic());
				rf_tx_tone((uint16_t)ui_channel_ctcss());
				if (audio) audio_tx(1);
				tx = rf_tx_on(rx_hz, dac) ? UI_TX_ON : UI_TX_NO_RF;
				if (tx != UI_TX_ON && audio) audio_tx(0);
				tx_start = now;
			}
		} else if (!ptt) {
			tx = UI_TX_IDLE;
		}
		ptt_prev = ptt;
		ui_tx(tx, tx == UI_TX_ON ? UI_TX_LIMIT_S - (now - tx_start) / 1000u : 0);

		if (rf && tx != UI_TX_ON && (ui_freq_hz() != rx_hz || ui_channel_dmr() != rx_dmr)) {
			int dmr_ch = ui_channel_dmr();
			rx_dmr = dmr_ch;
			// Kanalwechsel: Ruf und "zuletzt gehört" gehören zum alten Kanal
			for (unsigned i = 0; i < sizeof dmr_call; i++) ((uint8_t *)&dmr_call)[i] = 0;
			ui_dmr(0);
			rx_hz = ui_freq_hz();
			// Erst Lautsprecher zu, dann umstimmen; die Rauschsperre misst danach neu (kein Rauschen beim Wechsel)
			if (audio) audio_open(0);
			sq_open = 0, sq_below_at = 0;
			rs_fill = 1;
			next_rssi = now + 30; // AT1846S kurz einschwingen lassen
			if (!dmr_ch && dmr_hw_active()) dmr_hw_stop();
			rf_dmr(dmr_ch);
			rf_rx(rx_hz);
			if (audio) audio_route(dmr_ch); // B18: FM analog, DMR aus dem Prozessor (wie Original)
			if (dmr_ch) {
				if (audio) audio_fm(0);
				dmr_hw_start(ui_channel_cc());
				ui_dmr_raw(&dmr_raw);
			} else {
				ui_dmr_raw(0);
				if (audio) audio_fm(1), audio_volume(ui_volume()); // HR_C7000 im FM-Betrieb, 0x44 wieder auf die Lautstärke
			}
			ui_cal(cal_ok(), cal_pa_low(rx_hz));
		}
		// ── DMR: Basisband abfragen, LC an die Anzeige ──
		if (dmr_hw_active()) {
			int ev = dmr_hw_poll(&dmr_raw, now);
			if (ev & DMR_HW_LC) {
				dmr_lc(&dmr_call, dmr_raw.lc, now);
				ui_dmr(&dmr_call);
			}
			if ((ev & DMR_HW_END) && dmr_call.active) {
				dmr_call_end(&dmr_call, now);
				ui_dmr(&dmr_call);
			} else if (dmr_call.active && !dmr_hw_in_call() && now - dmr_call.last_ms > 1000) {
				dmr_call_end(&dmr_call, now);
				ui_dmr(&dmr_call);
			}
			// Sprache: solange auf einem Schlitz ein Ruf mit Sprache läuft (auch ohne gelesene LC), Codec aus der
			// Spenderfirmware dekodiert, über den Wiedergabepuffer
			int want = dmr_hw_in_call() && tx != UI_TX_ON;
			if (audio && want && !voice_active()) voice_start();
			if (voice_active() && !want) voice_stop();
			voice_poll(now);
			voice_stats(&dmr_raw.v_bursts, &dmr_raw.v_frames, &dmr_raw.v_err);
		} else if (voice_active()) {
			voice_stop();
		}
		if (rf && tx != UI_TX_ON && (int32_t)(now - next_rssi) >= 0 && dmr_hw_active()) {
			next_rssi = now + 50; // DMR: nur S-Meter, Lautsprecher bleibt zu
			st.rssi_reg = rf_rssi_reg();
			st.rssi_raw = st.rssi_reg < 0 ? -1 : (st.rssi_reg >> 8) & 0xFF;
			ui_rssi(st.rssi_raw < 0 ? -999 : st.rssi_raw - RF_RSSI_OFFSET);
		}
		if (rf && tx != UI_TX_ON && (int32_t)(now - next_rssi) >= 0) {
			next_rssi = now + 50; // S-Meter 20-mal je Sekunde
			st.rssi_reg = rf_rssi_reg();
			st.rssi_raw = st.rssi_reg < 0 ? -1 : (st.rssi_reg >> 8) & 0xFF;
			ui_rssi(st.rssi_raw < 0 ? -999 : st.rssi_raw - RF_RSSI_OFFSET);
			rs[rsi++ & 3] = st.rssi_raw < 0 ? 0 : st.rssi_raw;
			if (rs_fill) rs_fill = 0, rs[0] = rs[1] = rs[2] = rs[3] = rs[(rsi - 1) & 3]; // nach Kanalwechsel neu
			int avg = (rs[0] + rs[1] + rs[2] + rs[3]) / 4, sq = ui_squelch();
			int thr = sq_open_raw(rx_hz, sq);
			if (thr != sq_thr_set) rf_sq_threshold(sq_thr_set = thr);
			st.sq_thr = sq ? thr : 0;
			if (!sq || avg >= thr) {
				sq_open = 1, sq_below_at = 0;
			} else if (avg >= thr - 2) {
				sq_below_at = 0;
			} else if (sq_open) {
				if (!sq_below_at) sq_below_at = now;
				if (now - sq_below_at >= 150) sq_open = 0;
			}
			if (audio) audio_open(sq_open);
			ui_squelch_open(sq_open);
		}
		// ── Senden: Mikrofonpegel statt S-Meter, 20-mal je Sekunde ──
		if (rf && tx == UI_TX_ON && (int32_t)(now - next_rssi) >= 0) {
			next_rssi = now + 50;
			ui_mic_level(rf_mic_level_raw());
		}
		// ── Akku einmal je Sekunde (nicht beim Senden: dort bricht die Spannung kurz ein) ──
		if ((int32_t)(now - next_bat) >= 0 && tx != UI_TX_ON) {
			next_bat = now + 1000;
			ui_battery(adc_read(ADC_CH_BAT), charger_on());
			st.rf44 = rf ? rf_read(0x44) : -1;
			st.route = audio ? audio_route_analog() : 0;
		}
		if (lcd && (int32_t)(now - next_draw) >= 0) {
			next_draw = now + 25; // bis 40 Bilder je Sekunde, gesendet werden nur geänderte Seiten
			st.clock_action = clock_action;
			st.timer = time_from_timer();
			st.usb = usb_configured();
			st.faults = fw_faults;
			st.rf = rf;
			st.rf_id = rf_id();
			ui_draw(&st, now);
			lcd_flush();
		}
		if (codec_test_at && (int32_t)(now - codec_test_at) >= 0) {
			codec_test_at = 0;
			struct codec_auth a;
			codec_auth_run(&a);
			struct ui_codec r = {(int)codec_status(), a.runs, {a.ret[0], a.ret[1], a.ret[2]}, a.ms, a.chip_ack, a.flag,
					     a.key, codec_slot_addr(), *(const volatile uint32_t *)(uintptr_t)codec_slot_addr(),
					     -1, 0, 0, 0, 0, 0, 0, 0};
			const struct codec_diag *dg = codec_diag();
			r.reason = dg->reason, r.blocks = dg->blocks, r.first_bad = dg->first_bad, r.bad = dg->bad;
			r.code_crc = dg->code_crc;
			// Decoder probeweise: Stille-Rahmen (DMR-AMBE, 9 Byte) zehnmal dekodieren, Zeit und Spitzenwert zeigen
			if (!voice_active() && codec_dec_init()) {
				static const uint8_t sil[9] = {0xB9, 0xE8, 0x81, 0x52, 0x61, 0x73, 0x00, 0x2A, 0x6B};
				int16_t out[160];
				uint32_t t0 = millis();
				int e = 0, peak = 0;
				for (int k = 0; k < 10; k++) {
					e = codec_dec_frame(sil, k % 3, out);
					for (int i = 0; i < 160; i++) {
						int v = out[i] < 0 ? -out[i] : out[i];
						if (v > peak) peak = v;
					}
				}
				time_poll();
				r.dec_err = e, r.dec_ms10 = millis() - t0, r.dec_peak = peak;
			}
			ui_codec_result(&r);
		}
		// ── Menü › Audio-Test: Schalter anwenden, Ton nachfüllen; danach Normalzustand ──
		{
			static int at_prev = -1;
			int at = ui_audio_test();
			if (audio && at != at_prev) {
				if (at >= 0) {
					audio_test((unsigned)at);
					if (at & AT_TONE) audio_buf_start(now); // Takt-Test über den Wiedergabepuffer
				} else {
					audio_test(0);
					audio_open(sq_open);
				}
				at_prev = at;
			}
			// TON TAKT A0: 440 Hz laufend nachgefüllt (passt nicht glatt in 80 Samples: klingt nur sauber, wenn das
			// Nachfüllen im Takt der Hardware klappt; sonst knackt es)
			if (audio && at >= 0 && (at & AT_TONE) && audio_buf_due(now)) {
				static uint32_t ph;
				int16_t b[80];
				for (int i = 0; i < 80; i++, ph += 440u * 65536u / 8000u) {
					uint32_t q = (ph >> 14) & 3u, f = ph & 0x3FFFu;
					int v = q == 0 ? (int)f : q == 1 ? 0x4000 - (int)f : q == 2 ? -(int)f : (int)f - 0x4000;
					b[i] = (int16_t)(v / 3);
				}
				audio_buf_write(b);
			}
			ui_audio_mode(audio_buf_mode());
		}
		// ── LED: grün Empfang, rot Senden, gelb blitzt bei unbestätigtem Hinweis (Daniel, 08.12.) ──
		{
			int lt = ui_led_test();
			if (lt >= 0) {
				int alt = (now / 5) & 1; // "wechselnd": für eine gegensinnig geschaltete Zweifarben-LED
				led_raw(lt == 1 || lt == 3 || (lt == 4 && alt), lt == 2 || lt == 3 || (lt == 4 && !alt));
			} else if (tx == UI_TX_ON) {
				led_set(0, 1);
			} else if (dmr_hw_active() ? dmr_call.active : (rf && sq_open)) {
				led_set(1, 0);
			} else if (ui_hint() && now % 1000u < 80u) {
				led_set(1, 1);
			} else if (ui_charging() && ui_battery_percent() >= 0) {
				// Laden: LED zeigt den Ladestand (Daniel, 08.12.): bis 33 % rot, bis 89 % gelb, ab 90 % grün
				int pc = ui_battery_percent();
				led_set(pc >= 34, pc < 90);
			} else {
				led_set(0, 0);
			}
		}
		wdt_feed();
	}
}
