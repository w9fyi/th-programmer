# th-programmer

**VoiceOver-first programmer for the Kenwood TH-D75 and TH-D74 handhelds and the TM-D750 mobile, with live control of the handhelds.**

The factory programming software for the TH-D75 and TH-D74 is Windows-only and is not usable with a screen reader. `th-programmer` is a native macOS app that does the same job — and a few jobs the factory tool does not — while being fully accessible from the first launch.

## What it does

- **Memory channels:** read, edit and write the channels of all three radios, over USB or Bluetooth
- **Settings menus:** change every settings menu of the TH-D75 and TM-D750 from the Mac
- **Lists:** edit the repeaters, hotspots and callsigns of the TH-D75 and TM-D750, and the TH-D75's FM stations
- **Live control:** drive a TH-D75 or TH-D74 in real time
- **D-STAR reflectors and QuadNet groups:** talk through a TH-D75 or TM-D750 in Terminal Mode, or through the Mac with no radio
- **APRS messages and Wi-Fi networks:** both for the TM-D750
- **Files:** save, open and share a radio's channels and settings, and keep them as backups
- **VoiceOver first:** every control is reachable, labeled, and operable without a mouse or a working pair of eyes

## Supported radios

- **Kenwood TH-D75A and TH-D75E**
- **Kenwood TM-D750A and TM-D750E**, with firmware 1.03
- **Kenwood TH-D74A and TH-D74E:** channels, live control and APRS settings. Version 0.3.0 has not been tested on a TH-D74.

The [user manual](docs/UserManual.md) explains what works with each radio. The [menu map](docs/MenuMap.md) lists every menu and how it was checked.

## Install

Download TH-Programmer.zip from the [latest release](https://github.com/w9fyi/th-programmer/releases/latest). You need macOS 14 (Sonoma) or later. The app is not signed by an Apple-registered developer, so macOS blocks it the first time. To open it, go to System Settings, then Privacy & Security, and press Open Anyway.

## Status

Active development. The terminal-mode protocol is reverse-engineered against the radio itself and validated against the factory software's wire traffic. If you have one of these radios and you have hit accessibility walls trying to program it on macOS, please open an issue — that feedback directly shapes the roadmap.

## Why it exists

Kenwood ships excellent radios and inaccessible software. The TH-D75 in particular is a genuinely interesting handheld — APRS, D-STAR, dual receive, GPS — and almost none of the configuration is reachable from the front panel without significant patience. The official PC programming software runs only on Windows and the visual layout makes it effectively unusable with NVDA or JAWS for some operations. macOS users had nothing.

This project is the "macOS users had nothing" fix.

## Author

Justin Mann — **AI5OS**, Austin, Texas. Blind macOS developer building accessible amateur radio software.
Profile: [github.com/w9fyi](https://github.com/w9fyi) · Email: w9fyi@me.com

## License

TH-Programmer is free software under the [GNU General Public License, version 3](LICENSE). Versions up to 0.3.0 were released under the Apache License 2.0.

Received D-STAR voice is decoded with [mbelib-neo](Sources/mbelib/README.md), which has licenses of its own.
