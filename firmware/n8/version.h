// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Die N8schicht
#pragma once
#define FW_VERSION "1.1.0"
#define FW_TEXT "N8-GD-73 Firmware " FW_VERSION
// Versionsfeld in USB-INFO: gleicher Aufbau wie Sonde ab 0.4, deshalb >= 4. 0x0600 = Firmware 0.5, 0x1300 = Firmware 1.0 (fortlaufend; die App zeigt den Text)
#define FW_USB_VERSION 0x1310u
