# TH-Programmer User Manual

## Overview

TH-Programmer is a macOS application for programming and controlling the Kenwood TH-D75A/E (and TH-D74A/E) handheld transceivers. It provides full memory channel management, live real-time radio control, D-STAR reflector connectivity, and APRS configuration — all designed with VoiceOver accessibility as a first-class priority.

### System Requirements

- macOS 14 (Sonoma) or later
- Kenwood TH-D75A/E or TH-D74A/E
- USB-C cable (for clone mode and live control) or Bluetooth pairing
- Unsigned app — right-click and choose Open on first launch to bypass Gatekeeper

### Connecting Your Radio

TH-Programmer supports two connection methods:

**USB (recommended):**
1. Connect the TH-D75 to your Mac via USB-C cable.
2. The app will auto-detect the radio and show a banner: "TH-D75 detected."
3. Click "Select Port" in the banner, or choose the port manually from the port picker.
4. The port appears as `/dev/cu.usbmodemXXXXXXX`.

**Bluetooth:**
1. On the radio, go to Menu 930 and turn Bluetooth ON.
2. Pair the radio with your Mac via System Settings, Bluetooth.
3. In TH-Programmer, the Bluetooth port appears as `/dev/cu.TH-D75`.
4. Note: Bluetooth is currently supported for live CAT control. Clone mode (download/upload) requires USB.

---

## Main Window

The main window has seven tabs across the top, a toolbar, and a status bar at the bottom.

### Toolbar Buttons

- **Find Repeaters** — Search RepeaterBook for local repeaters and import them into empty channels.
- **Download** — Download all memory channels and settings from the radio (clone mode). Takes about 40 seconds.
- **Upload** — Upload modified channels and settings back to the radio. Takes about 40 seconds.
- **Live** — Connect live CAT control for real-time tuning, PTT, and settings changes without entering clone mode.

### Status Bar

The bottom of the window shows current status: connection state, progress during download/upload, and confirmation messages after actions.

### Radio Detection Banner

When you plug in a TH-D75 via USB, a banner appears automatically. Click "Select Port" to use that radio, or dismiss the banner with the X button.

---

## Tab 1: Memories

The Memories tab shows all 1000 memory channels (0–999) in a scrollable list.

### Viewing Channels

Each row shows the channel number, name, frequency, mode, and tone settings. Empty channels are shown but can be filtered out.

- Use the **Group** picker to filter by memory group (0–29).
- Use the **Filter** to show All, Used, or Empty channels.
- Click a channel to select it.

### Editing a Channel

Double-click a channel or select it and press Return to open the editor. The editor has these sections:

**Basic Settings:**
- Frequency (MHz) — type the frequency and it converts automatically
- Mode — FM, DV, AM, LSB, USB, CW, NFM, DR, WFM
- Duplex — Simplex, +Offset, -Offset, Split
- Offset (kHz) — repeater offset
- Tuning Step — 5 kHz through 100 kHz

**Tone/Squelch:**
- Tone Mode — None, Tone, CTCSS, DCS, Cross
- TX Tone and RX Tone frequency
- DCS code

**D-STAR (shown in DV/DR modes):**
- UR Call — destination callsign (CQCQCQ for simplex)
- RPT1 — access repeater callsign
- RPT2 — gateway repeater callsign
- DV Code

**Advanced:**
- Skip/Lockout — exclude from scan
- Group assignment (0–29)
- Channel name (up to 16 characters)

When you save a channel edit and live control is connected, the change is written to the radio immediately via the ME/MN commands.

---

## Tab 2: Call Channels

Shows the VHF, UHF, and 220 MHz call channels. These are special quick-access channels with some fields locked (mode cannot be changed on digital call channels).

---

## Tab 3: Scan Edges

Displays scan edge memory channels used for programmed scan ranges.

---

## Tab 4: Weather

Shows the 10 weather channels (WX1–WX10). These have fixed frequencies and most fields are read-only.

---

## Tab 5: DR Repeaters

Displays D-STAR DR (Digital Repeater) mode repeater entries for use with MMDVM hotspots and D-STAR repeaters.

---

## Tab 6: Hotspots

Hotspot discovery and management for MMDVM-compatible hotspots. Shows detected hotspots and allows connection.

---

## Tab 7: Reflector

The Reflector tab connects you to D-STAR reflectors and QuadNet groups over the internet. You can talk on a Kenwood radio that has a Terminal Mode, such as the TH-D75 or TM-D750, or on the Mac by itself.

### Your Callsign

Enter your callsign once, in the My Station tab of TH-Programmer's Settings (Command-comma). It is saved as you type and used for every connection. It must match the callsign in Menu 651 on the radio, but leave out any extra letter the radio has at the end. It must also be [registered for D-STAR](https://regist.dstargateway.org).

### Choosing a Mode

Choose the mode at the top of the Reflector tab:

- **Terminal Mode:** You talk and listen on the radio. The Mac passes the audio between the radio and the internet.
- **Mac Audio:** You talk and listen on the Mac, and no radio is needed. Audio quality is lower than on a radio.

You can only change the mode while you are disconnected.

### Setting Up the Radio

This is only needed for Terminal Mode. The app never changes the radio's mode, so you do this on the radio:

1. Pair the radio with your Mac by Bluetooth.
2. On a TM-D750, set Menu 650 to Terminal Mode, Menu 670 to Reflector TERM Mode, and Menu 986 to Bluetooth. Terminal Mode works on the A band only.
3. On a TH-D75, set Menu 650 to Reflector TERM Mode, and Menu 985 to Bluetooth.
4. On either radio, enter your callsign in Menu 651. This is separate from the callsign used for normal D-STAR.
5. Set TO to Use Reflector, which sends CQCQCQ.

The radio stays in Terminal Mode until you change Menu 650 back.

### Connecting the Radio

Connecting to a reflector or group also connects the radio, so you can usually skip this step. To connect only the radio, press Shift-Command-K, or choose Connect Radio on the Reflector tab.

The app looks for a radio by itself and tells you when it is ready. If it finds more than one, it asks "Which Radio?" Press a number to choose one, or press Return for the one named in the message, normally the one you used last.

### Connecting to a Reflector

The quickest way:

1. Press Command-K.
2. Type the reflector and its module, such as REF030 C. REF, XRF, DCS and XLX reflectors work.
3. Press Return, and wait until you hear "Connected to" and the reflector's name.

You can also choose the type, number and module on the Reflector tab and press Connect, or press Command-B to search the Reflector Directory. If you are already connected somewhere else, the app disconnects from it first.

### Talking and Listening

In Terminal Mode:

1. Listen first, to be sure nobody is talking.
2. Press PTT on the radio, wait a second, and speak.
3. Release PTT when you finish. Replies come from the radio's speaker.

In Mac Audio, choose a microphone and speaker on the Reflector tab. Press Space to start talking, and press it again to stop.

The Heard Stations section lists the stations you have heard, with the time of each.

### Using TO on the Radio

In Terminal Mode, the app also acts on what the radio has in TO. Set TO, then press PTT briefly:

- **CQCQCQ:** Talk to everyone on the reflector or group. This is what Use Reflector sends.
- **A reflector, module, and the letter L**, such as REF030CL: Connect to that reflector.
- **Seven spaces and the letter U:** Disconnect.
- **Seven spaces and the letter I:** Hear which reflector you are connected to.
- **Seven spaces and the letter E:** Test your audio. Speak while you hold PTT, and the app plays it back to the radio.
- **A QuadNet group's callsign:** Join that group.

Calling one particular station by putting its callsign in TO is not supported. On a reflector, everyone still hears you.

### Favorites

1. Press Command-F, or choose Add Favorite on the Reflector tab.
2. Check the reflector and module. The app fills in the one you used last.
3. Type a name if you want one, and press Return.

Favorites are listed on the Reflector tab and in the Reflector menu. Command-1 to Command-9 connect to the first nine. QuadNet groups cannot be saved as favorites.

### Reflector Directory

Press Command-B to search a list of D-STAR reflectors by name or number. Choose a reflector and a module to connect.

### QuadNet Groups

QuadNet is a D-STAR network with its own talk groups. Everyone who joins a group hears everyone else in it. Some groups are also linked to reflectors.

When you join, your callsign and internet address can be seen on QuadNet. The group, and any reflector it is linked to, hears you when you transmit.

#### Joining a Group

Set up the radio first, as described in Setting Up the Radio. Then:

1. Press Command-K.
2. Type the group's name, such as DSTAR1, and press Return. The app finds the radio by itself. If it finds several, it asks which one to use.
3. Wait about ten seconds, until you hear "Joined" and the group's name.

You can also join from the QuadNet Groups section of the Reflector tab, or from Join QuadNet Group in the Reflector menu. If you are already connected to a reflector or another group, the app leaves it first.

To join from the radio, connect the radio to the app, put the group's callsign in TO, and press PTT briefly. That first transmission only joins the group, so nobody hears it.

#### Talking and Leaving

- **Talk:** Listen first, then press PTT, wait a second, and speak.
- **Leave:** Press Command-D. The radio stays connected to the app.
- **Time limit:** A group drops you if you do not transmit for 5 hours, or 10 hours for QK4NWS and CTDSTR C. The app then says so and disconnects.

#### Available Groups

- **DSTAR1:** QuadNet Array, the main group
- **QNET20 C:** QuadNet Tech Chat
- **PISTAR:** Pi-Star Multi-Link
- **HTSPOT:** Hot-Spot Talk Group
- **QK4NWS:** K4NWS Alabama
- **CTDSTR C:** Connecticut
- **DELINK:** Delaware
- **NYCQNS T:** New York City and Metro Area

To see who has joined and which reflectors the groups are linked to, open [QuadNet's list of groups and members](https://openquad.net/starnet.php).

#### If a Group Does Not Work

- **"Did not answer":** Try again. If it keeps happening, forward UDP port 40000 to your Mac in your router.
- **"QuadNet has no server for" the group:** The group is not running right now. Try another one.
- **"Not sent. No reflector or group is connected":** Join the group again, and wait for "Joined" before you transmit.
- **"Not sent. TO on the radio is" something else:** Set TO to Use Reflector.
- **"Not sent. The radio's callsign is" different:** Make the callsign in Settings match the one in Menu 651 on the radio.
- **You joined, but nobody answers:** The group may be quiet. Check that you are on [QuadNet's list of groups and members](https://openquad.net/starnet.php).

### Disconnecting

- **Reflector or group:** Press Command-D. The radio stays connected to the app.
- **Radio:** Press Shift-Command-K. This also disconnects the reflector or group. To use the radio normally again, change Menu 650 on the radio.

### Reflector Keyboard Shortcuts

- **Command-K:** Connect to a reflector or group
- **Command-D:** Disconnect from the reflector, or leave the group
- **Shift-Command-K:** Connect or disconnect the radio
- **Command-B:** Browse reflectors
- **Command-F:** Add a favorite
- **Command-1 to Command-9:** Connect to a favorite

### Connection Log

The Connection Log on the Reflector tab shows each step of the current connection. It appears once you have connected to something, and it helps when you need to find out why a connection failed.

### Troubleshooting Reflector Connections

**No radio is found, or the radio does not answer:**
- Check that the radio is on, nearby, and paired with your Mac.
- Check the menus listed in Setting Up the Radio.
- Stop Live Control and any download, because they use the same radio.
- Turn the radio's Bluetooth off and on again, then try once more.

**The reflector does not connect:**
- The reflector may be offline, or the module may not exist. Try another one.
- For REF reflectors, check that your callsign is [registered for D-STAR](https://regist.dstargateway.org).

**You are connected, but nobody hears you:**
- Check that TO on the radio is set to Use Reflector.
- Check that Menu 651 on the radio and Settings have the same callsign, and that it is registered for D-STAR.
- Look for your callsign on the reflector's own web page, if it has one, after you transmit.

**You hear "Not sent. No reflector or group is connected":**
- Connect first, and wait until you hear "Connected" or "Joined" before you transmit.

**Received audio is choppy:**
- This usually comes from the internet connection. Try a wired connection, or move closer to your Wi-Fi router.

---

## Live Control

Live Control provides real-time radio control via CAT commands over USB. No clone mode download is needed — changes take effect instantly on the radio.

### Connecting

Click the **Live** button in the toolbar. The app opens a 9600 baud CAT session, identifies the radio, and begins polling the VFO state every 500 ms.

### Frequency Display

The top of the Live Control panel shows:
- Current frequency in MHz (large monospaced text)
- VFO indicator (A or B)
- Current mode (FM, DV, AM, LSB, USB, CW, etc.)
- S-meter readings for both bands (updated in real-time)

### Tuning

- **Direct entry:** Type a frequency in MHz in the text field and click Tune or press Return.
- **Step buttons:** Click the up/down arrows to step by one tuning step.
- **Tuning Step picker:** Change the step size (5 kHz through 100 kHz).

### VFO and Mode

- **VFO:** Switch between VFO A and VFO B.
- **Mode:** Pick from FM, DV, AM, LSB, USB, CW, NFM, DR, WFM. Note: some modes are only available on certain bands (e.g., LSB/USB below 174 MHz).
- **VFO/MR:** Switch between VFO mode, Memory mode, and Call mode.

### Radio Settings

The Radio Settings group provides live control of:

- **AF Gain** — Audio volume (0–200)
- **Backlight** — Manual, On, Auto, or Auto DC-in
- **Bar Antenna** — External or Internal
- **Power Save** — Displayed as read-only (not writable via CAT)
- **Dual Band** — Toggle between dual and single band display
- **VOX** — Toggle voice-operated transmit on/off
- **VOX Gain** — Sensitivity (0–9)
- **VOX Delay** — Hang time (250 ms to 3000 ms)
- **Attenuator A/B** — Toggle per-band receive attenuator

### TX Power

Set transmit power for each band independently:
- High, Medium, Low, or EL (Extra Low)

### Radio Info

Once connected, the app fetches and displays:
- Callsign (editable — type and press Return or click Set)
- Firmware version
- Serial number and model variant
- GPS clock (UTC, synced from radio's GPS)
- GPS fix status and position coordinates
- Speed (when moving)

### APRS

- **Send Beacon** — Trigger a single APRS position beacon. The radio's TNC must be on.

### D-STAR Reflector (DV/DR modes only)

When the radio is in DV or DR mode, a reflector terminal section appears:
- Select type (REF, XRF, DCS), number, and module
- Connect, Disconnect, or query Info
- Status updates shown in real-time

### Disconnecting

Click **Disconnect** to end the live session, or **Done** to close the panel and keep the connection running in the background (the toolbar will show the current frequency).

---

## APRS Settings

Access APRS settings from the window menu or the APRS tab. This view has two modes:

### Live Radio Control (when connected)

When the radio is connected via live CAT, three settings can be changed in real-time:

- **TNC Mode** — Off or APRS (turns the packet TNC on/off)
- **Beacon Mode** — Manual, PTT, Auto, or SmartBeaconing
- **Position Source** — GPS or one of 5 stored positions
- **Send Beacon** — Trigger an immediate APRS beacon

### Clone Mode Settings (when memory image is loaded)

The full APRS configuration is available when a memory image is loaded (via download or file open):

- **My Station:** Callsign, SSID, position comment, symbol
- **Beacon:** Mode, interval, decay algorithm, proportional pathing, speed/altitude inclusion
- **SmartBeaconing:** Low/high speed thresholds, slow/fast rates, turn angle/slope/time
- **Path:** Digipeater path type, WIDE1-1, total hops
- **Status Texts:** Up to 5 status messages with individual TX rates
- **Data:** Band, speed (1200/9600), TX delay, DCD sense

Click **Save** to write changes to the memory image. Upload to the radio to apply.

---

## Radio Settings

Access from the window menu. Edit radio-wide settings stored in the clone blob:

- **Radio:** Beat shift, TX inhibit, time-out timer, mic sensitivity, WX alert, auto repeater shift
- **Filters:** SSB high cut, CW width, AM high cut
- **Scan:** Resume mode, time/carrier restart, priority scan
- **VOX:** Enable, gain, delay
- **DTMF:** Encode speed, hold, pause
- **CW:** Pitch, reverse
- **Display:** Backlight, brightness, meter type, background color, single band display
- **Audio:** Balance, beep, beep volume, voice guidance, USB audio
- **Power:** Battery saver, auto power off
- **Bluetooth:** Enable, auto connect
- **PF Keys:** PF1, PF2, mic PF1/PF2/PF3 assignments
- **Lock:** DTMF lock, mic lock, volume lock
- **Units:** Speed, altitude, temperature, lat/long format, grid square

Click **Save** to write changes to the memory image. Upload to the radio to apply.

---

## D-STAR Settings

Edit D-STAR configuration stored in the clone blob:

- **My Station:** Callsign (8 chars) + suffix (4 chars)
- **TX Messages:** Up to 5 messages (20 chars each)
- **Repeater Routing:** A-band and B-band UR/RPT1/RPT2 calls
- **DV Options:** Direct reply, auto reply timing, data TX end timing, EMR volume, RX AFC, FM auto detect
- **Digital Squelch:** Off, code squelch, or callsign squelch
- **GPS Data TX:** GPS info in frame, NMEA sentence, auto TX interval
- **RX Notification:** Break-in display, size, hold time, callsign announce, standby beep

---

## RepeaterBook Search

Click **Find Repeaters** in the toolbar to search the RepeaterBook database.

1. Select a state (required).
2. Optionally filter by county and/or band.
3. Click Search.
4. Results show callsign, frequency, offset, tone, and location.
5. Select repeaters and click Import to fill them into empty memory channels.

---

## File Operations

### Save/Open Files

- **File, Save** — Save the current memory image to a .d75 file.
- **File, Open** — Load a .d75 or .d74 file from disk.
- Files use the standard Kenwood format (256-byte header + raw blob) and are compatible with the official Kenwood MCP-D75 software.

### Download/Upload

- **Download** reads the entire memory from the radio via clone mode (USB only, ~40 seconds).
- **Upload** writes the entire memory back to the radio. The radio reboots after upload.
- Progress is shown in the status bar with percentage updates.

---

## VoiceOver Accessibility

TH-Programmer is designed VoiceOver-first. Every control has a descriptive accessibility label and hint.

### Key VoiceOver Features

- **Frequency announcements:** The live control panel announces frequency changes.
- **Status announcements:** Download/upload progress, connection state, and errors are announced as live region updates.
- **Channel editing:** All form fields have labels describing the setting and its current value.
- **S-meter:** Signal strength readings update frequently and are marked as live content.
- **Reflector status:** Link/unlink confirmations are announced.
- **Detection banner:** Radio connection via USB or Bluetooth is announced when detected.

### Keyboard Navigation

- Tab through all controls in the live panel.
- Return submits frequency entry and callsign changes.
- Escape closes sheet panels.
- Standard macOS keyboard shortcuts work throughout (Command-S to save, etc.).

---

## Troubleshooting

### Radio not detected

- Ensure the USB-C cable is a data cable (not charge-only).
- Try a different USB port on your Mac.
- On the radio: Menu 980 (USB Function) must be set to "COM+AF/IF Output" (not Mass Storage).
- After clone mode, the USB port may drop temporarily. Unplug and replug the cable if needed.

### Clone mode download/upload fails

- Clone mode requires USB — Bluetooth is not supported for clone operations.
- Make sure no other app (CHIRP, MCP-D75, etc.) has the serial port open.
- If the radio beeps and the download stalls, power-cycle the radio and try again.

### Live control: all commands return N

- The radio may be in D-STAR DR mode, which blocks most write commands.
- Switch the radio to FM or VFO mode before connecting live control.
- Check that no key lock is engaged on the radio.

### Live control: no response from radio

- Verify the correct port is selected (USB modem, not Bluetooth or other devices).
- The radio must be powered on and not in clone/programming mode.
- Try disconnecting and reconnecting.

### Bluetooth: port opens but no response

- The `/dev/cu.TH-D75` Bluetooth port opens but does not respond to CAT commands on firmware 1.03.
- This is a known limitation. Use USB for all operations until Bluetooth CAT is resolved.
- Bluetooth TNC/KISS mode may work separately from CAT.

### Settings don't match after upload

- Some settings use inverted encoding: Mic Sensitivity (0=High, 2=Low), Brightness (0=Low, 2=High), Voice Guidance (Auto1 and Auto2 are swapped in the blob).
- AF Gain and D-Star active slot are volatile — they are not stored in the clone blob and reset on power cycle.

---

## Technical Reference

For developers and advanced users, detailed technical documentation is available in the `docs/` folder:

- **TH-D75-CAT-Reference.md** — Complete CAT command specification with all 43 hardware-verified commands, parameter ranges, and constraints.
- **TH-D75-Blob-Offset-Map.md** — Memory blob byte offset map with verification status for every radio setting.

---

## About

TH-Programmer is an open-source project for the amateur radio community.

- Radio: Kenwood TH-D75A/E and TH-D74A/E
- Platform: macOS 14+
- Accessibility: VoiceOver-first design
- Protocol: Reverse-engineered from CHIRP, Hamlib, and the LA3QMA TH-D74 command reference, then hardware-verified against the TH-D75 (firmware 1.03)
