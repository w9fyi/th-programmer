# TH-D75 Memory Blob Offset Map


- Hardware-verified via CAT-change + blob-diff and menu-change + blob-diff
- Radio: S/N C5310165, firmware 1.03
- Date: 2026-04-02

## Overview
- Clone blob size: 172,800 bytes (0x2A300)
- Clone protocol: 675 blocks x 256 bytes, 57600 baud
- D75 settings block shifted -0x100 from D74 (0x1100 → 0x1000)
- APRS block UNCHANGED from D74 (0x1200+, 0x1360+)
- Channel memory layout UNCHANGED from D74 (0x4000+)

## Verification Methods
- ✓ CAT: Changed setting via CAT command, downloaded blob, diffed
- ✓ Menu: Changed setting on radio menu, downloaded blob, diffed

## RadioSettings Block (0x1000–0x10CF)

Corrected on 26 December 2026. Rows marked "Changed on the radio" were found by changing the setting and comparing the memory. The others agree with the menu order in Kenwood's manual, the values in a real TH-D75 file, and a public map of the same memory (the swiftraccoon/kenwood project on GitHub). They have not been changed on a radio.

Earlier versions of this table had several settings in the wrong place, among them menus 141, 143, 161, 162, 171, 180, 181, 903, 907 and everything from 0x1084 up.

| Offset | Setting | Verified | Menu | Values |
|--------|---------|----------|------|--------|
| 0x1000 | beatShift | Checked against other sources | 101 | 0=Type 1 to 7=Type 8 |
| 0x1001 | txInhibit | Checked against other sources | 110 | 0=Off 1=On |
| 0x1002 | detectOutSelect | Checked against other sources | 102 | 0=AF 1=IF 2=Detect |
| 0x1003 | timeOutTimer | ✓ Changed on the radio | 111 | 0=0.5 min to 9=5.0 min, 10=10.0 min |
| 0x1005 | barAntenna | ✓ Changed on the radio | 104 | 0=external 1=internal |
| 0x1006 | micSensitivity | ✓ Changed on the radio | 112 | 0=High 1=Medium 2=Low |
| 0x1007 | wxAlert | Checked against other sources | 105 | 0=Off 1=On |
| 0x1008 | ssbHighCut | ✓ Changed on the radio | 120 | 0=2.2 1=2.4 2=2.6 3=2.8 4=3.0 kHz |
| 0x1009 | cwWidth | ✓ Changed on the radio | 121 | 0=0.3 1=0.5 2=1.0 3=1.5 4=2.0 kHz |
| 0x100A | amHighCut | ✓ Changed on the radio | 122 | 0=3.0 1=4.5 2=6.0 3=7.5 kHz |
| 0x100C | scanResumeAnalog | ✓ Changed on the radio | 130 | 0=Time 1=Carrier 2=Seek |
| 0x100D | scanResumeDigital | Checked against other sources | 131 | 0=Time 1=Carrier 2=Seek |
| 0x100E | scanTimeRestart | ✓ Changed on the radio | 132 | 1 to 10 seconds |
| 0x100F | scanCarrierRestart | Checked against other sources | 133 | 1 to 10 seconds |
| 0x1011 | priorityScan | Checked against other sources | 134 | 0=Off 1=On |
| 0x1012 | scanAutoBacklight | Checked against other sources | 135 | 0=Off 1=On |
| 0x1013 | scanWeatherAuto | ✓ Changed on the radio | 136 | 0=Off 1=15 2=30 3=60 min. CHIRP has 4 for 60 min, which a TH-D75 shows as Off. |
| 0x1018 | autoRepeaterShift | Checked against other sources | 141 | 0=Off 1=On |
| 0x1019 | callKey | Checked against other sources | 142 | 0=CALL 1=1750 Hz |
| 0x101A | toneBurstHold | Checked against other sources | 143 | 0=Off 1=On |
| 0x101B | voxEnabled | ✓ Changed on the radio | 150 | 0=Off 1=On |
| 0x101C | voxGain | ✓ Changed on the radio | 151 | 0 to 9 |
| 0x101D | voxDelay | ✓ Changed on the radio | 152 | 0=250 1=500 2=750 3=1000 4=1500 5=2000 6=3000 ms |
| 0x101E | voxTxOnBusy | Checked against other sources | 153 | 0=Off 1=On |
| 0x101F | dtmfSpeed | ✓ Changed on the radio | 160 | 0=50 1=100 2=150 ms |
| 0x1020 | dtmfPause | Checked against other sources | 161 | 0=100 1=250 2=500 3=750 4=1000 5=1500 6=2000 ms |
| 0x1021 | dtmfTxHold | Checked against other sources | 162 | 0=Off 1=On |
| 0x1024 | cwPitch | ✓ Changed on the radio | 170 | 0=400 Hz to 6=1000 Hz |
| 0x1026 | cwReverse | Checked against other sources | 171 | 0=Off 1=On |
| 0x1027 | qsoLog | Checked against other sources | 180 | 0=Off 1=On |
| 0x1028 | ledControlRx | Checked against other sources | 181 | bit 0 |
| 0x1028 | ledControlFmRadio | Checked against other sources | 181 | bit 1 |
| 0x1030 | recallMethod | Checked against other sources | 202 | 0=All Bands 1=Current Band |
| 0x1031 | audioRecordingBand | Checked against other sources | 302 | 0=A 1=B |
| 0x1032 | audioTxMonitor | Checked against other sources | 311 | 0=Off 1=On |
| 0x1040 | fmRadioEnabled | Checked against other sources | 700 | 0=Off 1=On |
| 0x1041 | fmRadioAutoMute | Checked against other sources | 701 | 1 to 10 seconds |
| 0x1060 | displayBacklight | ✓ Changed on the radio | 900 | 0=Manual 1=On 2=Auto 3=Auto (DC-IN) |
| 0x1061 | displayBacklightTimer | Checked against other sources | 901 | 3 to 60 seconds |
| 0x1062 | displayBrightness | ✓ Changed on the radio | 902 | 0=Low 1=Medium 2=High |
| 0x1063 | displaySingleBand | Checked against other sources | 904 | 0=Off 1=GPS (Altitude) 2=GPS (GS) 3=Date 4=Demodulation Mode |
| 0x1064 | displayMeterType | ✓ Changed on the radio | 905 | 0=Type 1 1=Type 2 2=Type 3 |
| 0x1065 | displayBgColor | ✓ Changed on the radio | 906 | 0=Black 1=White |
| 0x1066 | audioBalance | Checked against other sources | 910 | 0=A only, 4=equal, 8=B only, 9=Operation Band Only |
| 0x1071 | beep | ✓ Changed on the radio | 914 | 0=Off 1=On |
| 0x1072 | beepVolume | ✓ Changed on the radio | 915 | 0=VOL Link, 1 to 7=Level |
| 0x1073 | voiceGuidance | Checked on a TH-D75 | 916 | 0=Off 1=Manual 2=Auto1 3=Auto2 |
| 0x1074 | voiceGuidanceVolume | Checked against other sources | 917 | 0=VOL Link, 1 to 7=Level |
| 0x1075 | usbAudioOutputLevel | Checked against other sources | 91A | 0=Level 1 to 6=Level 7 |
| 0x1076 | batterySaver | ✓ Changed on the radio | 920 | 0=Off 1=0.2 to 5=1.0, 6=2.0 to 9=5.0 seconds |
| 0x1077 | autoPowerOff | ✓ Changed on the radio | 921 | 0=Off 1=15 2=30 3=60 min |
| 0x1078 | btEnabled | ✓ Changed on the radio | 930 | 0=Off 1=On |
| 0x1079 | btAutoConnect | Checked against other sources | 936 | 0=Off 1=On |
| 0x107A | pf1Key | ✓ Changed on the radio | 940 | see the key choices in RadioSettings.swift |
| 0x107B | pf2Key | Checked against other sources | 941 | see the key choices in RadioSettings.swift |
| 0x107C | pf1MicKey | Checked against other sources | 942 | see the key choices in RadioSettings.swift |
| 0x107D | pf2MicKey | Checked against other sources | 943 | see the key choices in RadioSettings.swift |
| 0x107E | pf3MicKey | Checked against other sources | 944 | see the key choices in RadioSettings.swift |
| 0x107F | cursorShift | Checked against other sources | 945 | 0=Off 1=1.0 2=1.5 3=2.0 seconds |
| 0x1085 | dtmfLock | Checked against other sources | 961 | 0=Off 1=On |
| 0x1086 | micLock | Checked against other sources | 962 | 0=Off 1=On |
| 0x1087 | volumeLock | Checked against other sources | 963 | 0=Off 1=On |
| 0x1088 | speedUnit | Checked against other sources | 970 | 0=mi/h 1=km/h 2=knots |
| 0x1089 | altitudeUnit | Checked against other sources | 971 | 0=feet 1=meters |
| 0x108A | tempUnit | Checked against other sources | 972 | 0=F 1=C |
| 0x108B | latLongUnit | Checked against other sources | 973 | 0=dd mm.mm 1=dd mm ss.s |
| 0x108C | gridSquare | Checked against other sources | 974 | 0=Maidenhead 1=SAR (CONV) 2=SAR (CELL) |
| 0x108D | usbFunction | Checked against other sources | 980 | 0=COM + AF/IF 1=Mass Storage |
| 0x108E | pcOutputGpsInterface | Checked against other sources | 981 | 0=USB 1=Bluetooth |
| 0x108F | pcOutputAprsInterface | Checked against other sources | 982 | 0=USB 1=Bluetooth |
| 0x1090 | kissInterface | Checked against other sources | 983 | 0=USB 1=Bluetooth |
| 0x1091 | dvDrInterface | Checked against other sources | 984 | 0=USB 1=Bluetooth |
| 0x1092 | language | Checked against other sources | 990 | 0=English 1=Japanese |
| 0x1094 | batteryCharging | Checked against other sources | 923 | 0=Off 1=On |
| 0x1095 | callsignReadout | Checked against other sources | 919 | 0=Standard 1=Full Phonetics 2=Suffix Phonetics |
| 0x1096 | infoBacklight | Checked against other sources | 907 | 0=Off 1=LCD 2=LCD+Key |
| 0x1097 | voiceGuidanceSpeed | Checked against other sources | 918 | 0=Speed 1 to 3=Speed 4 |
| 0x10C0 | powerOnMessage | Checked against other sources | 903 | 16 characters, zero filled |

Also in this block, and not yet used by the app: key lock type (menu 960) at 0x1084, DV gateway interface (menu 985) at 0x1093, and group links (menu 203) at 0x10A0–0x10BD.

## Per-Band VFO Settings (0x0300–0x03FF)

| Offset | Setting | Verified | Description |
|--------|---------|----------|-------------|
| 0x0300–0x030B | Band A VFO state | ✓ Diff | Freq + step + mode (encoded) |
| 0x0359 | aBandTxPower | ✓ CAT | 0=High 1=Med 2=Low 3=EL |
| 0x035B | aBandSquelch | ✓ CAT | 0–5 |
| 0x035C | aBandAttenuator | ✓ CAT | 0=Off 1=On |
| 0x0369 | bBandTxPower | ✓ CAT | 0=High 1=Med 2=Low 3=EL |
| 0x036B | bBandSquelch | ✓ CAT | 0–5 |
| 0x0396 | dualBandMode | ✓ CAT | 0=Dual 1=Single |
| 0x0300–0x0327 | Band A record | Real file | Laid out like a memory channel: digital squelch in bits 0 and 1 of 0x030E, UR at 0x030F, RPT1 at 0x0317, RPT2 at 0x031F, digital code at 0x0327 |
| 0x0328–0x034F | Band B record | Real file | The same layout: UR at 0x0337, RPT1 at 0x033F, RPT2 at 0x0347 |
| 0x0400–0x040B | Band A VFO shadow | ✓ Diff | Mirror of 0x0300 area |

## APRS Block (0x1200+ — unchanged from D74)

| Offset | Setting | Verified | Description |
|--------|---------|----------|-------------|
| 0x1200–0x1208 | myCallsign+SSID | ✓ CAT+Diff | CS command |
| 0x120C | dataSpeed | ✓ CAT+Diff | AS: 0=1200 1=9600 |
| 0x136A | beaconMode | ✓ CAT+Diff | PT: 0=manual … 3=smart |
| 0x02B0 | Unclear | ✓ CAT | Changed with MS, but the D-STAR callsigns of menu 610 start right after it, so it may be the callsign in use. The public map has the position source at 0x11C0. |

Each status text has 42 characters, followed by its TX rate.

## D-STAR

| Offset | Setting | Description |
|--------|---------|-------------|
| 0x02B1 | First own callsign (menu 610) | 8 characters and a suffix of 4 |
| 0x1A00–0x1A12 | Menus 612 to 645 | See DSTARSettings in RadioSettings.swift |
| 0x1A61 | TX messages (menu 611) | 5 messages of 20 characters |
| 0x1FC00 | View History (menu 600) | Records of 64 bytes with frequency, callsigns, date and time. Not a setting. |

See RadioSettings.swift for all APRS and D-STAR places.

## Encoding Quirks
- **Mic Sensitivity** (0x1006): 0=High, 1=Med, 2=Low — inverted from menu label order
- **Brightness** (0x1062): 0=Low, 1=Medium, 2=High — inverted from menu label order
- **Voice Guidance** (0x1073): 0=Off, 1=Manual, 2=Auto1, 3=Auto2. Earlier notes had Auto1 and Auto2 swapped. A TH-D75 with 2 stored showed Auto1 on 27 December 2026.
- **Backlight** (0x1060): CAT `LC` uses 0=manual 1=on 2=auto 3=auto-DC; blob matches
- **VOX order**: D74 was gain/delay/enabled; D75 is enabled/gain/delay (reordered!)

## Volatile Settings (NOT in clone blob)
- AF Gain (AG) — runtime only
- D-Star Active Slot (DS) — runtime only
- S-Meter (SM) — runtime only
- Squelch Status (BY) — runtime only
