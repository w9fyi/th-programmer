# TH-Programmer User Manual

## Overview

TH-Programmer is a macOS app for programming and controlling three Kenwood radios: the TH-D75 and TH-D74 handhelds, and the TM-D750 mobile. It edits memory channels, connects to D-STAR reflectors and QuadNet groups, sends and receives APRS messages, and controls the handhelds live. It is designed for VoiceOver first.

### System Requirements

- macOS 14 (Sonoma) or later
- A Kenwood TH-D75A/E, TH-D74A/E or TM-D750A/E. A TM-D750 needs firmware 1.03 for reading or writing channels, hotspots or Wi-Fi.
- A USB data cable, or Bluetooth
- The app is not signed by an Apple-registered developer, so macOS may block it the first time. If so, open System Settings, then Privacy & Security, and press Open Anyway near the bottom. On macOS 14 you can also Control-click the app and choose Open.

macOS asks whether TH-Programmer may use Bluetooth. Choose Allow if you want to connect a radio that way. The app's window may not appear until you answer, and macOS may ask again after an update.

### What Works With Each Radio

**All three radios:**
- Editing memory channels and call channels, and downloading and uploading them
- Reading the list of hotspots

**TH-D75 and TH-D74 only:**
- Live Control
- Scan edges and weather channels
- APRS settings

**TH-D75 only:**
- The FM station list

**TH-D75 and TM-D750 only:**
- Radio and D-STAR settings
- Editing the lists of repeaters, hotspots and callsigns

**TM-D750 only:**
- APRS Messages
- TM-D750 Wi-Fi
- Copying channels from a TH-D75 or TH-D74 file, and adding hotspots from another radio

Reflectors and QuadNet groups work with a TH-D75 or TM-D750 in Terminal Mode, or with no radio at all.

### Connecting Your Radio

**By USB:**
1. Connect the radio to your Mac with a USB data cable.
2. The app shows a banner naming the radio it found, such as "TM-D750 detected."
3. Press Select Port in the banner.

**By Bluetooth:**
1. On the radio, turn on Bluetooth in Menu 930. To pair it, use Pairing Mode in Menu 934.
2. Pair the radio with your Mac in System Settings, Bluetooth.
3. In TH-Programmer's Settings (Command-comma), open the Communication tab, find the radio under Bluetooth, and press Select. If it is not connected yet, press Connect.

**If you have more than one radio:** Press Shift-Command-K, or choose Choose Radio in the Radio menu. Press the number of the radio you want. The app uses that radio for everything: memories, live control, hotspots and Terminal Mode. It remembers your choice, and the Radio menu shows which radio is selected.

You can also choose a USB port or a Bluetooth radio from the Port menu in the Communication tab. USB is faster for downloading and uploading.

The radio must not be in Terminal Mode for anything except reflectors and QuadNet groups.

---

## Main Window

The main window has seven tabs across the top, a toolbar, and a status bar at the bottom.

### Toolbar Buttons

- **Find Repeaters:** Search RepeaterBook for local repeaters and import them into empty channels.
- **Download:** Reads the memory channels and the settings from the radio.
- **Upload:** Writes to the radio. A TH-D75 or TH-D74 gets everything back. A TM-D750 gets only the channels and settings you changed.
- **Live:** Controls a TH-D75 or TH-D74 in real time, without downloading first.

### Status Bar

The bottom of the window shows current status: connection state, progress during download/upload, and confirmation messages after actions.

### Radio Detection Banner

When the app finds a radio, a banner names it. Press Select Port to use that radio, or dismiss the banner.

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

Shows the VHF, UHF, and 220 MHz call channels. These are special quick-access channels with some fields locked (mode cannot be changed on digital call channels, or on any call channel of a TM-D750). On a TM-D750 they are Menu 204. If the app says an older TM-D750 file has no CALL channels, download from the radio again.

---

## Tab 3: Scan Edges

Shows the 50 program scan ranges, and the priority channel. On a TM-D750 it also shows the APRS channel. To change one, press Return on its button. If a TM-D750 file was saved without them, download from the radio again.

- **Program scan ranges:** Each has a lower and an upper limit. Fill in both, on the same band, with the lower one below the upper one. The app warns you when they are the wrong way round. To remove a range, clear both limits.
- **Priority channel:** Press Create to fill it in, or Clear Channel to empty it.
- **APRS channel:** On a TM-D750, the frequency, tuning step and name can be changed.

Upload to send your changes to the radio.

---

## Tab 4: Weather

Shows the ten weather channels. Their frequencies are fixed, so only the names can be changed. Press Return on a channel, or choose the Edit action in VoiceOver, and then upload. The TM-D750 calls them Weather A1 to A10.

---

## Tab 5: Lists

Edits four lists stored in a radio: repeaters, hotspots, callsigns and FM stations. The FM stations work with a TH-D75 only, and the others with a TH-D75 or TM-D750. Choose one at the top of the tab. In each list, press Return or choose the Edit action in VoiceOver to change an entry. Each entry is one line.

### Repeaters

The D-STAR repeaters used in DR mode, Menu 210 on the radio. This list is not part of a normal download.

1. Choose the radio in the Radio menu, and press Read Repeaters. There are about 1,500, so this takes a while.
2. Find a repeater by name, area, callsign or frequency, and edit it.
3. Press Write to TH-D75 or Write to TM-D750.

The app saves a backup, writes only what you changed, and reads it back to check it. If the list was changed on the radio in the meantime, nothing is written.

To add a repeater, press Add and choose its group, such as a country or a part of one. The group cannot be changed later. A new repeater goes to the end of its group. Latitude and longitude are optional. The app cannot add new groups.

To remove a repeater, choose it and press Remove. If the radio uses it in DR mode, first choose another repeater there. The app checks this on a TH-D75.

To replace the whole list, import one from the microSD card with Menu 812 on the radio.

### Hotspots

The hotspots used in DR mode, Menu 230 on the radio. This list works with a TH-D75 or a TM-D750.

1. Choose the radio in the Radio menu, and press Read Hotspots.
2. Press Add, or choose a hotspot and press Edit, Remove, Move Up or Move Down. VoiceOver also has Move Up and Move Down as actions.
3. Press Write to TH-D75 or Write to TM-D750.

The app saves a backup, writes only what you changed, and checks it. If the list was changed on the radio in the meantime, nothing is written. A list holds up to 30 hotspots.

A hotspot that the radio uses in DR mode is a special case. Before you remove it, or change its callsigns or frequency, choose another repeater or hotspot in DR mode on the radio. The app checks this on a TH-D75. The lockout, shift, offset, position and time zone of a hotspot are set on the radio.

To copy hotspots to a TM-D750:

1. Read them from the radio that has them.
2. Choose the TM-D750 in the Radio menu, and press Add to TM-D750.

Hotspots already on the TM-D750 are kept, and duplicates are skipped. The TM-D750 restarts after each read or write.

### Callsigns

Callsigns to call and commands to send, Menu 220 on the radio. You can add, edit and remove entries here.

- **TH-D75:** The list is part of a normal download. Edit it, then upload as usual.
- **TM-D750:** Choose the radio in the Radio menu, and press Read Callsigns. Edit the list, then press Write to TM-D750.

The list holds up to 300. Spaces in a callsign count: a command such as Unlink is seven spaces and then the letter U.

### FM Stations

The ten FM broadcast stations, Menu 710 on the radio. Press Read FM Stations, edit a channel, and press Write to TH-D75. To clear a channel, empty its frequency. The radio shows Menu 710 only while FM radio mode, Menu 700, is on.

---

## Tab 6: Reflector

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

Connecting to a reflector or group also connects the radio, so you can usually skip this step. To connect only the radio, press Option-Command-K, or choose Connect Radio on the Reflector tab.

The app uses the radio you chose in the Radio menu and tells you when it is ready. To use another one, press Shift-Command-K. If you have never chosen a radio and the app finds more than one, it asks "Which Radio?" and remembers your answer.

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

In Mac Audio, choose a microphone and speaker on the Reflector tab. Press Space to start talking, and press it again to stop. The app brings loud and soft stations to about the same loudness. It plays them about a fifth of a second late, so that short delays on the internet do not leave gaps.

The Heard Stations section lists the stations you have heard, with the time of each and the message it sent with its voice, if any.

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
- **Radio:** Press Option-Command-K. This also disconnects the reflector or group. To use the radio normally again, change Menu 650 on the radio.

### Reflector Keyboard Shortcuts

- **Command-K:** Connect to a reflector or group
- **Command-D:** Disconnect from the reflector, or leave the group
- **Shift-Command-K:** Choose the radio
- **Option-Command-K:** Connect or disconnect the radio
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

## APRS Messages

The APRS Messages window sends and receives APRS text messages through a TM-D750. Open it from the Radio menu, or press Shift-Command-M.

### Before You Start

1. Connect the TM-D750 by USB cable or Bluetooth.
2. Enter your APRS callsign in Menu 500 on the radio.
3. Choose the band to use for APRS in Menu 506.
4. Set Menu 984 to the connection you are using: USB (Main Unit), USB (Panel) or Bluetooth.
5. Turn off Terminal Mode, Direct Mode and any scan on the radio.
6. In TH-Programmer, choose the TM-D750 in the Radio menu.

### Receiving Messages

Press Start Receiving. The app puts the APRS band on 144.390 MHz, the North American APRS frequency, and leaves the other band alone. Receiving does not transmit. Over Bluetooth, starting can take half a minute.

New messages are spoken as they arrive, even when the window is closed. The window has two lists:

- **Messages:** Everything received and sent, newest first. To answer, use the Reply action. The list is kept until you quit the app.
- **Stations Heard:** Each station, what it sent, and when. To write to one, use the Write Message action.

With VoiceOver, move to a message or station and press VO-Command-Space to open the Actions menu. Without VoiceOver, Control-click it.

### Sending Messages

1. Press Start Receiving, if you have not already.
2. Turn on Allow transmitting. It is off each time you open the app.
3. Type the callsign, with its number if it has one, such as W5KA-7.
4. Type a message of up to 67 characters.
5. Press Send, or Command-Return.

The app tells you when the other station confirms your message. Until then, it sends the message again, up to five times in all over several minutes. To give up sooner, use the Stop Trying action on that message.

While Allow transmitting is on, the radio also transmits by itself to confirm messages sent to you. Turn it off to stop all transmitting from this window.

### Stopping

Press Stop Receiving. The app puts the APRS band back where it was. It also does this when you quit.

---

## TM-D750 Wi-Fi

This window changes the Wi-Fi networks saved in a TM-D750, Menu 711, so you do not have to spell out names and passwords on the radio. The radio holds up to seven. Open the window by choosing TM-D750 Wi-Fi in the Radio menu.

1. Connect the TM-D750 by USB cable or Bluetooth, and choose it under Radio.
2. Stop Live Control and APRS receiving.
3. Press Read from Radio to see the saved networks. The radio restarts afterward.

To add a network:

1. Type the network name exactly as it is, including capital letters.
2. Choose the security your network uses.
3. Type the password, 8 to 63 characters.
4. Press Write to Radio.

To change a saved network, press Edit beside it, change the fields, and press Write to Radio. Leave the password empty to keep the saved one. To delete a network, press Remove beside it.

The app checks that the radio stored the change. The radio then restarts, and joins in about 30 seconds if the name and password are right. If it does not join, check that WLAN is on in Menu 710, then type the name and password again.

The app never shows the saved passwords, and does not keep them on your Mac.

---

## Live Control

Live Control works with the TH-D75 and TH-D74. It provides real-time radio control via CAT commands over USB. No clone mode download is needed — changes take effect instantly on the radio.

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

This section is about the TH-D75 and TH-D74. For the TM-D750, see [TM-D750 Settings](#tm-d750-settings). To send and receive messages with a TM-D750, see APRS Messages.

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
- **Path:** Digipeater path type, WIDE1-1, RELAY, region, total hops, and the text of the three Others paths
- **Status Texts:** Up to 5 status messages of up to 42 characters, with individual TX rates
- **Data:** Band, speed (1200/9600), TX delay, DCD sense, and the APRS lock for frequency, PTT and APRS key
- **Objects:** Name, position, type, method, symbol and comment of the three objects, and which one is in use. Type a position as on the Radio tab, under My Position.
- **QSY Information:** What is added to the status text, and the limit distance
- **Waypoint:** Format, name length, output
- **Packet Filter:** Position limit and the types of station
- **Message Auto Reply:** On or off, who gets a reply, delay, reply text
- **User Phrases:** 20 phrases of up to 32 characters
- **Notification:** RX and TX beep, special call, display area, interrupt time, APRS voice
- **Digipeater:** Digipeat, UIcheck, UIdigipeat, UIflood, UItrace and their aliases
- **Other APRS Settings:** PC output, network, voice alert and its tone, message and bulletin group codes

The sections from Objects on are for the TH-D75 only. In a list of codes or aliases, separate the entries with commas.

Click **Save** to write changes to the memory image. Upload to the radio to apply. Saving changes only the settings you edited.

---

## Radio Settings

These settings are for the TH-D75. Open Settings (Command-comma) and choose the Radio tab. The TH-D74 keeps many of these settings elsewhere, so this tab is closed for a TH-D74. For the TM-D750, see [TM-D750 Settings](#tm-d750-settings). If a TH-D74 file has no .d74 ending, the app cannot tell, so do not save changes here for it.

- **Radio:** Beat shift, TX inhibit, time-out timer, mic sensitivity, WX alert, auto repeater shift, CALL key, 1750 Hz TX hold, QSO log
- **Filters:** SSB high cut, CW width, AM high cut
- **A Band Tuning Range:** The lowest and highest megahertz of each band A VFO (Menu 100)
- **VFO Offset Frequency:** The offset of each band (Menu 140)
- **VFO FM Narrow:** FM Narrow on or off for each band (Menu 103)
- **Scan:** Resume method, time restart, carrier restart, priority scan, backlight during scan, auto weather scan
- **VOX:** Enable, gain, delay, TX on busy
- **DTMF:** Encode speed, pause time, TX hold
- **DTMF Memory and EchoLink Memory:** Ten names and codes each. Codes use 0 to 9, A to D, * and #. In a DTMF memory, a space is a pause.
- **CW:** Pitch, reverse
- **Display:** Backlight, backlight timer, brightness, meter type, background color, single band display, info backlight, power-on message, LEDs
- **Audio:** Balance, beep, beep volume, voice guidance, USB audio output level, TX monitor, recording band, memory recall method
- **Equalizer:** Receive and transmit equalizer on or off, and the level of each frequency band
- **Power:** Battery saver, auto power off, battery charging
- **Bluetooth:** Enable, auto connect, the radio's Bluetooth name
- **PF Keys:** PF1, PF2, mic PF1/PF2/PF3 assignments, cursor shift
- **Lock:** What the key lock locks, DTMF lock, mic lock, volume lock
- **Units:** Speed, altitude, temperature, lat/long format, grid square
- **GPS:** Built-in GPS, position ambiguity, operating mode, battery saver, PC output and its sentences
- **My Position:** The position the radio sends as yours, GPS or one of five stored ones, and the name, latitude, longitude and altitude of each. Type latitude and longitude in degrees with a comma, such as 40.6892, -74.0445. South and west are negative. The altitude is in meters.
- **Track Log:** On or off, record method, interval, distance
- **Memory Groups:** The name of each group, and whether it is part of the group link
- **Interface:** Language, callsign readout, time zone, secret access code, FM radio and its auto mute return time, USB function, and USB or Bluetooth for GPS, APRS, KISS, DV/DR data and DV Gateway
- **TX Power:** A band and B band

Click **Save** to write changes to the memory image. Upload to the radio to apply. Saving changes only the settings you edited.

---

## D-STAR Settings

These settings are for the TH-D75. Open Settings (Command-comma) and choose the D-STAR tab. This tab is closed for a TH-D74. For the TM-D750, see [TM-D750 Settings](#tm-d750-settings). If a TH-D74 file has no .d74 ending, the app cannot tell, so do not save changes here for it.

- **My Callsigns:** The radio's six own callsigns (Menu 610) and which one is in use. Each has up to 8 characters, and a memo of up to 4 that is sent after it.
- **A Band Repeater and B Band Repeater:** RPT1 and RPT2 of the frequency in use on each band. They can be edited when the band is on DV and not on a memory channel. In DR mode the radio takes them from its chosen repeater or hotspot, and on a memory channel it takes them from that channel, so they are only shown.
- **TX Message:** Five messages of up to 20 characters, and which one is sent
- **DV Options:** Auto reply, the voice message it sends (Menu 312), direct reply, auto reply timing, data TX end timing, RX AFC, FM auto detect
- **Digital Squelch and Data:** EMR volume, data frame output, digital squelch (off, code or callsign), digital code (00 to 99)
- **GPS Data in Transmissions:** Whether your position is sent, which GPS sentences, and how often the radio sends it by itself
- **Received Calls:** Which calls are shown, their display size and hold time, callsign announce, standby beep
- **DV Gateway:** Mode, six callsigns and which one is in use, RPT1, RPT2, device name. If you turn on Reflector Terminal Mode here, the radio is in that mode after you upload.

Click **Save** to write changes to the memory image. Upload to the radio to apply. Saving changes only the settings you edited.

---

## TM-D750 Settings

With a TM-D750 image open, the Radio, APRS and D-STAR tabs of Settings show the TM-D750's own menus. Together they hold nearly all of the radio's settings.

1. Download from the TM-D750. An older file with channels only has no settings to edit.
2. Open Settings (Command-comma), and choose the Radio, APRS or D-STAR tab.
3. Find a menu by typing part of its name, or its number on the radio, in Find a Menu. This searches the open tab only.
4. Change what you like, and press Save. This changes the open image, not the radio.
5. Press Shift-Command-U to upload. Only the settings you changed are sent.

Good to know:

- **Sets of settings:** The radio keeps six sets: PM Off, and PM 1 to PM 5. The app edits the set the radio was using when you downloaded, and shows its name beside Find a Menu.
- **Positions:** Type latitude and longitude in degrees, with a comma between them. South and west are negative, such as 40.6892, -74.0445.
- **Settings you type:** If the radio does not take what you typed, the app says what it needs, and keeps the earlier value.
- **DV Gateway Mode (650):** In Direct Mode or Terminal Mode the app cannot read or write the radio. Set Menu 650 to Off on the radio first.
- **Bluetooth (930) and USB Function (980):** Turning off Bluetooth, or choosing Mass Storage, can cut the app off from the radio. Change it back on the radio.
- **Cross band repeater (143 to 146 and 313):** For the TM-D750A only. These choose how the repeater works, but do not start it. To start or stop it, turn the radio off, then hold TONE and Power for more than 10 seconds, until the beep. The radio's controls are locked while it repeats. On the radio, Menu 313 is a list that opens at message 1, whichever message is in use. To choose one there, press USE, which is the REV key.
- **Remote control (948 and 949):** For the TM-D750A only. Enter the same three-digit code as in the handheld that controls the radio.
- **FM Narrow (102) and Offset Frequency (140):** The app sets these for VFO mode, for each band. For a memory or CALL channel, edit the channel.
- **Digital squelch (620 and 621):** These are for the frequency, channel or repeater each band is on now.
- **Date and Time (950):** Press Set Clock to This Mac's Time. This changes the radio's clock at once, without an upload. The app then says what the clock showed before and after. The time zone is a normal setting, sent when you upload. The radio sets its clock from GPS or an NTP server (951) with this time zone, and has no daylight saving time. So change the time zone by an hour in spring and autumn.
- **Lists:** The CALL channels (204) are on the Call Channels tab. The scan ranges and the priority channel are on the Scan Edges tab, and are part of Menu 200. The repeaters (210), callsigns (220) and hotspots (230) are on the Lists tab.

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

### Opening and Saving Files

- **Open:** Press Command-O, and choose a TH-D74, TH-D75 or TM-D750 file.
- **Save As:** Press Shift-Command-S. TH-D75 files end in .d75, TH-D74 files in .d74, and TM-D750 files in .d750ch. If you leave the ending out, the app adds it.

The app opens .d74 and .d75 files from Kenwood's software, and keeps the parts it does not use when you save. A file downloaded with this app is shorter than Kenwood's, and has not been tried in Kenwood's software. A .d750ch file works only in TH-Programmer.

### Downloading and Uploading

- **Download:** Press Shift-Command-D to read the radio.
- **Upload:** Press Shift-Command-U to write to the radio.

Both work by USB or Bluetooth. The app first checks which radio is connected, so it cannot write one model's memory to another. This includes the TH-D74 and TH-D75: a file from one is not uploaded to the other. The app goes by the label in the file and by the ending of its name, .d74 or .d75, so keep the right ending when you rename a file. Progress is spoken and shown in the status bar. A TM-D750 restarts after every download or upload, and a TH-D75 or TH-D74 restarts after an upload.

Leave the radio's menus before you start, and stay out of them until the radio has restarted. This also applies when you read or write a list. A TM-D750 with a menu open sometimes accepts no data over Bluetooth.

If the Bluetooth connection to a TH-D75 or TH-D74 drops during an upload, the app says so, reconnects, and carries on where it stopped. Leave the radio on while it does this.

### TM-D750 Uploads and Backups

- **Upload:** The app saves a backup, writes the channels and settings you changed, and checks each one. If one of them was also changed on the radio since you downloaded, the app tells you and writes nothing.
- **Files:** Uploading a file you opened replaces all the channels on the radio, and its settings if the file has them. The app asks you first, and lets you choose channels only.
- **Copying from a handheld:** First download from the TM-D750. Then choose Copy Channels from TH-D75 File in the Radio menu, choose a file, and upload. Slots already in use are left alone. LSB, USB, CW and WFM channels are skipped, because the TM-D750 channels do not have those modes.
- **Backups:** To find them, choose Show TM-D750 Backups in Finder in the Radio menu.

---

## VoiceOver Accessibility

TH-Programmer is designed VoiceOver-first. Every control has a descriptive accessibility label and hint.

### Key VoiceOver Features

- **Frequency announcements:** The live control panel announces frequency changes.
- **Status announcements:** Download/upload progress, connection state, and errors are announced as live region updates.
- **Channel editing:** All form fields have labels describing the setting and its current value.
- **S-meter:** Signal strength readings update frequently and are marked as live content.
- **Reflector status:** Connecting and disconnecting are announced.
- **APRS messages:** New messages and confirmations are announced.
- **Detection banner:** Radio connection via USB or Bluetooth is announced when detected.

### Keyboard Navigation

- Tab through all controls in the live panel.
- Return submits frequency entry and callsign changes.
- Escape closes sheet panels.
- **Command-O:** Open a file
- **Shift-Command-S:** Save as a file
- **Shift-Command-D:** Download from the radio
- **Shift-Command-U:** Upload to the radio
- **Shift-Command-R:** Find repeaters
- **Shift-Command-M:** Open APRS Messages
- **Command-Down Arrow and Command-Up Arrow:** Next and previous channel

For reflector shortcuts, see Reflector Keyboard Shortcuts.

---

## Troubleshooting

### Reporting a problem

1. In the Help menu, choose Report a Problem.
2. Say what you did and what went wrong.
3. Read what the app collected: the radio, its firmware, how it is connected, your app and macOS versions, recent messages, the end of the app's log, and the place of a recent crash. You can delete anything in the messages and log.
4. Press Open GitHub Form. A form opens in your browser with everything filled in. It is sent only when you submit it there.

The app takes out callsigns, network and Bluetooth addresses, positions, and data read from the radio. It does not send your memories or settings. Check the text yourself too, because reports on GitHub are public. If the radio has not told the app its firmware version, type it into the form.

GitHub needs a free account. If you do not have one, press Copy Report and send the text another way.

If you use an older version of the app, open the [problem form](https://github.com/w9fyi/th-programmer/issues/new/choose) in your browser.

### Radio not detected

- Ensure the USB-C cable is a data cable (not charge-only).
- Try a different USB port on your Mac.
- On the radio: Menu 980 (USB Function) must be set to "COM+AF/IF Output" (not Mass Storage).
- After a download or upload, the USB port may drop temporarily. Unplug and replug the cable if needed.

### Download or upload fails

- Check that the Radio menu names the right radio. If not, press Shift-Command-K to choose another.
- Make sure that the radio is not in Terminal Mode or Direct Mode.
- If an upload could not be finished, turn the radio off and on, then upload again. This is safe.
- Use a USB cable if a download or upload over Bluetooth keeps failing.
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

- Choose the radio itself in the Communication tab of Settings, such as "TH-D75 Bluetooth (direct)" or "TM-D750 Bluetooth". The plain Bluetooth port, such as `cu.TH-D75`, may not answer.
- If the radio still does not answer, use a USB cable.

### "The radio is connected by Bluetooth, but is not accepting data"

This has happened with a menu open on a TM-D750. The app waits about 35 seconds before it shows this message.

1. If a menu is open on the radio, go back to the frequency screen.
2. Try again in the app.

### APRS messages do not start

- "The radio has no APRS callsign": Enter it in Menu 500 on the radio.
- "The radio sends packets to a different port": Set Menu 984 to the USB connector you are using.
- "The radio did not switch to packet mode": Turn off Direct Mode and any scan, leave the menu, and try again.

### Settings don't match after upload

- In DR mode, RPT1 and RPT2 come from the chosen repeater or hotspot. To change a hotspot, choose Hotspots on the Lists tab. On a memory channel they come from that channel, so edit it on the Memories tab.
- Versions of the app from before the fix of 26 December 2026 showed some choices in the wrong order and stored some settings in the wrong place. Set those again in the current version.
- AF Gain and D-Star active slot are volatile — they are not stored in the clone blob and reset on power cycle.

---

## Technical Reference

For developers and advanced users, detailed technical documentation is available in the `docs/` folder:

- **TH-D75-CAT-Reference.md** — Complete CAT command specification with all 43 hardware-verified commands, parameter ranges, and constraints.
- **TH-D75-Blob-Offset-Map.md** — Memory blob byte offset map with verification status for every radio setting.

---

## About

TH-Programmer is an open-source project for the amateur radio community.

- Radios: Kenwood TH-D75A/E, TH-D74A/E and TM-D750A/E
- Platform: macOS 14+
- Accessibility: VoiceOver-first design
- License: GNU General Public License, version 3. You may use, share and change the app, and it comes with no warranty. The full text is in the project's LICENSE file and inside the app.
- D-STAR voice: decoded with mbelib-neo
- Protocol: Reverse-engineered from CHIRP, Hamlib, and the LA3QMA TH-D74 command reference, then hardware-verified against the TH-D75 (firmware 1.03)
