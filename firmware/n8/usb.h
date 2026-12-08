// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
#pragma once
#include <stdint.h>

void usb_init(void);
void usb_poll(void);
void usb_task(void); // abfragen und Befehle beantworten, aus der Hauptschleife
int usb_configured(void);

// Ausnahmen (main.c), INFO meldet sie
extern volatile uint32_t fw_faults, fw_fault_vec, fw_fault_pc, fw_fault_stage;
