// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
#include "led.h"
#include "board.h"
#include "hw.h"

static int cur = -1;

void led_raw(int b0, int b1) {
	int v = (b0 ? 1 : 0) | (b1 ? 2 : 0);
	if (v == cur) return; // nur bei Änderung schreiben
	cur = v;
	pin_out(GPIO_B, 0, b0);
	pin_out(GPIO_B, 1, b1);
}

void led_init(void) {
	cur = -1;
	led_raw(0, 0);
}

void led_set(int green, int red) {
	int p[2] = {0, 0};
	p[LED_GREEN_PIN] = green;
	p[LED_RED_PIN] = red;
	led_raw(p[0], p[1]);
}
