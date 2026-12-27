// RadioSettings.swift — Radio, APRS and D-STAR settings stored in the memory image

import Foundation

/// Settings of the TH-D75. The places were checked against Kenwood's menu
/// order, a real TH-D75 file and a public map of the same memory.
struct RadioSettings: ImageSettings {

    // MARK: - Radio
    var beatShift: UInt8 = 0             // Menu 101: Type 1–8
    var txInhibit: Bool = false          // Menu 110
    var detectOutSelect: UInt8 = 0       // Menu 102
    var timeOutTimer: UInt8 = 0          // Menu 111
    var barAntenna: UInt8 = 1            // Menu 104, CAT BS
    var micSensitivity: UInt8 = 1        // Menu 112
    var wxAlert: Bool = false            // Menu 105
    var ssbHighCut: UInt8 = 0            // Menu 120, CAT SH 0
    var cwWidth: UInt8 = 0               // Menu 121, CAT SH 1
    var amHighCut: UInt8 = 0             // Menu 122, CAT SH 2
    var autoRepeaterShift: Bool = false  // Menu 141
    var callKey: UInt8 = 0               // Menu 142: 0=CALL 1=1750 Hz
    var toneBurstHold: Bool = false      // Menu 143

    /// Menu 100: the tuning range of each band A VFO, as a SettingEntry.
    var vfoLimits = [[UInt8]](repeating: Array(repeating: 0xFF, count: 8), count: VFOBand.limits.count)
    /// Menu 140: one for each of `VFOBand.offsets`, as a SettingEntry.
    var offsets = [[UInt8]](repeating: Array(repeating: 0, count: 4), count: VFOBand.offsets.count)
    /// Menu 103: one for each of `VFOBand.narrow`.
    var fmNarrow = [Bool](repeating: false, count: VFOBand.narrow.count)

    // MARK: - Scan
    var scanResumeAnalog: UInt8 = 0      // Menu 130
    var scanResumeDigital: UInt8 = 0     // Menu 131
    var scanTimeRestart: UInt8 = 0       // Menu 132: seconds, 1–10
    var scanCarrierRestart: UInt8 = 0    // Menu 133: seconds, 1–10
    var priorityScan: Bool = false       // Menu 134
    var scanAutoBacklight: Bool = false  // Menu 135
    var scanWeatherAuto: UInt8 = 0       // Menu 136

    // MARK: - VOX
    var voxEnabled: Bool = false         // Menu 150, CAT VX
    var voxGain: UInt8 = 0               // Menu 151, CAT VG: 0–9
    var voxDelay: UInt8 = 0              // Menu 152, CAT VD
    var voxTxOnBusy: Bool = false        // Menu 153

    // MARK: - DTMF
    var dtmfSpeed: UInt8 = 0             // Menu 160
    var dtmfNames = [String](repeating: "", count: 10)       // Menu 163: up to 16 characters
    var dtmfCodes = [String](repeating: "", count: 10)       // Menu 163: up to 16 tones
    var echoLinkNames = [String](repeating: "", count: 10)   // Menu 164: up to 8 characters
    var echoLinkCodes = [String](repeating: "", count: 10)   // Menu 164: up to 8 tones
    var dtmfPause: UInt8 = 0             // Menu 161
    var dtmfTxHold: Bool = false         // Menu 162

    // MARK: - CW, log and LED
    var cwPitch: UInt8 = 3               // Menu 170
    var cwReverse: Bool = false          // Menu 171
    var qsoLog: Bool = false             // Menu 180
    var ledControlRx: Bool = false       // Menu 181
    var ledControlFmRadio: Bool = false  // Menu 181

    // MARK: - Recall and recording
    var recallMethod: UInt8 = 0          // Menu 202
    var audioRecordingBand: UInt8 = 0    // Menu 302
    var audioTxMonitor: Bool = false     // Menu 311

    // MARK: - FM Radio
    var fmRadioEnabled: Bool = false     // Menu 700
    var fmRadioAutoMute: UInt8 = 0       // Menu 701: seconds, 1–10

    // MARK: - Display
    var displayBacklight: UInt8 = 0      // Menu 900, CAT LC
    var displayBacklightTimer: UInt8 = 0 // Menu 901: seconds, 3–60
    var displayBrightness: UInt8 = 0     // Menu 902
    var powerOnMessage: String = ""      // Menu 903
    var displaySingleBand: UInt8 = 0     // Menu 904
    var displayMeterType: UInt8 = 0      // Menu 905
    var displayBgColor: UInt8 = 0        // Menu 906
    var infoBacklight: UInt8 = 0         // Menu 907

    // MARK: - Audio
    var audioBalance: UInt8 = 4          // Menu 910
    var beep: Bool = true                // Menu 914
    var beepVolume: UInt8 = 0            // Menu 915
    var voiceGuidance: UInt8 = 0         // Menu 916
    var voiceGuidanceVolume: UInt8 = 0   // Menu 917
    var voiceGuidanceSpeed: UInt8 = 0    // Menu 918
    var callsignReadout: UInt8 = 0       // Menu 919
    var usbAudioOutputLevel: UInt8 = 0   // Menu 91A

    // MARK: - Power / Bluetooth
    var batterySaver: UInt8 = 0          // Menu 920
    var autoPowerOff: UInt8 = 0          // Menu 921
    var batteryCharging: UInt8 = 0       // Menu 923
    var btEnabled: Bool = false          // Menu 930, CAT BT
    var btAutoConnect: Bool = false      // Menu 936

    // MARK: - PF Keys
    var pf1Key: UInt8 = 0                // Menu 940
    var pf2Key: UInt8 = 0                // Menu 941
    var pf1MicKey: UInt8 = 0             // Menu 942
    var pf2MicKey: UInt8 = 0             // Menu 943
    var pf3MicKey: UInt8 = 0             // Menu 944
    var cursorShift: UInt8 = 0           // Menu 945

    // MARK: - Lock
    var dtmfLock: Bool = false           // Menu 961
    var micLock: Bool = false            // Menu 962
    var volumeLock: Bool = false         // Menu 963

    // MARK: - Units
    var speedUnit: UInt8 = 0             // Menu 970
    var altitudeUnit: UInt8 = 0          // Menu 971
    var tempUnit: UInt8 = 0              // Menu 972
    var latLongUnit: UInt8 = 0           // Menu 973
    var gridSquare: UInt8 = 0            // Menu 974

    // MARK: - Interface
    var usbFunction: UInt8 = 0           // Menu 980
    var pcOutputGpsInterface: UInt8 = 0  // Menu 981
    var pcOutputAprsInterface: UInt8 = 0 // Menu 982
    var kissInterface: UInt8 = 0         // Menu 983
    var dvDrInterface: UInt8 = 0         // Menu 984
    var language: UInt8 = 0              // Menu 990

    // MARK: - Per band (CAT PC, SQ, RA, DL)
    var aBandTxPower: UInt8 = 0
    var bBandTxPower: UInt8 = 0
    var aBandSquelch: UInt8 = 0          // 0–5
    var bBandSquelch: UInt8 = 0          // 0–5
    var aBandAttenuator: Bool = false
    var dualBandMode: UInt8 = 0          // 0=dual 1=single

    // MARK: - Memory groups
    var groupNames = [String](repeating: "", count: GROUP_COUNT)   // Menu 201
    /// Menu 203: the linked groups in order. 0xFF is an empty entry.
    var groupLinks = [UInt8](repeating: 0xFF, count: GROUP_COUNT)

    // MARK: - GPS
    var gpsEnabled: Bool = false         // Menu 400
    var positionAmbiguity: UInt8 = 0     // Menu 402
    var gpsOperatingMode: UInt8 = 0      // Menu 403
    var gpsBatterySaver: UInt8 = 0       // Menu 404
    var gpsPCOutput: Bool = false        // Menu 405
    var gpsOutputSentences: UInt8 = 0    // Menu 406, one bit each: GGA GLL GSA GSV RMC VTG
    var trackLog: Bool = false           // Menu 410
    var trackLogMethod: UInt8 = 0        // Menu 412
    var trackLogInterval: UInt16 = 10    // Menu 413: seconds, 2–1800
    var trackLogDistance: UInt16 = 1     // Menu 414: hundredths, 1–999
    var positionSelected: UInt8 = 5      // Menu 401: 0–4 a stored position, 5 = GPS
    var positions = [StoredPosition](repeating: StoredPosition(), count: 5)   // Menu 401

    // MARK: - Equalizer. Stored so that 9 is 0 dB.
    var rxEqualizer: Bool = false        // Menu 911
    var txEqualizerFM: Bool = false      // Menu 911, for FM and NFM
    var txEqualizerDV: Bool = false      // Menu 911
    var txEqualizerLevels = [UInt8](repeating: 9, count: 4)   // Menu 912: 0–12
    var rxEqualizerLevels = [UInt8](repeating: 9, count: 5)   // Menu 913: 0–18

    // MARK: - Names, codes and locks
    var bluetoothName: String = ""       // Menu 935
    var secretAccessCode: String = ""    // Menu 946: three digits
    var timeZone: UInt8 = 56             // Menu 950: quarter hours from UTC-14:00
    var keyLockKeys: Bool = false        // Menu 960
    var keyLockFrequency: Bool = false   // Menu 960
    var dvGatewayInterface: UInt8 = 0    // Menu 985

    static let positionOptions = (1...5).map { "My Position \($0)" } + ["GPS"]

    static var places: [SettingPlace<RadioSettings>] {
        menuPlaces + groupPlaces + gpsPlaces + equalizerPlaces + listPlaces
    }

    func write(to image: inout Data) {
        let current = RadioSettings(from: image)
        writePlaces(to: &image)
        for (i, band) in VFOBand.offsets.enumerated() where offsets[i] != current.offsets[i] {
            band.setOffset(offsets[i], in: &image)
        }
        for (i, band) in VFOBand.narrow.enumerated() where fmNarrow[i] != current.fmNarrow[i] {
            band.setNarrow(fmNarrow[i], in: &image)
        }
    }

    private static var groupPlaces: [SettingPlace<RadioSettings>] {
        (0..<GROUP_COUNT).flatMap { i -> [SettingPlace<RadioSettings>] in
            [.text(\.groupNames[i], NAMES_OFFSET + (GROUP_NAME_OFFSET + i) * NAME_LENGTH, length: NAME_LENGTH),
             .byte(\.groupLinks[i], 0x10A0 + i)]
        }
    }

    private static var gpsPlaces: [SettingPlace<RadioSettings>] {
        [
            .flag(\.gpsEnabled, 0x1100),
            .byte(\.positionAmbiguity, 0x1101),
            .byte(\.gpsOperatingMode, 0x1102),
            .byte(\.gpsBatterySaver, 0x1103),
            .flag(\.gpsPCOutput, 0x1104),
            .lowBits(\.gpsOutputSentences, 0x1105, mask: 0x3F),
            .flag(\.trackLog, 0x1106),
            .byte(\.trackLogMethod, 0x1108),
            .word(\.trackLogInterval, 0x1110),
            .word(\.trackLogDistance, 0x1112),
            .byte(\.positionSelected, 0x11C0),
        ] + (0..<5).flatMap { i -> [SettingPlace<RadioSettings>] in
            let start = 0x1120 + i * 0x20
            return [
                .bytes(\.positions[i].altitude, start, mask: SettingEntry.altitude.mask),
                .bytes(\.positions[i].position, start + 4, mask: SettingEntry.position.mask),
                .text(\.positions[i].name, start + 14, length: StoredPosition.nameLength),
            ]
        }
    }

    private static var listPlaces: [SettingPlace<RadioSettings>] {
        (0..<10).flatMap { i -> [SettingPlace<RadioSettings>] in
            [.text(\.dtmfCodes[i], 0x0040 + 16 * i, length: 16), .text(\.dtmfNames[i], 0x0100 + 16 * i, length: 16),
             .text(\.echoLinkCodes[i], 0x0200 + 8 * i, length: 8), .text(\.echoLinkNames[i], 0x0250 + 8 * i, length: 8)]
        } + VFOBand.limits.indices.map {
            .bytes(\.vfoLimits[$0], 0x0750 + 8 * $0, mask: SettingEntry.megahertz(VFOBand.limits[$0].range).mask)
        }
    }

    private static var equalizerPlaces: [SettingPlace<RadioSettings>] {
        let switches: [SettingPlace<RadioSettings>] = [
            .bit(\.rxEqualizer, 0x1067, mask: 0x01),
            .bit(\.txEqualizerFM, 0x1067, mask: 0x02),
            .bit(\.txEqualizerDV, 0x1067, mask: 0x04),
        ]
        let tx = (0..<4).map { SettingPlace<RadioSettings>.byte(\.txEqualizerLevels[$0], 0x1068 + $0) }
        let rx = (0..<5).map { SettingPlace<RadioSettings>.byte(\.rxEqualizerLevels[$0], 0x106C + $0) }
        return switches + tx + rx
    }

    private static var menuPlaces: [SettingPlace<RadioSettings>] {
        [
            .byte(\.aBandTxPower, 0x0359),
            .byte(\.aBandSquelch, 0x035B),
            .flag(\.aBandAttenuator, 0x035C),
            .byte(\.bBandTxPower, 0x0369),
            .byte(\.bBandSquelch, 0x036B),
            .byte(\.dualBandMode, 0x0396),

            .byte(\.beatShift, 0x1000),
            .flag(\.txInhibit, 0x1001),
            .byte(\.detectOutSelect, 0x1002),
            .byte(\.timeOutTimer, 0x1003),
            .byte(\.barAntenna, 0x1005),
            .byte(\.micSensitivity, 0x1006),
            .flag(\.wxAlert, 0x1007),
            .byte(\.ssbHighCut, 0x1008),
            .byte(\.cwWidth, 0x1009),
            .byte(\.amHighCut, 0x100A),
            .byte(\.scanResumeAnalog, 0x100C),
            .byte(\.scanResumeDigital, 0x100D),
            .byte(\.scanTimeRestart, 0x100E),
            .byte(\.scanCarrierRestart, 0x100F),
            .flag(\.priorityScan, 0x1011),
            .flag(\.scanAutoBacklight, 0x1012),
            .byte(\.scanWeatherAuto, 0x1013),
            .flag(\.autoRepeaterShift, 0x1018),
            .byte(\.callKey, 0x1019),
            .flag(\.toneBurstHold, 0x101A),
            .flag(\.voxEnabled, 0x101B),
            .byte(\.voxGain, 0x101C),
            .byte(\.voxDelay, 0x101D),
            .flag(\.voxTxOnBusy, 0x101E),
            .byte(\.dtmfSpeed, 0x101F),
            .byte(\.dtmfPause, 0x1020),
            .flag(\.dtmfTxHold, 0x1021),
            .byte(\.cwPitch, 0x1024),
            .flag(\.cwReverse, 0x1026),
            .flag(\.qsoLog, 0x1027),
            .bit(\.ledControlRx, 0x1028, mask: 0x01),
            .bit(\.ledControlFmRadio, 0x1028, mask: 0x02),
            .byte(\.recallMethod, 0x1030),
            .byte(\.audioRecordingBand, 0x1031),
            .flag(\.audioTxMonitor, 0x1032),
            .flag(\.fmRadioEnabled, 0x1040),
            .byte(\.fmRadioAutoMute, 0x1041),

            .byte(\.displayBacklight, 0x1060),
            .byte(\.displayBacklightTimer, 0x1061),
            .byte(\.displayBrightness, 0x1062),
            .byte(\.displaySingleBand, 0x1063),
            .byte(\.displayMeterType, 0x1064),
            .byte(\.displayBgColor, 0x1065),
            .byte(\.audioBalance, 0x1066),
            .flag(\.beep, 0x1071),
            .byte(\.beepVolume, 0x1072),
            .byte(\.voiceGuidance, 0x1073),
            .byte(\.voiceGuidanceVolume, 0x1074),
            .byte(\.usbAudioOutputLevel, 0x1075),
            .byte(\.batterySaver, 0x1076),
            .byte(\.autoPowerOff, 0x1077),
            .flag(\.btEnabled, 0x1078),
            .flag(\.btAutoConnect, 0x1079),
            .byte(\.pf1Key, 0x107A),
            .byte(\.pf2Key, 0x107B),
            .byte(\.pf1MicKey, 0x107C),
            .byte(\.pf2MicKey, 0x107D),
            .byte(\.pf3MicKey, 0x107E),
            .byte(\.cursorShift, 0x107F),
            .text(\.secretAccessCode, 0x1080, length: 3),
            .byte(\.timeZone, 0x1083),
            .bit(\.keyLockKeys, 0x1084, mask: 0x01),
            .bit(\.keyLockFrequency, 0x1084, mask: 0x02),
            .flag(\.dtmfLock, 0x1085),
            .flag(\.micLock, 0x1086),
            .flag(\.volumeLock, 0x1087),
            .byte(\.speedUnit, 0x1088),
            .byte(\.altitudeUnit, 0x1089),
            .byte(\.tempUnit, 0x108A),
            .byte(\.latLongUnit, 0x108B),
            .byte(\.gridSquare, 0x108C),
            .byte(\.usbFunction, 0x108D),
            .byte(\.pcOutputGpsInterface, 0x108E),
            .byte(\.pcOutputAprsInterface, 0x108F),
            .byte(\.kissInterface, 0x1090),
            .byte(\.dvDrInterface, 0x1091),
            .byte(\.language, 0x1092),
            .byte(\.dvGatewayInterface, 0x1093),
            .byte(\.batteryCharging, 0x1094),
            .byte(\.callsignReadout, 0x1095),
            .byte(\.infoBacklight, 0x1096),
            .byte(\.voiceGuidanceSpeed, 0x1097),
            .text(\.powerOnMessage, 0x10C0, length: 16),
            .text(\.bluetoothName, 0x10D0, length: 19),
        ]
    }
}

extension RadioSettings {
    init(from image: Data) {
        self.init()
        readPlaces(from: image)
        offsets = VFOBand.offsets.map { $0.offset(in: image) }
        fmNarrow = VFOBand.narrow.map { $0.isNarrow(in: image) }
    }
}

// MARK: - Option label tables

extension RadioSettings {
    static let positionAmbiguityOptions = ["Off", "1 digit", "2 digits", "3 digits", "4 digits"]
    static let gpsOperatingModeOptions = ["Normal", "GPS Receiver"]
    static let gpsBatterySaverOptions = ["Off", "1 min", "2 min", "4 min", "8 min", "Auto"]
    static let trackLogMethodOptions = ["Time", "Distance", "Beacon"]
    /// Menu 406: one bit each, the first in bit 0.
    static let gpsOutputSentenceNames = ["GPGGA", "GPGLL", "GPGSA", "GPGSV", "GPRMC", "GPVTG"]
    static let equalizerBands        = ["0.4 kHz", "0.8 kHz", "1.6 kHz", "3.2 kHz", "6.4 kHz"]
    static let txEqualizerOptions    = decibels(0...12)
    static let rxEqualizerOptions    = decibels(0...18)
    private static func decibels(_ stored: ClosedRange<UInt8>) -> [SettingOption] {
        stored.map { SettingOption(value: $0, name: $0 > 9 ? "+\($0 - 9) dB" : $0 == 9 ? "0 dB" : "-\(9 - $0) dB") }
    }
    /// Quarter hours from UTC-14:00. UTC-0:15 to UTC-0:45 are stored in
    /// another way and are not used anywhere, so they are left out.
    static let timeZoneOptions: [SettingOption] = ((8...52).map { $0 } + (56...112).map { $0 }).map { stored in
        let minutes = (stored - 56) * 15
        return SettingOption(value: UInt8(stored), name: String(format: "UTC%@%d:%02d", minutes < 0 ? "-" : "+",
                                                                 abs(minutes) / 60, abs(minutes) % 60))
    }

    /// What to know when the radio's time zone is not the Mac's: GPS and the NTP
    /// server give UTC, and the radio turns it into local time with this setting.
    /// It has no daylight saving time.
    static func timeZoneAdvice(_ stored: UInt8, zone: TimeZone = .current, at date: Date = Date()) -> String? {
        let mac = UInt8(clamping: zone.secondsFromGMT(for: date) / 900 + 56)
        guard mac != stored, let name = timeZoneOptions.first(where: { $0.value == mac })?.name else { return nil }
        return "This Mac is at \(name) now. Choose that time zone too, or GPS or the NTP server will change the radio’s clock again."
    }

    /// Menu 203 as one switch for each group. Turning one on adds it after the
    /// others, and turning it off closes the gap.
    func isGroupLinked(_ group: Int) -> Bool { groupLinks.contains(UInt8(group)) }
    mutating func setGroup(_ group: Int, linked: Bool) {
        guard linked != isGroupLinked(group) else { return }
        var linkedGroups = groupLinks.filter { $0 != 0xFF && $0 != UInt8(group) }
        if linked { linkedGroups.append(UInt8(group)) }
        groupLinks = (0..<GROUP_COUNT).map { $0 < linkedGroups.count ? linkedGroups[$0] : 0xFF }
    }

    static let ssbHighCutOptions     = ["2.2 kHz", "2.4 kHz", "2.6 kHz", "2.8 kHz", "3.0 kHz"]
    static let cwWidthOptions        = ["0.3 kHz", "0.5 kHz", "1.0 kHz", "1.5 kHz", "2.0 kHz"]
    static let amHighCutOptions      = ["3.0 kHz", "4.5 kHz", "6.0 kHz", "7.5 kHz"]
    static let timeOutTimerOptions   = ["0.5 min", "1.0 min", "1.5 min", "2.0 min", "2.5 min", "3.0 min", "3.5 min", "4.0 min", "4.5 min", "5.0 min", "10.0 min"]
    static let micSensOptions        = ["High", "Medium", "Low"]
    static let scanResumeOptions     = ["Time", "Carrier", "Seek"]
    static let callKeyOptions        = ["CALL", "1750 Hz"]
    static let voxDelayOptions       = ["250 ms", "500 ms", "750 ms", "1000 ms", "1500 ms", "2000 ms", "3000 ms"]
    static let dtmfSpeedOptions      = ["50 ms", "100 ms", "150 ms"]
    static let dtmfPauseOptions      = ["100 ms", "250 ms", "500 ms", "750 ms", "1000 ms", "1500 ms", "2000 ms"]
    static let cwPitchOptions        = ["400 Hz", "500 Hz", "600 Hz", "700 Hz", "800 Hz", "900 Hz", "1000 Hz"]
    static let recallOptions         = ["All Bands", "Current Band"]
    static let recordingBandOptions  = ["A Band", "B Band"]
    static let backlightOptions      = ["Manual", "On", "Auto", "Auto (DC-IN)"]
    static let brightnessOptions     = ["Low", "Medium", "High"]
    static let singleBandDisplayOptions = ["Off", "GPS (Altitude)", "GPS (GS)", "Date", "Demodulation Mode"]
    static let meterTypeOptions      = ["Type 1", "Type 2", "Type 3"]
    static let bgColorOptions        = ["Black", "White"]
    static let infoBacklightOptions  = ["Off", "LCD", "LCD+Key"]
    static let beepVolumeOptions     = ["VOL Link", "Level 1", "Level 2", "Level 3", "Level 4", "Level 5", "Level 6", "Level 7"]
    static let voiceGuidanceOptions  = ["Off", "Manual", "Auto1", "Auto2"]
    static let voiceGuidanceVolumeOptions = ["VOL Link", "Level 1", "Level 2", "Level 3", "Level 4", "Level 5", "Level 6", "Level 7"]
    static let vgSpeedOptions        = ["Speed 1", "Speed 2", "Speed 3", "Speed 4"]
    static let callsignReadoutOptions = ["Standard", "Full Phonetics", "Suffix Phonetics"]
    static let batterySaverOptions   = ["Off", "0.2 sec", "0.4 sec", "0.6 sec", "0.8 sec", "1.0 sec", "2.0 sec", "3.0 sec", "4.0 sec", "5.0 sec"]
    static let autoPowerOffOptions   = ["Off", "15 min", "30 min", "60 min"]
    static let txPowerOptions        = ["High", "Medium", "Low", "EL (Extra Low)"]
    static let speedUnitOptions      = ["mi/h, mile", "km/h, km", "knots, nautical mile"]
    static let altUnitOptions        = ["Feet, inch", "Meters, mm"]
    static let tempUnitOptions       = ["Fahrenheit (°F)", "Celsius (°C)"]
    static let latLonOptions         = ["dd mm.mm", "dd mm ss.s"]
    static let gridSquareOptions     = ["Maidenhead Grid", "SAR Grid (CONV)", "SAR Grid (CELL)"]
    static let languageOptions       = ["English", "Japanese"]
    static let battChargingOptions   = ["Off", "On"]
    static let beatShiftOptions      = (1...8).map { "Type \($0)" }
    // 60 min is 3: set on a TH-D75 (firmware 1.03) and read back. CHIRP has 4,
    // which that radio keeps but shows as Off.
    static let weatherScanOptions    = ["Off", "15 min", "30 min", "60 min"]
    static let balanceOptions        = [
        "A 100, B 0", "A 100, B 25", "A 100, B 50", "A 100, B 75", "A 100, B 100 (Equal)",
        "A 75, B 100", "A 50, B 100", "A 25, B 100", "A 0, B 100", "Operation Band Only",
    ]
    static let cursorShiftOptions    = ["Off", "1.0 sec", "1.5 sec", "2.0 sec"]

    /// Functions that every PF key can have. The stored numbers have gaps.
    private static let commonKeyOptions = [
        SettingOption(value: 0, name: "Recording"),
        SettingOption(value: 1, name: "Voice Message 1"),
        SettingOption(value: 2, name: "Voice Message 2"),
        SettingOption(value: 3, name: "Voice Message 3"),
        SettingOption(value: 4, name: "Voice Message 4"),
        SettingOption(value: 6, name: "Voice Guidance"),
        SettingOption(value: 7, name: "Battery Level"),
        SettingOption(value: 8, name: "VOX"),
        SettingOption(value: 9, name: "Group Name"),
        SettingOption(value: 10, name: "Balance"),
        SettingOption(value: 11, name: "GPS"),
        SettingOption(value: 12, name: "Track Log"),
        SettingOption(value: 13, name: "SQL"),
        SettingOption(value: 14, name: "SHIFT"),
        SettingOption(value: 15, name: "STEP"),
        SettingOption(value: 16, name: "LOW"),
        SettingOption(value: 17, name: "Key Lock"),
        SettingOption(value: 18, name: "Lockout"),
        SettingOption(value: 19, name: "M>V"),
        SettingOption(value: 20, name: "T.SEL"),
        SettingOption(value: 21, name: "NEW"),
        SettingOption(value: 22, name: "Voice Alert"),
        SettingOption(value: 24, name: "LCD Brightness"),
        SettingOption(value: 27, name: "DTMF CH0"),
        SettingOption(value: 28, name: "EchoLink CH0"),
        SettingOption(value: 29, name: "1750 Hz Tone"),
    ]
    /// Menus 940 and 941.
    static let pfKeyOptions = commonKeyOptions + [SettingOption(value: 30, name: "M.IN")]
    /// Menus 942 to 944.
    static let micKeyOptions = commonKeyOptions + [
        SettingOption(value: 31, name: "Screen Capture"),
        SettingOption(value: 32, name: "MODE"),
        SettingOption(value: 33, name: "MENU"),
        SettingOption(value: 34, name: "A/B"),
        SettingOption(value: 35, name: "VFO"),
        SettingOption(value: 36, name: "MR"),
        SettingOption(value: 37, name: "CALL"),
        SettingOption(value: 38, name: "MSG"),
        SettingOption(value: 39, name: "LIST"),
        SettingOption(value: 40, name: "BCON"),
        SettingOption(value: 41, name: "REV"),
        SettingOption(value: 42, name: "TONE"),
        SettingOption(value: 44, name: "MHz"),
        SettingOption(value: 45, name: "MARK"),
        SettingOption(value: 46, name: "DUAL"),
        SettingOption(value: 47, name: "APRS"),
        SettingOption(value: 48, name: "OBJ"),
        SettingOption(value: 49, name: "ATT"),
        SettingOption(value: 50, name: "FINE"),
        SettingOption(value: 51, name: "POS"),
        SettingOption(value: 52, name: "BAND"),
        SettingOption(value: 53, name: "MONI"),
        SettingOption(value: 54, name: "UP"),
        SettingOption(value: 55, name: "DOWN"),
    ]
    static let detectOutOptions      = ["AF Output", "IF Output", "Detect Output"]
    static let usbFunctionOptions    = ["COM + AF/IF Output", "Mass Storage"]
    static let usbBtInterfaceOptions = ["USB", "Bluetooth"]
    static let usbAudioOutputLevelOptions = ["Level 1", "Level 2", "Level 3", "Level 4", "Level 5", "Level 6", "Level 7"]
}

// MARK: - MemoryMap integration

extension MemoryMap {
    func radioSettings() -> RadioSettings {
        RadioSettings(from: raw)
    }

    func setRadioSettings(_ settings: RadioSettings) {
        settings.write(to: &raw)
    }
}

// MARK: - APRS Settings

/// One of the five positions in Menu 401.
struct StoredPosition: Equatable {
    static let nameLength = 8

    var name = ""
    /// Stored as SettingEntry.position and SettingEntry.altitude.
    var position = [UInt8](repeating: 0, count: 9)
    var altitude = [UInt8](repeating: 0, count: 4)
}

/// One of the three objects in Menu 516.
struct APRSObject: Equatable {
    static let nameLength = 9
    static let commentLength = 42

    var name: String = ""
    /// Stored as SettingEntry.position.
    var position = [UInt8](repeating: 0, count: 9)
    var type: UInt8 = 0
    var method: UInt8 = 0
    var symbolTable = UInt8(ascii: "/")
    var symbolCode = UInt8(ascii: "E")
    var comment: String = ""

    static let typeOptions = ["Live Object", "Killed Object", "Live Item", "Killed Item"]
    static let methodOptions = ["Off", "Temporary", "Auto (15 min)", "Auto (30 min)", "Auto (60 min)"]
    static let symbolTableOptions = [SettingOption(value: UInt8(ascii: "/"), name: "Primary (/)"),
                                     SettingOption(value: UInt8(ascii: "\\"), name: "Alternate (\\)")]
        + "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ".utf8.map {
            SettingOption(value: $0, name: "Alternate with \(String(UnicodeScalar($0)))")
        }
}

struct APRSSettings: ImageSettings {

    // MARK: - Basic Settings (Menus 500–509)
    var myCallsign: String = ""          // Menu 500: up to 6 characters
    var mySSID: UInt8 = 0                // Menu 500: 0–15
    var symbolTable: UInt8 = 0           // Menu 501: 0='/' 1='\'
    var symbolCode: UInt8 = 0x3E         // Menu 501
    var positionComment: UInt8 = 0       // Menu 502
    var statusText1: String = ""         // Menu 503: up to 42 characters
    var statusTxRate1: UInt8 = 0
    var statusText2: String = ""
    var statusTxRate2: UInt8 = 0
    var statusText3: String = ""
    var statusTxRate3: UInt8 = 0
    var statusText4: String = ""
    var statusTxRate4: UInt8 = 0
    var statusText5: String = ""
    var statusTxRate5: UInt8 = 0
    var statusTextMessageSelected: UInt8 = 0  // Menu 503: 0–4, the text in use
    var pathType: UInt8 = 0              // Menu 504
    var pathWide1_1: Bool = true         // Menu 504, for New-N
    var pathTotalHops: UInt8 = 1         // Menu 504, for New-N: 0–7
    var dataSpeed: UInt8 = 0             // Menu 505, CAT AS
    var dataBand: UInt8 = 0              // Menu 506
    var dcdSense: UInt8 = 0              // Menu 507
    var txDelay: UInt8 = 2               // Menu 508
    var aprsLockFreq: Bool = false       // Menu 509
    var aprsLockPTT: Bool = false        // Menu 509
    var aprsLockKey: Bool = false        // Menu 509

    // MARK: - Beacon TX Control (Menus 510–515)
    var beaconMode: UInt8 = 0            // Menu 510, CAT PT
    var beaconInterval: UInt8 = 1        // Menu 511
    var decayAlgorithm: Bool = false     // Menu 512
    var propPathing: Bool = false        // Menu 513
    var beaconIncludeSpeed: Bool = false // Menu 514
    var beaconIncludeAlt: Bool = false   // Menu 515

    // MARK: - SmartBeaconing (Menus 530–535)
    var smartBeaconingLow: UInt8 = 5     // Menu 530: 2–30
    var smartBeaconingHigh: UInt8 = 70   // Menu 530: 2–90
    var smartBeaconingSlowRate: UInt8 = 30   // Menu 531: 1–100 min
    var smartBeaconingFastRate: UInt8 = 120  // Menu 532: 10–180 sec
    var smartBeaconingTurnAngle: UInt8 = 28  // Menu 533: 5–90 degrees
    var smartBeaconingTurnSlope: UInt8 = 26  // Menu 534: 1–255
    var smartBeaconingTurnTime: UInt8 = 60   // Menu 535: 5–180 sec

    // MARK: - Packet path (Menu 504), for Relay, Region and Others
    var pathRelay: Bool = true
    var pathRelayHops: UInt8 = 1         // 0–7
    var pathRegionName: String = ""      // up to 5 characters
    var pathRegionHops: UInt8 = 1        // 0–7
    /// Others 1 to 3: digipeater callsigns, separated by commas.
    var pathOthers = [String](repeating: "", count: 3)
    static let pathOthersLengths = [79, 29, 29]

    // MARK: - Objects (Menu 516)
    var objects = [APRSObject](repeating: APRSObject(), count: 3)
    var objectSelected: UInt8 = 0        // 0–2, the object in use

    // MARK: - QSY (Menus 520–523)
    var qsyInStatus: Bool = false        // Menu 520
    var qsyToneNarrow: Bool = false      // Menu 521
    var qsyShiftOffset: Bool = false     // Menu 522
    var qsyLimit: UInt8 = 0              // Menu 523: tens of miles, km or nm, 0 = off

    // MARK: - Waypoint and packet filter (Menus 540–551)
    var waypointFormat: UInt8 = 0        // Menu 540
    var waypointLength: UInt8 = 6        // Menu 541: 6–9 characters
    var waypointOutput: UInt8 = 0        // Menu 542
    var positionLimit: UInt8 = 0         // Menu 550: as the QSY limit
    var filterTypes: UInt8 = 0x7F        // Menu 551, one bit each

    // MARK: - Messages (Menus 560–564)
    var userPhrases = [String](repeating: "", count: 20)   // Menu 560: up to 32 characters
    var autoReply: Bool = false          // Menu 561
    var autoReplyTo: String = ""         // Menu 562
    var autoReplyDelay: UInt8 = 1        // Menu 563
    var autoReplyText: String = ""       // Menu 564: up to 50 characters

    // MARK: - Notification (Menus 570–575)
    var rxBeep: UInt8 = 0                // Menu 570
    var txBeep: Bool = false             // Menu 571
    var specialCall: String = ""         // Menu 572
    var displayArea: UInt8 = 0           // Menu 573
    var interruptTime: UInt8 = 0         // Menu 574
    var aprsVoice: Bool = false          // Menu 575

    // MARK: - Digipeat (Menus 580–588)
    var digipeatMyCall: Bool = false     // Menu 580
    var uiCheck: UInt8 = 28              // Menu 581: seconds, 0–250
    var uiDigipeat: Bool = false         // Menu 582
    var uiDigiAliases: String = ""       // Menu 583: up to 4, separated by commas
    var uiFlood: Bool = false            // Menu 584
    var uiFloodAlias: String = ""        // Menu 585
    var uiFloodSubstitution: UInt8 = 2   // Menu 586
    var uiTrace: Bool = false            // Menu 587
    var uiTraceAlias: String = ""        // Menu 588

    // MARK: - Others (Menus 590–595)
    var pcOutput: UInt8 = 0              // Menu 590
    var network: UInt8 = 0               // Menu 591
    var altnetAddress: String = ""       // Menu 591, for Altnet
    var voiceAlert: UInt8 = 0            // Menu 592
    var voiceAlertTone: UInt8 = 12       // Menu 593
    var messageGroups: String = ""       // Menu 594: up to 6, separated by commas
    var bulletinGroups: String = ""      // Menu 595: up to 6, separated by commas

    /// Longest status text the radio takes.
    static let statusTextLength = 42

    static var places: [SettingPlace<APRSSettings>] {
        basicPlaces + objectPlaces + packetPlaces + messagePlaces + digipeatPlaces
    }

    private static var objectPlaces: [SettingPlace<APRSSettings>] {
        [.byte(\.objectSelected, 0x19C0)] + (0..<3).flatMap { i -> [SettingPlace<APRSSettings>] in
            let start = 0x1900 + i * 0x40
            return [
                .bytes(\.objects[i].position, start, mask: SettingEntry.position.mask),
                .text(\.objects[i].name, start + 9, length: APRSObject.nameLength),
                .byte(\.objects[i].type, start + 18),
                .byte(\.objects[i].method, start + 19),
                .byte(\.objects[i].symbolTable, start + 20),
                .byte(\.objects[i].symbolCode, start + 21),
                .text(\.objects[i].comment, start + 22, length: APRSObject.commentLength),
            ]
        }
    }

    private static var packetPlaces: [SettingPlace<APRSSettings>] {
        [
            .flag(\.qsyInStatus, 0x1361),
            .flag(\.qsyToneNarrow, 0x1362),
            .flag(\.qsyShiftOffset, 0x1363),
            .byte(\.qsyLimit, 0x1364),
            .byte(\.waypointFormat, 0x1213),
            .byte(\.waypointLength, 0x1214),
            .byte(\.waypointOutput, 0x1215),
            .byte(\.positionLimit, 0x1365),
            .lowBits(\.filterTypes, 0x1366, mask: 0x7F),
            .flag(\.pathRelay, 0x1378),
            .byte(\.pathRelayHops, 0x1379),
            .text(\.pathRegionName, 0x137A, length: 5),
            .byte(\.pathRegionHops, 0x137F),
            .text(\.pathOthers[0], 0x1380, length: pathOthersLengths[0]),
            .text(\.pathOthers[1], 0x13CF, length: pathOthersLengths[1]),
            .text(\.pathOthers[2], 0x1400, length: pathOthersLengths[2]),
            .byte(\.pcOutput, 0x1216),
            .byte(\.network, 0x1460),
            .text(\.altnetAddress, 0x1461, length: 6),
        ]
    }

    private static var messagePlaces: [SettingPlace<APRSSettings>] {
        let phrases = (0..<20).map {
            SettingPlace<APRSSettings>.text(\.userPhrases[$0], 0x1500 + $0 * 32, length: userPhraseLength)
        }
        return phrases + [
            .flag(\.autoReply, 0x14B0),
            .byte(\.autoReplyDelay, 0x14B1),
            .text(\.autoReplyText, 0x14B2, length: 67),
            .text(\.autoReplyTo, 0x14F5, length: 9),
            .byte(\.rxBeep, 0x185E),
            .flag(\.txBeep, 0x185F),
            .text(\.specialCall, 0x1860, length: 9),
            .byte(\.displayArea, 0x1869),
            .byte(\.interruptTime, 0x186A),
            .flag(\.aprsVoice, 0x1219),
            .byte(\.voiceAlert, 0x121A),
            .byte(\.voiceAlertTone, 0x121B),
            .text(\.messageGroups, 0x1800, length: 59),
            .text(\.bulletinGroups, 0x183B, length: 35),
        ]
    }

    private static var digipeatPlaces: [SettingPlace<APRSSettings>] {
        [
            .flag(\.digipeatMyCall, 0x146C),
            .byte(\.uiCheck, 0x146D),
            .flag(\.uiDigipeat, 0x146E),
            .text(\.uiDigiAliases, 0x146F, length: 39),
            .flag(\.uiTrace, 0x14A0),
            .text(\.uiTraceAlias, 0x14A1, length: 5),
            .flag(\.uiFlood, 0x14A6),
            .text(\.uiFloodAlias, 0x14A7, length: 5),
            .byte(\.uiFloodSubstitution, 0x14AC),
        ]
    }

    private static var basicPlaces: [SettingPlace<APRSSettings>] {
        [
            .bit(\.aprsLockFreq, 0x120A, mask: 0x01),
            .bit(\.aprsLockPTT, 0x120A, mask: 0x02),
            .bit(\.aprsLockKey, 0x120A, mask: 0x04),
            .byte(\.dataBand, 0x120B),
            .byte(\.dataSpeed, 0x120C),
            .byte(\.dcdSense, 0x120D),
            .byte(\.txDelay, 0x120F),
            .flag(\.beaconIncludeSpeed, 0x1220),
            .flag(\.beaconIncludeAlt, 0x1221),
            .byte(\.positionComment, 0x1222),
            .byte(\.statusTextMessageSelected, 0x122F),

            // The TX rate follows the text. There is a gap before the fifth.
            .text(\.statusText1, 0x1230, length: statusTextLength),
            .byte(\.statusTxRate1, 0x1230 + statusTextLength),
            .text(\.statusText2, 0x1260, length: statusTextLength),
            .byte(\.statusTxRate2, 0x1260 + statusTextLength),
            .text(\.statusText3, 0x1290, length: statusTextLength),
            .byte(\.statusTxRate3, 0x1290 + statusTextLength),
            .text(\.statusText4, 0x12C0, length: statusTextLength),
            .byte(\.statusTxRate4, 0x12C0 + statusTextLength),
            .text(\.statusText5, 0x1300, length: statusTextLength),
            .byte(\.statusTxRate5, 0x1300 + statusTextLength),

            .byte(\.symbolCode, 0x1368),
            .byte(\.beaconMode, 0x136A),
            .byte(\.beaconInterval, 0x136B),
            .flag(\.decayAlgorithm, 0x136C),
            .flag(\.propPathing, 0x136D),
            .byte(\.smartBeaconingLow, 0x136E),
            .byte(\.smartBeaconingHigh, 0x136F),
            .byte(\.smartBeaconingSlowRate, 0x1370),
            .byte(\.smartBeaconingFastRate, 0x1371),
            .byte(\.smartBeaconingTurnAngle, 0x1372),
            .byte(\.smartBeaconingTurnSlope, 0x1373),
            .byte(\.smartBeaconingTurnTime, 0x1374),
            .byte(\.pathType, 0x1375),
            .flag(\.pathWide1_1, 0x1376),
            .byte(\.pathTotalHops, 0x1377),
        ]
    }

    private static let callsignPlace = 0x1200
    private static let symbolTablePlace = 0x1367
}

extension APRSSettings {
    init(from image: Data) {
        self.init()
        readPlaces(from: image)
        symbolTable = image.uint8(at: Self.symbolTablePlace) == UInt8(ascii: "\\") ? 1 : 0

        // Six characters for the callsign, then "-7" for SSID 7. Zero bytes
        // fill the callsign up, so leave them out before looking for the "-".
        let field = (0..<9).map { image.uint8(at: Self.callsignPlace + $0) }
            .filter { $0 != 0x00 && $0 != 0xFF }
        let parts = (String(bytes: field, encoding: .ascii) ?? "")
            .split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        myCallsign = parts.first.map(String.init) ?? ""
        mySSID = parts.count > 1 ? UInt8(parts[1]) ?? 0 : 0
    }

    func write(to image: inout Data) {
        let current = APRSSettings(from: image)
        writePlaces(to: &image)
        if symbolTable != current.symbolTable {
            image.setUInt8(symbolTable == 1 ? UInt8(ascii: "\\") : UInt8(ascii: "/"), at: Self.symbolTablePlace)
        }
        if myCallsign != current.myCallsign || mySSID != current.mySSID {
            image.setSettingText(myCallsign, at: Self.callsignPlace, length: 6)
            image.setSettingText(mySSID > 0 ? "-\(mySSID)" : "", at: Self.callsignPlace + 6, length: 3)
        }
    }
}

extension APRSSettings {
    static let userPhraseLength       = 32
    static let autoReplyTextLength    = 50
    /// Menus 523 and 550. The unit is the one chosen in Menu 970.
    static let distanceLimitOptions   = (0...250).map { $0 == 0 ? "Off" : "\($0 * 10)" }
    static let waypointFormatOptions  = ["NMEA", "MAGELLAN", "KENWOOD"]
    static let waypointLengthOptions  = (6...9).map { SettingOption(value: UInt8($0), name: "\($0) characters") }
    static let waypointOutputOptions  = ["All", "Local", "Filtered"]
    /// Menu 551: one bit each, the first in bit 0.
    static let filterTypeNames        = ["Weather", "Digipeater", "Mobile", "Object", "NAVITRA", "1-WAY", "Others"]
    static let autoReplyDelayOptions  = ["0 sec", "10 sec", "20 sec", "30 sec", "60 sec"]
    static let rxBeepOptions          = ["All", "All New", "Mine", "Message Only", "Off"]
    static let displayAreaOptions     = ["One Line", "Entire Display", "Entire Always"]
    static let interruptTimeOptions   = ["3 sec", "5 sec", "10 sec", "20 sec", "30 sec", "60 sec", "Infinite"]
    static let uiFloodSubstitutionOptions = ["ID", "NOID", "First"]
    static let pcOutputOptions        = ["Off", "Raw Packets", "Waypoints"]
    static let networkOptions         = ["APRS (APK005)", "Altnet"]
    static let voiceAlertOptions      = ["Off", "On", "RX Only"]
    static let voiceAlertToneOptions  = [
        "67.0", "69.3", "71.9", "74.4", "77.0", "79.7", "82.5", "85.4", "88.5", "91.5",
        "94.8", "97.4", "100.0", "103.5", "107.2", "110.9", "114.8", "118.8", "123.0", "127.3",
        "131.8", "136.5", "141.3", "146.2", "151.4", "156.7", "159.8", "162.2", "165.5", "167.9",
        "171.3", "173.8", "177.3", "179.9", "183.5", "186.2", "189.9", "192.8", "196.6", "199.5",
        "203.5", "206.5", "210.7", "218.1", "225.7", "229.1", "233.6", "241.8", "250.3", "254.1",
    ].map { "\($0) Hz" }
    static let hopOptions             = (0...7).map { "\($0)" }
    static let beaconModeOptions      = ["Manual", "PTT", "Auto", "SmartBeaconing"]
    static let beaconIntervalOptions  = ["0.2 min", "0.5 min", "1 min", "2 min", "3 min", "5 min", "10 min", "20 min", "30 min", "60 min"]
    static let pathTypeOptions        = ["New-N", "Relay", "Region", "Others1", "Others2", "Others3"]
    static let dataSpeedOptions       = ["1200 bps", "9600 bps"]
    static let dataBandOptions        = ["A Band", "B Band"]
    static let dcdSenseOptions        = ["Busy", "Detect Data", "Off (Ignore)"]
    static let txDelayOptions         = ["100 ms", "150 ms", "200 ms", "300 ms", "400 ms", "500 ms", "750 ms", "1000 ms"]
    static let statusTxRateOptions    = ["Off", "1/1", "1/2", "1/4", "1/8"]
    static let positionCommentOptions = ["Off Duty", "Enroute", "In Service", "Returning", "Committed", "Special", "PRIORITY"]
        + (0...6).map { "CUSTOM \($0)" } + ["EMERGENCY!"]
    static let ssidOptions            = (0...15).map { $0 == 0 ? "None (SSID-0)" : "SSID-\($0)" }
}

extension MemoryMap {
    func aprsSettings() -> APRSSettings { APRSSettings(from: raw) }
    func setAPRSSettings(_ s: APRSSettings) { s.write(to: &raw) }
}

// MARK: - D-STAR Settings

/// Where the radio takes RPT1 and RPT2 of a band from. Except for `band`, it
/// puts them back after every upload. Tested on a TH-D75, 27 December 2026.
enum RepeaterCallSource {
    /// The band's own record, so they can be edited here.
    case band
    case memoryChannel
    /// The repeater or hotspot chosen in DR mode.
    case repeaterList

    /// - Parameters:
    ///   - selection: 1 when the band is on a memory channel.
    ///   - mode: byte 9 of the band's record. Mode 7 is DR, as in the memory
    ///     channels, and 0xFF is an unused record.
    init(selection: UInt8, mode: UInt8) {
        if selection == 1 {
            self = .memoryChannel
        } else if mode != 0xFF, (mode >> 4) & 0x07 == 7 {
            self = .repeaterList
        } else {
            self = .band
        }
    }

    /// Why they can't be edited, or nil if they can.
    func note(band: String) -> String? {
        switch self {
        case .band:
            return nil
        case .memoryChannel:
            return "The \(band) band is on a memory channel, so the radio sets these from that channel. "
                + "To change them, edit the channel on the Memories tab."
        case .repeaterList:
            return "The \(band) band is in DR mode, so the radio sets these from its chosen repeater or hotspot. "
                + "To use others, choose another on the radio, or edit the hotspot in Menu 230."
        }
    }
}

struct DSTARSettings: ImageSettings {

    // MARK: - My Station (Menu 610, the first callsign)
    var myCallsignInUse: UInt8 = 0       // Menu 610: 0–5
    var myCallsigns = [String](repeating: "", count: 6)       // up to 8 characters
    var myCallsignMemos = [String](repeating: "", count: 6)   // up to 4 characters, sent after the callsign

    // MARK: - TX Messages (Menu 611): up to 20 characters each
    var txMessageSelected: UInt8 = 0     // 0 = off, 1–5 = the message in use
    var txMessage1: String = ""
    var txMessage2: String = ""
    var txMessage3: String = ""
    var txMessage4: String = ""
    var txMessage5: String = ""

    // MARK: - Repeater routing of the frequency in use on each band
    var aBandUrCall: String = ""
    var aBandRPT1: String = ""
    var aBandRPT2: String = ""
    var bBandUrCall: String = ""
    var bBandRPT1: String = ""
    var bBandRPT2: String = ""
    /// Where the radio takes each band's RPT1 and RPT2 from. Read only.
    private(set) var aBandCallSource = RepeaterCallSource.band
    private(set) var bBandCallSource = RepeaterCallSource.band

    // MARK: - GPS Data TX (Menus 630–632)
    var gpsDataTxMode: Bool = false      // Menu 630
    var gpsSentences: UInt8 = 0          // Menu 631, one bit each: GGA GLL GSA GSV RMC VTG APRS
    var gpsAutoTx: UInt8 = 0             // Menu 632

    // MARK: - RX Notification (Menus 640–645)
    var rxBreakInDisplay: UInt8 = 0      // Menu 640
    var rxBreakInSizeSingle: UInt8 = 0   // Menu 641
    var rxBreakInSizeDual: UInt8 = 0     // Menu 642
    var rxBreakInHoldTime: UInt8 = 0     // Menu 643
    var callsignAnnounce: UInt8 = 0      // Menu 644
    var standbyBeep: Bool = false        // Menu 645

    // MARK: - DV Options
    // Break Call (Menu 619) is not stored: the radio cancels it at power off.
    var autoReply: UInt8 = 0
    var autoReplyMessage: UInt8 = 0      // Menu 312: 0 = off, 1–4 = the voice message
    var directReply: Bool = false        // Menu 612
    var autoReplyTiming: UInt8 = 0       // Menu 613
    var dataTxEndTiming: UInt8 = 0       // Menu 614
    var emrVolume: UInt8 = 1             // Menu 615: 1–50
    var rxAFC: Bool = false              // Menu 616
    var fmAutoDetOnDV: Bool = false      // Menu 617
    var dataFrameOutput: UInt8 = 0       // Menu 618
    var digitalSquelchType: UInt8 = 0    // Menu 620
    var digitalCode: UInt8 = 0           // Menu 621: 0–99

    // MARK: - DV Gateway (Menus 650–654)
    var gatewayMode: UInt8 = 0           // Menu 650
    var gatewayCallSelected: UInt8 = 0   // Menu 651: 0–5, the callsign in use
    var gatewayCallsigns = [String](repeating: "", count: 6)   // up to 8 characters
    var gatewaySuffixes = [String](repeating: "", count: 6)    // up to 4 characters
    var gatewayRPT1: String = ""         // Menu 652
    var gatewayRPT2: String = ""         // Menu 653
    var gatewayDeviceName: String = ""   // Menu 654: up to 16 characters

    private static var gatewayPlaces: [SettingPlace<DSTARSettings>] {
        [
            .byte(\.gatewayMode, 0x1CA0),
            .byte(\.gatewayCallSelected, 0x1CA1),
            .callsign(\.gatewayRPT1, 0x1CF0, length: 8),
            .callsign(\.gatewayRPT2, 0x1CF8, length: 8),
            .text(\.gatewayDeviceName, 0x1AD0, length: 16),
        ] + (0..<6).flatMap { i -> [SettingPlace<DSTARSettings>] in
            [.callsign(\.gatewayCallsigns[i], 0x1CA8 + i * 12, length: 8),
             .callsign(\.gatewaySuffixes[i], 0x1CB0 + i * 12, length: 4)]
        }
    }

    // The frequency in use on each band is kept as a record laid out like a
    // memory channel: the mode in byte 9, digital squelch at byte 14, UR at 15,
    // RPT1 at 23, RPT2 at 31 and the digital code at 39.
    private static let aBand = 0x0300
    private static let bBand = 0x0328

    static var places: [SettingPlace<DSTARSettings>] { callsignPlaces + menuPlaces + gatewayPlaces }

    private static var callsignPlaces: [SettingPlace<DSTARSettings>] {
        [.byte(\.myCallsignInUse, 0x02B0)] + (0..<6).flatMap { i -> [SettingPlace<DSTARSettings>] in
            [.callsign(\.myCallsigns[i], 0x02B1 + i * 12, length: 8),
             .callsign(\.myCallsignMemos[i], 0x02B9 + i * 12, length: 4)]
        }
    }

    private static var menuPlaces: [SettingPlace<DSTARSettings>] {
        [
            .lowBits(\.digitalSquelchType, aBand + 14, mask: 0x03),
            .callsign(\.aBandUrCall, aBand + 15, length: 8),
            .callsign(\.aBandRPT1, aBand + 23, length: 8),
            .callsign(\.aBandRPT2, aBand + 31, length: 8),
            .lowBits(\.digitalCode, aBand + 39, mask: 0x7F),
            .callsign(\.bBandUrCall, bBand + 15, length: 8),
            .callsign(\.bBandRPT1, bBand + 23, length: 8),
            .callsign(\.bBandRPT2, bBand + 31, length: 8),

            .flag(\.directReply, 0x1A00),
            .byte(\.autoReplyTiming, 0x1A01),
            .byte(\.dataTxEndTiming, 0x1A02),
            .byte(\.emrVolume, 0x1A03),
            .flag(\.rxAFC, 0x1A04),
            .flag(\.fmAutoDetOnDV, 0x1A05),
            .byte(\.dataFrameOutput, 0x1A06),
            .flag(\.gpsDataTxMode, 0x1A0A),
            .lowBits(\.gpsSentences, 0x1A0B, mask: 0x7F),
            .byte(\.gpsAutoTx, 0x1A0C),
            .byte(\.rxBreakInDisplay, 0x1A0D),
            .byte(\.rxBreakInSizeSingle, 0x1A0E),
            .byte(\.rxBreakInSizeDual, 0x1A0F),
            .byte(\.rxBreakInHoldTime, 0x1A10),
            .byte(\.callsignAnnounce, 0x1A11),
            .flag(\.standbyBeep, 0x1A12),
            .byte(\.autoReply, 0x1A20),
            .byte(\.autoReplyMessage, 0x1A21),

            .byte(\.txMessageSelected, 0x1A60),
            .callsign(\.txMessage1, 0x1A61, length: 20),
            .callsign(\.txMessage2, 0x1A75, length: 20),
            .callsign(\.txMessage3, 0x1A89, length: 20),
            .callsign(\.txMessage4, 0x1A9D, length: 20),
            .callsign(\.txMessage5, 0x1AB1, length: 20),
        ]
    }
}

extension DSTARSettings {
    init(from image: Data) {
        self.init()
        readPlaces(from: image)
        emrVolume = max(1, emrVolume)   // the radio has no level 0
        aBandCallSource = RepeaterCallSource(selection: image.uint8(at: 0x0353), mode: image.uint8(at: Self.aBand + 9))
        bBandCallSource = RepeaterCallSource(selection: image.uint8(at: 0x0363), mode: image.uint8(at: Self.bBand + 9))
    }

    static let gatewayModeOptions       = ["Off", "Reflector Terminal Mode"]
    static let gatewayCallOptions       = (1...6).map { "Callsign \($0)" }
    static let txMessageLength = 20
    static let txMessageOptions         = ["Off"] + (1...5).map { "Message \($0)" }
    /// Menu 631: one bit each, the first in bit 0.
    static let gpsSentenceNames         = ["GPGGA", "GPGLL", "GPGSA", "GPGSV", "GPRMC", "GPVTG", "APRS sentence"]
    static let gpsAutoTxOptions         = ["Off", "0.2 min", "0.5 min", "1 min", "2 min", "3 min", "5 min", "10 min", "20 min", "30 min", "60 min"]
    static let rxBreakInDisplayOptions  = ["Off", "All", "Related to DSQ", "My Station Only"]
    static let rxBreakInSizeOptions     = ["Half", "Entire"]
    static let rxBreakInHoldOptions     = ["0 sec", "3 sec", "5 sec", "10 sec", "20 sec", "30 sec", "60 sec", "Infinite"]
    static let callsignAnnounceOptions  = ["Off", "Kerchunk", "Except Kerchunk", "My Station Only", "All"]
    static let autoReplyOptions         = ["Off", "On", "On (Voice)"]
    static let autoReplyMessageOptions  = ["Off"] + (1...4).map { "Voice Message \($0)" }
    static let autoReplyTimingOptions   = ["Immediate", "5 sec", "10 sec", "20 sec", "30 sec", "60 sec"]
    static let dataTxEndTimingOptions   = ["Off", "0.5 sec", "1 sec", "1.5 sec", "2 sec"]
    static let dataFrameOutputOptions   = ["All", "Related to DSQ", "DATA Mode"]
    static let digitalSquelchOptions    = ["Off", "Code Squelch", "Callsign Squelch"]
    static let digitalCodeOptions       = (0...99).map { String(format: "%02d", $0) }
}

extension MemoryMap {
    func dstarSettings() -> DSTARSettings { DSTARSettings(from: raw) }
    func setDSTARSettings(_ s: DSTARSettings) { s.write(to: &raw) }
}
