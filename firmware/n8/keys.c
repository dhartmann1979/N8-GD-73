// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
#include "keys.h"

static uint32_t stable, candidate, candidate_since;
static uint32_t down_since[K_COUNT], next_repeat[K_COUNT];
static uint8_t long_sent[K_COUNT];

#define QSIZE 16
static uint8_t q_key[QSIZE], q_ev[QSIZE];
static uint32_t q_head, q_tail;

static void push(enum key k, enum key_event e) {
	if (q_head - q_tail >= QSIZE) return;
	q_key[q_head % QSIZE] = (uint8_t)k;
	q_ev[q_head % QSIZE] = (uint8_t)e;
	q_head++;
}

static int repeats(enum key k) { return k == K_UP || k == K_DOWN || k == K_VOLUP || k == K_VOLDN; }

void keys_feed(uint32_t raw, uint32_t now) {
	if (raw != candidate) {
		candidate = raw;
		candidate_since = now;
	}
	if (candidate != stable && now - candidate_since >= KEY_DEBOUNCE_MS) {
		uint32_t changed = candidate ^ stable;
		for (int k = 0; k < K_COUNT; k++) {
			if (!(changed & (1u << k))) continue;
			if (candidate & (1u << k)) {
				down_since[k] = now;
				long_sent[k] = 0;
				next_repeat[k] = now + KEY_LONG_MS;
				push((enum key)k, KE_PRESS);
			} else {
				push((enum key)k, KE_RELEASE);
			}
		}
		stable = candidate;
	}
	for (int k = 0; k < K_COUNT; k++) {
		if (!(stable & (1u << k))) continue;
		if (!long_sent[k] && now - down_since[k] >= KEY_LONG_MS) {
			long_sent[k] = 1;
			push((enum key)k, KE_LONG);
		}
		if (repeats((enum key)k) && (int32_t)(now - next_repeat[k]) >= 0) {
			next_repeat[k] = now + KEY_REPEAT_MS;
			push((enum key)k, KE_REPEAT);
		}
	}
}

int keys_next(enum key *k, enum key_event *e) {
	if (q_tail == q_head) return 0;
	*k = (enum key)q_key[q_tail % QSIZE];
	*e = (enum key_event)q_ev[q_tail % QSIZE];
	q_tail++;
	return 1;
}

uint32_t keys_state(void) { return stable; }

uint32_t keys_held_ms(enum key k, uint32_t now) { return (stable & (1u << k)) ? now - down_since[k] : 0; }

const char *key_name(enum key k) {
	static const char *const n[K_COUNT] = {"PTT", "SEITE", "LAUTER", "LEISER", "EIN/AUS",
					       "MENU", "\x04", "ESC", "P1", "\x05", "P2"};
	return (unsigned)k < K_COUNT ? n[k] : "?";
}
