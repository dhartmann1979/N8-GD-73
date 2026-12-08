// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
//
// ADC des HR_C7000 (0x140D0000) und Ladeerkennung (C18), wie in der Originalfirmware nachgesehen
// (docs/originalfirmware-analyse.md "Akku und Laden"). Eigene Umsetzung.
#pragma once

#define ADC_CH_BAT 2

void adc_init(void);
int adc_read(int ch); // 10 Bit, -1 bei Zeitüberschreitung
int charger_on(void); // 1 = Ladegerät steckt (C18 = 1)
