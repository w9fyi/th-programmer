# TH-Programmer 0.3.0

This is the biggest update so far. TH-Programmer now programs the Kenwood TM-D750 mobile as well as the TH-D75 and TH-D74 handhelds, and it covers every settings menu on the TH-D75 and nearly every one on the TM-D750. Everything is built for VoiceOver first.

## What's New

### TM-D750

- Download, edit and upload channels, call channels and scan ranges, over USB or Bluetooth.
- Change 217 settings menus, and search for one by name or number. Seven more, for the TM-D750A only, are in a newer Kenwood manual and are not in this version: 143 to 146, 313, 948 and 949.
- Manage the saved Wi-Fi networks without spelling out passwords on the radio.
- Send and receive APRS messages in their own window. VoiceOver speaks new messages as they arrive.
- Copy channels from a TH-D75 or TH-D74 file.
- The app saves a backup before each upload, and checks what it wrote.

### TH-D75

- Change all 193 settings menus.
- Edit the lists of repeaters, hotspots, callsigns and FM stations.

### Reflectors and Groups

- Join QuadNet talk groups, such as DSTAR1.
- Terminal Mode now works with the TM-D750 as well as the TH-D75.
- Use your Mac's microphone and speaker with no radio at all. Audio quality is lower that way.

### More Reliable

- Choose between several radios with Shift-Command-K. The app uses that radio for everything.
- If Bluetooth drops during an upload to a handheld, the app reconnects and carries on where it stopped.
- The app checks which radio is connected, and won't write one model's memory to another.

The user manual has been brought up to date and covers all of this.

## Important if You Used Version 0.2.0

Version 0.2.0 stored many TH-D75 settings in the wrong place. Saving a change on the Radio, APRS or D-STAR tab of its Settings window could also change other settings in the file, and in the radio after an upload. Version 0.3.0 fixes this.

- Do not use version 0.2.0 or earlier to change settings.
- If you did, check the settings on your radio after you update. The ones most likely to be affected are Group Link (203), the TX Rate of the status texts (503), and the TX messages (611).

## Before You Update

- **Save a copy of your radio first.** Download from the radio, then choose Save As in the File menu.
- **Turn off Terminal Mode** (Menu 650) before you program a radio.

## What Has Not Been Tried on a Radio

- **TH-D74:** this version has not been tested on one. Its Radio and D-STAR settings are closed in the app, because the radio stores many of them in other places.
- **TH-D75:** writing the priority channel. It works on the TM-D750.
- **TM-D750:** changing the frequency or step of the APRS channel, and the internet addresses in menus 664 and 681. Some other menus have been read from a radio but not changed on one, such as those that affect transmitting.
- **Copying channels from a TH-D75 or TH-D74 file:** the conversion was checked against a real TM-D750, but the menu command itself has not been used with one.
- **Run Protocol Diagnostic:** this older command in the Communication settings has not been tried with this version. If the radio stops answering after it, turn the radio off and on.

The [menu map](https://github.com/w9fyi/th-programmer/blob/main/docs/MenuMap.md) lists how each menu was checked.

## Requirements

- macOS 14 (Sonoma) or later. The app is built for Apple silicon and Intel Macs, but has only been used on Apple silicon.
- A TH-D75, TH-D74 or TM-D750. The TH-D75 and TM-D750 were tested with firmware 1.03, and the TM-D750 needs that version.
- A USB data cable, or Bluetooth
- For reflectors and QuadNet: a callsign registered for D-STAR

## Opening the App the First Time

The app is not signed by an Apple-registered developer, so macOS blocks it at first.

1. Open the app once, and close the warning.
2. Open System Settings, then Privacy & Security.
3. Near the bottom, press Open Anyway, and confirm.

On macOS 14 you can also Control-click the app and choose Open. macOS then asks whether the app may use Bluetooth. Choose Allow if you connect your radio that way.

## Thanks

The public settings map in the [swiftraccoon/kenwood project](https://github.com/swiftraccoon/kenwood) helped to find where the radios keep many of these settings.
