# Menu Map

Which radio menus TH-Programmer can edit, checked on 26 December 2026 and updated on 27 and 31 December 2026. Menu numbers and names come from Kenwood's manuals.

## Summary

- **TH-D75:** 217 menus, of which 193 hold a setting. All 193 have a control. The notes further down say what was tried on a radio.
- **TM-D750:** 256 menus, of which 224 hold a setting. All 224 have a control. Seven of them are new in revision 02 of Kenwood's manual, and are for the TM-D750A only. The notes further down say what was tried on a radio.
- **TH-D74:** not checked. The project's notes say the TH-D74 stores many settings elsewhere, so the app closes the Radio and D-STAR tabs for it. The APRS tab stays open, because the notes say its settings are in the same places. Its newer menus, 516 to 595, are shown for a TH-D75 only.

## Settings Bugs Fixed on 26 December 2026

Versions of the app from before this fix should not be used to save on the Radio, APRS or D-STAR tab of Settings. Saving any change there also changed other settings in the open file:

- **Radio tab:** overwrote 16 of the 30 entries in 203 Group Link, and could change 91A USB Audio Output Level and 907 Info. Backlight. 27 menus changed the wrong setting, and 25 showed wrong choices.
- **APRS tab:** set the TX Rate of all five status texts in 503 to Off.
- **D-STAR tab:** wrote spaces into the B band's settings, and filled empty TX messages in 611 with spaces. The callsign and the A band's RPT1 and RPT2 were written to an entry in 600 View History, so those edits did nothing.

Saving now changes only the settings that were edited. On a copy of a real TH-D75 file, saving with no edits changes nothing on any of the three tabs.

## How This Was Checked

- The app's code was compared with Kenwood's menu lists.
- Its storage locations were compared with a public map of the TH-D75's settings, in the swiftraccoon/kenwood project on GitHub, and with one real TH-D75 file.
- On 27 December 2026, 916 Voice Guidance was checked on a TH-D75: the radio showed Auto1, as the app did. 136 Auto Weather Scan offered the same choices as the app, but the app stored 60 minutes as 4, which the radio showed as Off. Set on the radio, it is 3, and the app now uses that. A whole upload over Bluetooth also worked. "Working" means the location and the choices match, not that each one was tried.
- The menus added on 27 December 2026 were tried the same day on a TH-D75 with Kenwood's own firmware 1.03. A test file that changed nearly all of them, 604 bytes in all, was uploaded over Bluetooth and downloaded again. The radio kept every change, and nothing else in its memory changed. Uploading the original file then brought back every original setting.
- Eight of those menus were also read out on the radio, and all eight matched the app: 412 Distance, 570 Mine, 573 Entire Display, 574 30 seconds, 586 NOID, 592 RX Only, 640 Related to DSQ, and the time zone in 950. The other names have not been compared with the radio.
- With 403 set to GPS Receiver, the APRS menus could not be reached on the radio until 403 was set back to Normal.
- Three of ten uploads over Bluetooth stopped that day with "No ACK for block", each time because the radio stopped answering. None of twelve downloads did. The cause is not known. The app now reconnects and carries on. In five more uploads the radio stopped answering once, and the app finished that upload by itself.
- The checks of 916 and 136 were made on OpenD74, which is based on Kenwood's firmware 1.03. They have not been repeated on Kenwood's own firmware.

The public map is under the GPL 2.0 licence, and this app is under the GPL 3.0 licence. None of its code was copied. It was used to learn where the settings are stored, and which number stands for each choice. On 27 December 2026 this was also done for 61 menus the app did not have yet. Our thanks go to that project.

## TH-D75

### Working Controls

- 100 Programmable VFO
- 101 Beat Shift
- 102 USB Out Select
- 103 FM Narrow
- 104 MW/ SW Antenna
- 105 WX Alert
- 110 TX Inhibit
- 111 Time-out Timer
- 112 Mic. Sensitivity
- 120 SSB High Cut
- 121 CW Width
- 122 AM High Cut
- 130 Resume
- 131 Resume (Digital)
- 132 Time Restart
- 133 Carrier Restart
- 134 Priority Scan
- 135 Scan Auto Backlight
- 136 Auto Weather Scan
- 140 Offset Frequency
- 141 Auto Offset
- 142 CALL Key
- 143 1750Hz TX Hold
- 150 VOX
- 151 Gain
- 152 Delay
- 153 TX on Busy
- 160 Encode Speed
- 161 Pause Time
- 162 TX Hold
- 163 DTMF Memory
- 164 EchoLink Memory
- 170 Pitch Frequency
- 171 Reverse
- 180 QSO Log
- 181 LED Control
- 200 Memory Channel List
- 201 Group Name
- 202 Recall Method
- 203 Group Link
- 204 CALL Ch List
- 210 Repeater List: repeaters can be added, edited and removed
- 220 Callsign List
- 230 Hotspot List: the name, callsigns and frequency can be edited
- 302 Recording Band
- 311 TX Monitor
- 312 Digital Auto Reply
- 400 Built-in GPS
- 401 My Position: the position in use, and the name, position and altitude of all five
- 402 Position Ambiguity
- 403 Operating Mode
- 404 Battery Saver
- 405 PC Output
- 406 NMEA Sentence
- 410 Track Log
- 412 Record Method
- 413 Interval
- 414 Distance
- 500 My Callsign (APRS)
- 501 Icon
- 502 Position Comment
- 503 Status Text
- 504 Packet Path
- 505 Data Speed
- 506 Data Band
- 507 DCD Sense
- 508 TX Delay
- 509 APRS Lock
- 510 Method
- 511 Initial Interval
- 512 Decay Algorithm
- 513 Prop. Pathing
- 514 Speed
- 515 Altitude
- 516 Object
- 520 QSY Info. in Status
- 521 Tone/Narrow
- 522 Shift/Offset
- 523 QSY Limit Distance
- 530 Low/High Speed
- 531 Slow Rate
- 532 Fast Rate
- 533 Turn Angle
- 534 Turn Slope
- 535 Turn Time
- 540 Waypoint Format
- 541 Waypoint Name Length
- 542 Waypoint Output
- 550 Position Limit
- 551 Filter Type
- 560 User Phrases
- 561 Auto Reply
- 562 Reply To
- 563 Reply Delay Time
- 564 Reply Message Text
- 570 RX Beep
- 571 TX Beep
- 572 Special Call
- 573 Display Area
- 574 Interrupt Time
- 575 APRS Voice
- 580 Digipeat(MyCall)
- 581 Uicheck
- 582 Uidigipeat
- 583 UIdigi Aliases
- 584 UIflood
- 585 UIflood Alias
- 586 UIfloodSubstitution
- 587 UItrace
- 588 UItrace Alias
- 590 PC Output
- 591 Network
- 592 Voice Alert
- 593 VA Frequency
- 594 Message Group Code
- 595 Bulletin Group Code
- 610 My Callsign (D-STAR)
- 611 TX Message
- 612 Direct Reply
- 613 Auto Reply Timing
- 614 Data TX End Timing
- 615 EMR Volume Level
- 616 RX AFC
- 617 FM Auto Det. on DV
- 618 Data Frame Output
- 620 Select Type
- 621 Digital Code
- 630 GPS Info. in Frame
- 631 GPS Sentence
- 632 Auto TX
- 640 Display Method
- 641 Single Display Size
- 642 Dual Display Size
- 643 Display Hold Time
- 644 Callsign Announce
- 645 Standby Beep
- 650 DV Gateway Mode
- 651 My Callsign (DV Gateway)
- 652 RPT1
- 653 RPT2
- 654 Device Information
- 700 FM Radio Mode
- 701 Auto Mute RET. Time
- 710 FM Radio List
- 900 Backlight Control
- 901 Backlight Timer
- 902 LCD Brightness
- 903 Power-on Message
- 904 Single Band Display
- 905 Meter Type
- 906 Background Color
- 907 Info. Backlight
- 910 Balance
- 911 TX/RX EQ
- 912 TX EQ Level
- 913 RX EQ Level
- 914 Beep
- 915 Beep Volume
- 916 Voice Guidance
- 917 Voice Guidance Vol.
- 918 VoiceGuidanceSpeed
- 919 Callsign Readout
- 91A USB Audio Out. Lvl.
- 920 Battery Saver
- 921 APO: Auto Power Off
- 923 Charging
- 930 Bluetooth
- 935 Device Information
- 936 Auto Connect
- 940 PF1 Key
- 941 PF2 Key
- 942 PF1 (Mic)
- 943 PF2 (Mic)
- 944 PF3 (Mic)
- 945 Cursor Shift
- 946 Secret Access Code
- 950 Date and Time: the time zone; the date and time are not part of the file
- 960 Keys Lock Type
- 961 DTMF Keys Lock
- 962 Mic Keys Lock
- 963 Volume Lock
- 970 Speed, Distance
- 971 Altitude, Rain
- 972 Temperature
- 973 Latitude, Longitude
- 974 Grid Square Format
- 980 USB Function
- 981 PC Output (GPS)
- 982 PC Output (APRS)
- 983 KISS
- 984 DV/DR
- 985 DV Gateway
- 990 Language

### RPT1 and RPT2 on the D-STAR Tab

These fields are not menus. They change the frequency in use on each band.

On 27 December 2026 they were tested on a TH-D75 whose A band was in DR mode, using its hotspot. RPT1 was changed in both places where the image holds it, at 0x0317 and 0x06A7, and uploaded. Both had the hotspot's own RPT1 back in the next download. So in DR mode RPT1 follows the chosen repeater or hotspot, and cannot be set here.

The same test was then run with the A band in VFO mode on DV, at 446.1 MHz. RPT1 was set to TESTA at 0x0317, the working copy the app writes, and to TESTB at 0x0477, the copy saved for that frequency range. The next download had TESTA in both. So on DV the change is kept, and the app writes the right place.

The app now reads the mode from each band's record, and locks the two fields when that band is in DR mode.

The other cases were tested the same way:

- **A band on DV, RPT2:** kept.
- **B band on DV, RPT1 and RPT2:** both kept.
- **B band on a memory channel, RPT1:** not kept. The channel's own callsigns came back.
- **RPT1 stored in a memory channel:** kept in the channel.

So the app locks the two fields when a band is in DR mode or on a memory channel. It reads the mode from the band's record, and the memory channel from 0x0353 for the A band and 0x0363 for the B band. Those hold 0 for VFO, 1 for a memory channel and 2 for DR mode.

### 401, 504 and 516

These are stored in the same form as on the TM-D750. The places come from the public map. On 27 December 2026 two positions, the text of Others 1 and an object's position were changed on a TH-D75 with Kenwood's firmware 1.03. The radio kept and showed them, and nothing else in the downloaded memory changed except one byte of the VFO state.

- **401 My Position:** five records of 32 bytes at 0x1120. Each has the altitude in meters, the position, and a name of up to 8 characters. The position in use is at 0x11C0, 0 to 4 for a stored position or 5 for GPS.
- **504 Packet Path:** the text of Others 1 is at 0x1380, up to 79 characters. Others 2 is at 0x13CF and Others 3 at 0x1400, up to 29 characters each.
- **516 Object:** the position is the first 9 bytes of each object's record, at 0x1900, 0x1940 and 0x1980.

A position is 9 bytes: degrees, minutes and ten-thousandths of a minute for the latitude and then the longitude, and a byte with bit 0x04 for south and bit 0x08 for west. The app leaves the other bits of that byte alone.

### 230 Hotspot List

The list is at 0x49400 to 0x49E00 on both the TH-D75 and the TM-D750, 30 records of 80 bytes, three to a page. The app adds, edits, moves and removes hotspots. It covers the name, sub name, RPT1, RPT2 and frequency. The lockout, shift, offset, position and time zone of a hotspot are left as they are, and have to be set on the radio.

Kenwood's menus do not edit or clear a hotspot that is in use in DR mode. The TH-D75 keeps a copy of what each band uses there at 0x0690 and 0x06C0, so the app compares the hotspot with those, and writes nothing if it is in use and more than its name was changed. Where the TM-D750 keeps this is not known, so there the app only gives a warning. On 27 December 2026 a hotspot was added, edited, moved and removed on a TH-D75 with Kenwood's firmware 1.03, and the radio's own list showed each change. Editing the list has not been tried on a TM-D750.

### 610 My Callsign

A callsign and memo entered as number 2 on a TH-D75 on 27 December 2026 were stored at 0x02BD, 12 bytes after the first. Choosing number 2 set 0x02B0 to 1. So all six are kept from 0x02B1, and 0x02B0 holds the one in use, counted from 0. The app then chose number 1 again and emptied number 2. The radio kept both changes, and nothing else changed.

### The Last Nine Menus

These were found on 27 December 2026 by setting each menu on a TH-D75 and comparing its memory before and after. The two code lists, 163 and 164, are where the TM-D750 keeps its own.

All nine were then written by the app to a TH-D75 with Kenwood's firmware 1.03, the same day over USB, and read back:

- **100, 140, 163, 164 and 220:** one entry changed or added in each. The radio kept all five, and nothing else in the downloaded memory changed. The radio showed the new entries in 100, 163 and 164.
- **103 and 312:** both turned off. FM Narrow was tried on the A band's 430 MHz VFO only, and turning it on from the app was not tried.
- **710:** one station added. The radio showed it.
- **210:** one repeater renamed, and then named back.

- **100 Programmable VFO:** 0x0750, two 4-byte frequencies for each band: the lowest, and the first one above the range. Band A only.
- **103 FM Narrow:** bit 0x08 in byte 9 of the band's VFO record. The mode in the same byte changes between FM and NFM with it.
- **140 Offset Frequency:** 4 bytes, in hertz, at byte 4 of the band's VFO record.
- **163 DTMF Memory:** ten codes at 0x0040 and ten names at 0x0100, 16 bytes each.
- **164 EchoLink Memory:** ten codes at 0x0200 and ten names at 0x0250, 8 bytes each.
- **200 Memory Channel List:** on 27 December 2026 a program scan range and the name of a weather channel were written from the app to a TH-D75 over Bluetooth, and then put back. The radio showed the range's two frequencies in its own list. The names were found in its memory afterwards, because voice guidance reads only the channel number and the frequency in that list. The priority channel was not tried on a TH-D75.
- **210 Repeater List:** 0x2A000 to 0x49400, beyond the part the app downloads, so the Lists tab reads it by itself. 1,500 records of 80 bytes, three to a page. On 27 December 2026 a repeater was added to a group on a TH-D75 over Bluetooth, found there in the radio's own list, and removed.
- **220 Callsign List:** 0x25000 to 0x29B00, inside the part the app downloads. 300 records of 64 bytes.
- **312 Digital Auto Reply:** 0x1A21, 0 for Off or 1 to 4 for a voice message.
- **710 FM Radio List:** 0x4CD00, ten records of 24 bytes, beyond the part the app downloads. The radio shows this menu only while 700 FM Radio Mode is on.

The VFO records are 40 bytes, laid out like a memory channel. Band A has 144 MHz at 0x0400, 220 MHz at 0x0430 and 430 MHz at 0x0460. Band B has HF at 0x04C0, 144 MHz at 0x0590 and 430 MHz at 0x0630. The record in use is also held at 0x0300 for band A and 0x0328 for band B, and the app changes both.

The callsign and repeater lists are linked by slot number in the order the radio shows them. If those links are not as expected, the app does not edit the list.

### Not Settings

These are lists, actions or information, or are not kept when the radio is off.

- 300 Recording File List
- 301 Recording
- 310 Voice Message List
- 411 Clear Track Log
- 600 View History
- 619 Break Call
- 800 Config Data
- 801 Config Data + V.Msg
- 802 Repeater List Only
- 803 Callsign List Only
- 810 Config Data
- 811 Config Data + V.Msg
- 812 Repeater List Only
- 813 Callsign List Only
- 820 Execute
- 830 Execute
- 840 View
- 922 Battery Level
- 931 Connect
- 932 Device Search
- 933 Disconnect
- 934 Pairing Mode
- 991 Version
- 999 Reset

## TM-D750

The app reads and writes these for the set of settings the radio is using: PM Off, or one of PM 1 to PM 5. They were added on 27 December 2026.

How they were checked:

- The places and choices come from the public map for the TM-D750.
- They were compared with two copies of a real TM-D750's memory, firmware 1.03. One was made after a reset. Every setting in both held a value the app knows.
- On 27 December 2026 the app downloaded a TM-D750 over Bluetooth. Every setting held a value the app knows. The settings that differed from a copy made four days earlier look like ones changed since then.
- The same day, a test file that changed 128 menus, 768 bytes in all, was uploaded over Bluetooth and downloaded again. The radio kept every change. Three other bytes differed, in the area that holds the state of the VFOs. Uploading the original file then brought back every original setting.
- Ten of those menus were also read out on the radio, and all ten matched the app: 401 with its position, 503, 523, 570, 640, 944, 950, 970, 971 and 974. Before that, 921 was changed by itself, and the radio showed the new level.
- 102 FM Narrow, 620 Select Type, 621 Digital Code and 850 SD Card Slot are not in the public map. They were found on 27 December 2026 by changing them on a TM-D750 and comparing two downloads.
- 102, 140, 204, 210, 220, 620, 621 and 850 were added after the tests above. On 27 December 2026 each one was changed in the app, written to a TM-D750 over Bluetooth, and confirmed on the radio. The first values were then written back. For 204 this was the 220 MHz FM channel, for 210 the name of one repeater, and for 102 and 140 the 144 MHz VFO of band B.
- Editing 230 Hotspot List was checked the same way: a hotspot was added, confirmed on the radio, and removed.
- **Tried on 27 December 2026 over Bluetooth:** a program scan range, the priority channel and the name of a weather channel (200) were written from the app, found in the radio's own list, and put back. A repeater was added to a group (210), found there on the radio, and removed. The list was then byte for byte as before. The clock (950) was set to the Mac's time: the command RT uses local time. A second Wi-Fi network (711) was added, found in Menu 711 on the radio, and removed. The network saved before it was still listed as before. The APRS channel (200) was given another name, and the radio showed it. Its frequency and tuning step can be changed too, but that has only been tested on copies of a radio's memory and on a simulated radio.
- The internet addresses in 664 and 681 have been compared with a radio's memory, but not yet written to a radio.
- 102 and 140 are kept for each band of each VFO. The radio also has them for the memory or CALL channel in use, until another channel is chosen. 620 and 621 are kept for what each side is on.
- **143 to 146, 313, 948 and 949:** the cross band repeater and remote control menus, for the TM-D750A only. They were added on 31 December 2026, from revision 02 of Kenwood's manual and the public map. The same day all seven were changed in the app, uploaded to a TM-D750A with firmware 1.03 over Bluetooth, and found in its memory afterwards. The radio showed the new values. 313 is a list that opens at message 1 whichever message is in use. Messages 3 and 4, chosen there with the USE key, were stored as 2 and 3, as the app expects. The repeater and the remote control themselves were not tried. All but 949 are shared by PM Off and PM 1 to PM 5.
- The test left out menus that affect transmitting, callsigns, the network, DV Gateway, the USB and Bluetooth ports, voice guidance and most keys. Those have been read from a radio, but not changed on one.

### Working Controls

#### 100s: transmit and receive

- 100 Programmable VFO
- 101 Beat Shift
- 102 FM Narrow
- 103 S-Meter Squelch
- 104 SM SQL Hangup Time
- 105 Mute Hangup Time
- 106 MONITOR Type
- 107 WX Alert
- 110 TX Inhibit
- 111 Time-out Timer
- 112 Mic. Sensitivity
- 113 TX Notification
- 120 AM High Cut
- 130 Resume
- 131 Resume (Digital)
- 132 Time Restart
- 133 Carrier Restart
- 134 Priority Scan
- 135 Scan Auto Backlight
- 136 Visual Scan
- 137 Auto Weather Scan
- 140 Offset Frequency
- 141 Auto Offset
- 142 1750Hz TX Hold
- 143 Repeater Mode
- 144 Repeater TX Hold
- 145 Repeater ID
- 146 Repeater ID TX
- 150 VOX
- 151 Gain
- 152 Delay
- 153 TX on Busy
- 160 Encode Speed
- 161 Pause Time
- 162 TX Hold
- 163 DTMF Memory
- 164 EchoLink Memory
- 170 QSO Log

#### 200s: memory

- 200 Memory Channel List: with the program scan ranges, the priority channel, the APRS channel and the names of the weather channels
- 201 Group Name
- 202 Recall Method
- 203 Group Link
- 204 CALL Ch List
- 210 Repeater List: repeaters can be added, edited and removed
- 220 Callsign List
- 230 Hotspot List: the name, callsigns and frequency can be edited
- 240 Auto PM Store

#### 300s: audio files

- 302 Recording Band
- 303 Recording File Storage
- 311 TX Monitor
- 312 Digital Auto Reply
- 313 Repeater ID Voice

#### 400s: GPS

- 400 Built-in GPS
- 401 My Position
- 402 Position Ambiguity
- 403 PC Output
- 404 SAT Info. Output
- 405 Sentence
- 406 SBAS
- 410 Track Log
- 412 Record Method
- 413 Interval
- 414 Distance
- 420 Baud Rate
- 421 Input
- 422 Output

#### 500s: APRS

- 500 My Callsign (APRS)
- 501 Icon
- 502 Position Comment
- 503 Status Text
- 504 Packet Path
- 505 Data Speed
- 506 Data Band
- 507 Auto Ch Setting
- 508 DCD Sense
- 509 TX Delay
- 50A APRS Lock
- 510 Method
- 511 Initial Interval
- 512 Decay Algorithm
- 513 Prop. Pathing
- 514 Speed
- 515 Altitude
- 516 Object
- 517 WX TX
- 518 WX TX Interval
- 520 QSY Info. in Status
- 521 Tone/Narrow
- 522 Shift/Offset
- 523 QSY Limit Distance
- 530 Low/High Speed
- 531 Slow Rate
- 532 Fast Rate
- 533 Turn Angle
- 534 Turn Slope
- 535 Turn Time
- 540 Waypoint Format
- 541 Waypoint Name Length
- 542 Waypoint Output
- 550 Position Limit
- 551 Filter Type
- 560 User Phrases
- 561 Auto Reply
- 562 Reply To
- 563 Reply Delay Time
- 564 Reply Message Text
- 570 RX Beep
- 571 TX Beep
- 572 Special Call
- 573 Display Area
- 574 Interrupt Time
- 575 APRS Voice
- 580 Digipeat (My Call)
- 581 UIcheck
- 582 UIdigipeat
- 583 UIdigi Aliases
- 584 UIflood
- 585 UIflood Alias
- 586 UIfloodSubstitution
- 587 UItrace
- 588 UItrace Alias
- 590 PC Output
- 591 Network
- 592 Voice Alert
- 593 VA Frequency
- 594 Message Group Code
- 595 Bulletin Group Code

#### 600s: D-STAR

- 610 My Callsign (D-STAR)
- 611 TX Message
- 612 Direct Reply
- 613 Auto Reply Timing
- 614 Data TX End Timing
- 615 EMR Volume Level
- 616 RX AFC
- 617 FM Auto Det. on DV
- 618 Data Frame Output
- 61A Auto Reply
- 620 Select Type
- 621 Digital Code
- 630 GPS Info. in Frame
- 631 GPS Sentence
- 632 Auto TX
- 640 Display Method
- 641 Single Display Size
- 642 Dual Display Size
- 643 Display Hold Time
- 644 Callsign Announce
- 645 Standby Beep
- 650 DV Gateway Mode
- 651 My Callsign (DV Gateway)
- 660 Gateway Callsign
- 661 Gateway RPT Server
- 662 Gateway Type
- 663 UDP Hole Punch
- 664 Reflector Hosts
- 670 TERM Mode Select
- 671 RPT1
- 672 RPT2
- 673 Device Information
- 680 Repeater Moni Timer
- 681 Repeater Hosts

#### 700s: IP network

- 700 DHCP
- 701 IP Address
- 702 Subnet Mask
- 703 Default Gateway
- 704 Primary DNS Server
- 705 Secondary DNS SVR
- 710 WLAN
- 711 Access Point List: the saved networks can be added, changed and removed

#### 800s: microSD card

- 850 SD Card Slot

#### 900s: configuration

- 900 LCD Brightness
- 901 Auto Brightness
- 902 Power-on Message
- 903 Single Band Display
- 904 Meter Type
- 905 Background Color
- 906 Info. Backlight
- 910 TX/RX EQ
- 911 TX EQ Level
- 912 RX EQ Level
- 913 USB Audio Out. Lvl.
- 914 External Speaker
- 920 Beep
- 921 Beep Volume
- 922 Voice Guidance
- 923 Voice Guidance Vol.
- 924 VoiceGuidanceSpeed
- 925 Callsign Readout
- 930 Bluetooth
- 935 Device Information
- 936 Auto Connect
- 940 PF 1 Key
- 941 PF 2 Key
- 942 Power Key
- 943 PF1 (Mic)
- 944 PF2 (Mic)
- 945 PF3 (Mic)
- 946 PF4 (Mic)
- 947 Cursor Shift
- 948 Secret Access Code
- 949 Remote Answer Back
- 950 Date and Time: the time zone, and setting the clock to the Mac's time
- 951 NTP Auto Correction
- 952 NTP Server Address
- 960 Keys Lock Type
- 961 DTMF Keys Lock
- 962 Mic Keys Lock
- 970 Speed, Distance
- 971 Altitude, Rain
- 972 Temperature
- 973 Latitude, Longitude
- 974 Grid Square Format
- 980 USB Function
- 981 USB Audio In/Out
- 982 PC Output: GPS
- 983 PC Output: APRS
- 984 KISS
- 985 DV/DR
- 986 DV Gateway
- 987 Ext. Data Band
- 988 Ext. Data Speed
- 989 SQLC Output Source
- 990 Language
- 991 APO: Auto Power Off

### Not Settings

- 300 Recording File List
- 301 Recording
- 310 Voice Message List
- 411 Clear Track Log
- 600 View History
- 619 Break Call
- 706 MAC Address
- 800 Config Data
- 801 Config Data + V.Msg
- 802 Repeater List Only
- 803 Callsign List Only
- 804 Hotspot List Only
- 810 Config Data
- 811 Config Data + V.Msg
- 812 Repeater List Only
- 813 Callsign List Only
- 814 Hotspot List Only
- 820 Main Unit
- 821 Operation Panel
- 830 Main Unit
- 831 Operation Panel
- 840 Main Unit
- 841 Operation Panel
- 931 Connect
- 932 Device Search
- 933 Disconnect
- 934 Pairing Mode
- 953 NTP Time Correction
- 992 Version
- 993 EULA
- 994 Important Notice
- 999 Reset
