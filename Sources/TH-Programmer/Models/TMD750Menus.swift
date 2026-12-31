// TMD750Menus.swift — The TM-D750's menus, their choices and their places
//
// The places and choices come from the public map in the swiftraccoon/kenwood
// project (see docs/MenuMap.md). They were compared with two copies of a real
// TM-D750's memory, firmware 1.03.

import Foundation

extension TMD750Settings {
    static let groupNames = NAMES_OFFSET + GROUP_NAME_OFFSET * NAME_LENGTH

    static let radioSections = [transmitReceive, memory, audioFiles, gps, network, display, audio,
                                bluetoothAndKeys, dateLockUnits, interfaces]
    static let aprsSections = [aprsBasic, aprsBeacon, aprsObjects, aprsFilters, aprsMessages, aprsNotification,
                               aprsDigipeater, aprsOther]
    static let dstarSections = [dstarBasic, dstarGPS, dstarReceive, dstarGateway]
    static let allMenus = (radioSections + aprsSections + dstarSections).flatMap(\.menus)

    // MARK: Helpers

    private static func menu(_ number: String, _ title: String, _ fields: TMD750Field...) -> TMD750Menu {
        TMD750Menu(number: number, title: title, fields: fields)
    }

    private static func toggle(_ number: String, _ title: String, _ address: Int, _ hint: String = "") -> TMD750Menu {
        menu(number, title, TMD750Field(name: title, address: address, kind: .toggle(), hint: hint))
    }

    private static func pick(_ number: String, _ title: String, _ address: Int, _ names: [String],
                             _ hint: String = "") -> TMD750Menu {
        menu(number, title, choice(title, address, names, hint))
    }

    private static func write(_ number: String, _ title: String, _ address: Int, _ length: Int,
                              _ rule: SettingTextRule = .text, _ hint: String = "") -> TMD750Menu {
        menu(number, title, text(title, address, length, rule, hint))
    }

    private static func enter(_ number: String, _ title: String, _ address: Int, _ entry: SettingEntry,
                              _ hint: String = "") -> TMD750Menu {
        menu(number, title, TMD750Field(name: title, address: address, kind: .entry(entry), hint: hint))
    }

    private static func choice(_ name: String, _ address: Int, _ names: [String], _ hint: String = "") -> TMD750Field {
        TMD750Field(name: name, address: address, kind: .choice(SettingOption.list(names)), hint: hint)
    }

    private static func options(_ name: String, _ address: Int, _ options: [SettingOption]) -> TMD750Field {
        TMD750Field(name: name, address: address, kind: .choice(options))
    }

    private static func text(_ name: String, _ address: Int, _ length: Int, _ rule: SettingTextRule = .text,
                             _ hint: String = "") -> TMD750Field {
        TMD750Field(name: name, address: address, kind: .text(rule, length: length), hint: hint)
    }

    /// Several switches kept in one byte, the first in bit 0.
    private static func bits(_ names: [String], _ address: Int, prefix: String = "") -> [TMD750Field] {
        names.enumerated().map {
            TMD750Field(name: prefix + $0.element, address: address, kind: .toggle(mask: 1 << UInt8($0.offset)))
        }
    }

    private static func units(_ values: [String], _ unit: String) -> [String] {
        values.map { Double($0) == nil ? $0 : "\($0) \(unit)" }
    }

    /// A host list, and the two internet addresses the radio can update it from.
    private static func hosts(_ number: String, _ title: String, source: Int, addresses: Int) -> TMD750Menu {
        menu(number, title, choice("Source", source, updates),
             choice("Address in Use", addresses + 192, ["Address 1", "Address 2"]),
             text("Address 1", addresses, 96), text("Address 2", addresses + 96, 96))
    }

    /// A setting in the record that each side of the radio is working with.
    private static func bothBands(_ number: String, _ title: String, offset: Int, _ names: [String], mask: UInt8) -> TMD750Menu {
        menu(number, title,
             TMD750Field(name: "A Band", address: TMD750VFOBand.copyA + offset, kind: .choice(SettingOption.list(names), mask: mask),
                         hint: "For what band A is on now"),
             TMD750Field(name: "B Band", address: TMD750VFOBand.copyB + offset, kind: .choice(SettingOption.list(names), mask: mask),
                         hint: "For what band B is on now"))
    }

    private static let levels = (1...7).map { "Level \($0)" }
    private static let ports = ["USB (Main Unit)", "USB (Panel)", "Bluetooth"]
    private static let updates = ["Auto Update", "SD Card"]
    private static let callsign = SettingTextRule.code(extra: " /")
    private static let dtmf = SettingTextRule.tones

    // MARK: 100s

    private static let vfoRanges: [(String, ClosedRange<Int>)] = [
        ("A Band, 118 MHz", 108...135), ("A Band, 144 MHz", 136...173), ("A Band, 220 MHz", 216...259),
        ("A Band, 430 MHz", 410...469), ("B Band, 118 MHz", 108...135), ("B Band, 144 MHz", 136...173),
        ("B Band, VHF", 174...215), ("B Band, 200 and 300 MHz", 216...409), ("B Band, 430 MHz", 410...469),
        ("B Band, UHF", 470...523),
    ]

    private static let transmitReceive = TMD750MenuSection(title: "Transmit and Receive", menus: [
        TMD750Menu(number: "100", title: "Programmable VFO", fields: vfoRanges.enumerated().map { i, band in
            TMD750Field(name: band.0, address: 0x50488 + 8 * i, kind: .entry(.megahertz(band.1)))
        }),
        pick("101", "Beat Shift", 0x50500, RadioSettings.beatShiftOptions),
        TMD750Menu(number: "102", title: "FM Narrow", fields: TMD750VFOBand.transmitting.map {
            TMD750Field(name: $0.name, address: $0.record + 9, kind: .narrow, hint: "For VFO mode", vfo: $0)
        }),
        menu("103", "S-Meter Squelch",
             TMD750Field(name: "A Band", address: 0x51403, kind: .toggle()),
             TMD750Field(name: "B Band", address: 0x51404, kind: .toggle())),
        pick("104", "S-Meter Squelch Hang-up Time", 0x51405, units(["Off", "125", "250", "500"], "ms")),
        pick("105", "Mute Hang-up Time", 0x51407, units(["Off", "125", "250", "500", "750", "1000"], "ms")),
        pick("106", "Monitor Type", 0x51417, ["Squelch Off", "CTCSS/DCS Off"]),
        toggle("107", "Weather Alert", 0x50506),
        toggle("110", "TX Inhibit", 0x50501, "While this is on, the radio does not transmit"),
        pick("111", "Time-out Timer", 0x50503, RadioSettings.timeOutTimerOptions),
        pick("112", "Microphone Sensitivity", 0x50505, RadioSettings.micSensOptions),
        toggle("113", "TX Notification", 0x51416),
        pick("120", "AM High Cut", 0x50507, RadioSettings.amHighCutOptions),
        pick("130", "Scan Resume", 0x50508, RadioSettings.scanResumeOptions),
        pick("131", "Scan Resume for Digital", 0x50509, RadioSettings.scanResumeOptions),
        enter("132", "Scan Time Restart", 0x5050A, .number(1...10, unit: "seconds")),
        enter("133", "Scan Carrier Restart", 0x5050B, .number(1...10, unit: "seconds")),
        toggle("134", "Priority Scan", 0x5050C),
        toggle("135", "Scan Auto Backlight", 0x5050D),
        pick("136", "Visual Scan", 0x5141A, ["Mode 1, 23 channels", "Mode 2, 37 channels", "Mode 3, 57 channels",
                                               "Mode 4, 115 channels"]),
        pick("137", "Auto Weather Scan", 0x5050E, RadioSettings.weatherScanOptions),
        TMD750Menu(number: "140", title: "Offset Frequency", fields: TMD750VFOBand.transmitting.map {
            TMD750Field(name: $0.name, address: $0.record + 4, kind: .entry(.offset), hint: "For VFO mode", vfo: $0)
        }),
        toggle("141", "Auto Repeater Offset", 0x50513),
        toggle("142", "1750 Hz TX Hold", 0x50514),
        pick("143", "Repeater Mode", 0x4F001, ["Cross Band", "Locked TX: A Band", "Locked TX: B Band"],
             "TM-D750A only. This chooses how the cross band repeater works. To start the repeater, hold TONE and Power on the radio"),
        toggle("144", "Repeater TX Hold", 0x4F003,
               "TM-D750A only. The repeater keeps transmitting for half a second after the signal ends"),
        write("145", "Repeater ID", 0x4F05A, 12, callsign, "TM-D750A only. Your callsign, up to 12 characters"),
        pick("146", "Repeater ID TX", 0x4F004, ["Off", "On (Morse)", "On (Voice)"],
             "TM-D750A only. While repeating, the radio sends the ID about every 10 minutes"),
        pick("150", "VOX", 0x50515, ["Off", "On (AF)", "On (Data)"], "VOX transmits when it hears sound"),
        pick("151", "VOX Gain", 0x50516, (0...9).map(String.init)),
        pick("152", "VOX Delay", 0x50517, RadioSettings.voxDelayOptions),
        toggle("153", "VOX TX on Busy", 0x50518),
        pick("160", "DTMF Encode Speed", 0x50519, RadioSettings.dtmfSpeedOptions),
        pick("161", "DTMF Pause Time", 0x5051A, RadioSettings.dtmfPauseOptions),
        toggle("162", "DTMF TX Hold", 0x5051B),
        TMD750Menu(number: "163", title: "DTMF Memory", fields: (0..<10).flatMap { i in
            [text("Channel \(i) Name", 0x100 + 16 * i, 16), text("Channel \(i) Code", 0x40 + 16 * i, 16, dtmf)]
        }),
        TMD750Menu(number: "164", title: "EchoLink Memory", fields: (0..<10).flatMap { i in
            [text("Channel \(i) Name", 0x250 + 8 * i, 8), text("Channel \(i) Code", 0x200 + 8 * i, 8, dtmf)]
        }),
        toggle("170", "QSO Log", 0x5051C),
    ])

    // MARK: 200s and 300s

    private static let memory = TMD750MenuSection(title: "Memory", menus: [
        TMD750Menu(number: "201", title: "Group Name", fields: (0..<GROUP_COUNT).map {
            text("Group \($0)", groupNames + $0 * NAME_LENGTH, NAME_LENGTH)
        }),
        pick("202", "Recall Method", 0x5051D, RadioSettings.recallOptions),
        menu("203", "Group Link", TMD750Field(name: "Group Link", address: 0x50551, kind: .groups)),
        toggle("240", "Auto PM Store", 0x51418),
    ])

    private static let audioFiles = TMD750MenuSection(title: "Audio Files", menus: [
        pick("302", "Recording Band", 0x5051E, ["A Band", "B Band", "A and B Band"]),
        pick("303", "Recording File Storage", 0x50520, ["Continuous", "Split"]),
        toggle("311", "Voice Message TX Monitor", 0x5051F),
        pick("312", "Digital Auto Reply Message", 0x50F21, ["Off"] + (1...4).map { "Voice Message \($0)" }),
        pick("313", "Repeater ID Voice", 0x4F005, (1...4).map { "Voice Message \($0)" },
             "TM-D750A only. Used when Menu 146 is On (Voice)"),
    ])

    // MARK: 400s

    private static let gps = TMD750MenuSection(title: "GPS", menus: [
        toggle("400", "Built-in GPS", 0x50600),
        TMD750Menu(number: "401", title: "My Position", fields: [
            choice("Position in Use", 0x506B0, RadioSettings.positionOptions),
        ] + (0..<5).flatMap { i -> [TMD750Field] in
            let start = 0x50610 + 32 * i
            return [text("Position \(i + 1) Name", start + 14, 8),
                    TMD750Field(name: "Position \(i + 1)", address: start + 4, kind: .entry(.position)),
                    TMD750Field(name: "Position \(i + 1) Altitude", address: start, kind: .entry(.altitude))]
        }),
        pick("402", "Position Ambiguity", 0x50601, RadioSettings.positionAmbiguityOptions),
        toggle("403", "GPS PC Output", 0x50602),
        pick("404", "Satellites", 0x5142E, ["GPS", "GPS, QZSS and Galileo"]),
        TMD750Menu(number: "405", title: "GPS Sentences", fields: bits(RadioSettings.gpsOutputSentenceNames, 0x50603)),
        toggle("406", "SBAS", 0x5142D),
        toggle("410", "Track Log", 0x50604),
        pick("412", "Track Log Record Method", 0x50605, RadioSettings.trackLogMethodOptions),
        enter("413", "Track Log Interval", 0x50606, .word(2...1800, decimals: 0, unit: "seconds")),
        enter("414", "Track Log Distance", 0x50608, .word(1...999, decimals: 2, unit: ""),
              "In the distance unit of Menu 970"),
        pick("420", "GPS Port Baud Rate", 0x5142A, ["2400 bps", "4800 bps", "9600 bps"]),
        pick("421", "GPS Port Input", 0x5142B, ["Off", "GPS", "Weather (Davis)", "Weather (PeetBros.)"]),
        pick("422", "GPS Port Output", 0x5142C, ["Off", "Waypoint", "DGPS"]),
    ])

    // MARK: 500s

    private static let aprsBasic = TMD750MenuSection(title: "Basic", menus: [
        write("500", "My Callsign", 0x50700, 9, .code(extra: "-"), "Up to 9 characters, with the SSID, such as N0CALL-9"),
        menu("501", "Icon",
             options("Symbol Table", 0x50867, symbolTables), options("Symbol Code", 0x50868, symbolCodes)),
        pick("502", "Position Comment", 0x50717, APRSSettings.positionCommentOptions
             + (0...6).map { "CUSTOM \($0)" } + ["EMERGENCY!"]),
        TMD750Menu(number: "503", title: "Status Text", fields: [
            choice("Status Text in Use", 0x5071F, (1...5).map { "Status Text \($0)" }),
        ] + (0..<5).flatMap { i in
            [text("Status Text \(i + 1)", 0x50720 + 48 * i, 42),
             choice("Status Text \(i + 1) TX Rate", 0x5074A + 48 * i, ["Off"] + (1...8).map { "1/\($0)" })]
        }),
        menu("504", "Packet Path",
             choice("Path Type", 0x50875, APRSSettings.pathTypeOptions),
             TMD750Field(name: "New-N WIDE1-1", address: 0x50876, kind: .toggle()),
             choice("New-N Total Hops", 0x50877, APRSSettings.hopOptions),
             TMD750Field(name: "Relay RELAY", address: 0x50878, kind: .toggle()),
             choice("Relay Total Hops", 0x50879, APRSSettings.hopOptions),
             text("Region Abbreviation", 0x5087A, 5, .code(extra: "")),
             choice("Region Total Hops", 0x5087F, APRSSettings.hopOptions),
             text("Others 1", 0x50880, 79, .code(extra: "-,")),
             text("Others 2", 0x508CF, 29, .code(extra: "-,")),
             text("Others 3", 0x50900, 29, .code(extra: "-,"))),
        pick("505", "Data Speed", 0x5070B, APRSSettings.dataSpeedOptions),
        pick("506", "Data Band", 0x5070A, APRSSettings.dataBandOptions),
        toggle("507", "Auto Channel Setting", 0x5183A),
        pick("508", "DCD Sense", 0x5070C, APRSSettings.dcdSenseOptions),
        pick("509", "TX Delay", 0x5070D, APRSSettings.txDelayOptions),
        TMD750Menu(number: "50A", title: "APRS Lock", fields: bits(["Lock Frequency", "Lock PTT", "Lock APRS Key"], 0x50709)),
    ])

    private static let symbolTables = [SettingOption(value: UInt8(ascii: "/"), name: "Primary (/)"),
                                       SettingOption(value: UInt8(ascii: "\\"), name: "Alternate (\\)")]
        + (Array("0123456789") + Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")).map {
            SettingOption(value: $0.asciiValue!, name: "Overlay \($0)")
        }
    private static let symbolCodes = (UInt8(33)...126).map { SettingOption(value: $0, name: String(UnicodeScalar($0))) }

    private static let aprsBeacon = TMD750MenuSection(title: "Beacon", menus: [
        pick("510", "Beacon Method", 0x5086A, APRSSettings.beaconModeOptions,
             "Auto and SmartBeaconing transmit by themselves once beacons are on"),
        pick("511", "Initial Interval", 0x5086B, APRSSettings.beaconIntervalOptions),
        toggle("512", "Decay Algorithm", 0x5086C),
        toggle("513", "Proportional Pathing", 0x5086D),
        toggle("514", "Speed in Beacon", 0x50715),
        toggle("515", "Altitude in Beacon", 0x50716),
        toggle("517", "Weather TX", 0x5183C),
        pick("518", "Weather TX Interval", 0x5183D, units(["5", "10", "30", "60"], "min")),
        toggle("520", "QSY Information in Status", 0x50861),
        toggle("521", "QSY Tone and Narrow", 0x50862),
        toggle("522", "QSY Shift and Offset", 0x50863),
        pick("523", "QSY Limit Distance", 0x50864, APRSSettings.distanceLimitOptions, "In the distance unit of Menu 970"),
        menu("530", "SmartBeaconing Speeds",
             TMD750Field(name: "Low Speed", address: 0x5086E, kind: .entry(.number(2...30, unit: "")),
                         hint: "In the speed unit of Menu 970"),
             TMD750Field(name: "High Speed", address: 0x5086F, kind: .entry(.number(2...90, unit: "")),
                         hint: "In the speed unit of Menu 970")),
        enter("531", "SmartBeaconing Slow Rate", 0x50870, .number(1...100, unit: "minutes")),
        enter("532", "SmartBeaconing Fast Rate", 0x50871, .number(10...180, unit: "seconds")),
        enter("533", "SmartBeaconing Turn Angle", 0x50872, .number(5...90, unit: "degrees")),
        enter("534", "SmartBeaconing Turn Slope", 0x50873, .number(1...255, unit: "")),
        enter("535", "SmartBeaconing Turn Time", 0x50874, .number(5...180, unit: "seconds")),
    ])

    private static let aprsObjects = TMD750MenuSection(title: "Objects", menus: [
        TMD750Menu(number: "516", title: "Objects", fields: [
            choice("Object in Use", 0x50EC0, (1...3).map { "Object \($0)" }),
        ] + (0..<3).flatMap { i -> [TMD750Field] in
            let start = 0x50E00 + 64 * i, name = "Object \(i + 1)"
            return [text("\(name) Name", start + 9, APRSObject.nameLength),
                    TMD750Field(name: "\(name) Position", address: start, kind: .entry(.position)),
                    choice("\(name) Type", start + 18, APRSObject.typeOptions),
                    choice("\(name) Method", start + 19, APRSObject.methodOptions),
                    options("\(name) Symbol Table", start + 20, symbolTables),
                    options("\(name) Symbol Code", start + 21, symbolCodes),
                    text("\(name) Comment", start + 22, APRSObject.commentLength)]
        }),
    ])

    private static let aprsFilters = TMD750MenuSection(title: "Waypoints and Filters", menus: [
        pick("540", "Waypoint Format", 0x5070E, APRSSettings.waypointFormatOptions),
        menu("541", "Waypoint Name Length", options("Waypoint Name Length", 0x5070F, APRSSettings.waypointLengthOptions)),
        pick("542", "Waypoint Output", 0x50710, APRSSettings.waypointOutputOptions),
        pick("550", "Position Limit", 0x50865, APRSSettings.distanceLimitOptions, "In the distance unit of Menu 970"),
        TMD750Menu(number: "551", title: "Filter Type", fields: bits(APRSSettings.filterTypeNames, 0x50866)),
    ])

    private static let aprsMessages = TMD750MenuSection(title: "Messages", menus: [
        TMD750Menu(number: "560", title: "User Phrases", fields: (0..<20).map {
            text("Phrase \($0 + 1)", 0x50A00 + 32 * $0, 32)
        }),
        toggle("561", "Auto Reply", 0x509B0),
        write("562", "Reply To", 0x509F5, 9, .code(extra: "-*")),
        pick("563", "Reply Delay Time", 0x509B1, APRSSettings.autoReplyDelayOptions),
        write("564", "Reply Message Text", 0x509B2, 50),
    ])

    private static let aprsNotification = TMD750MenuSection(title: "Notification", menus: [
        pick("570", "RX Beep", 0x50D5E, APRSSettings.rxBeepOptions),
        toggle("571", "TX Beep", 0x50D5F),
        write("572", "Special Call", 0x50D60, 9, .code(extra: "-")),
        pick("573", "Display Area", 0x50D69, APRSSettings.displayAreaOptions),
        pick("574", "Interrupt Time", 0x50D6A, APRSSettings.interruptTimeOptions),
        toggle("575", "APRS Voice", 0x50712),
    ])

    private static let aprsDigipeater = TMD750MenuSection(title: "Digipeater", menus: [
        toggle("580", "Digipeat Using My Callsign", 0x5096C, "While this is on, the radio repeats other stations’ packets"),
        enter("581", "UIcheck", 0x5096D, .number(0...250, unit: "seconds")),
        toggle("582", "UIdigipeat", 0x5096E),
        write("583", "UIdigi Aliases", 0x5096F, 39, .codeList(count: 4, length: 9, extra: "-"),
              "Up to 4 aliases, with commas"),
        toggle("584", "UIflood", 0x509A6),
        write("585", "UIflood Alias", 0x509A7, 5, .code(extra: "")),
        pick("586", "UIflood Substitution", 0x509AC, APRSSettings.uiFloodSubstitutionOptions),
        toggle("587", "UItrace", 0x509A0),
        write("588", "UItrace Alias", 0x509A1, 5, .code(extra: "")),
    ])

    private static let aprsOther = TMD750MenuSection(title: "Other", menus: [
        pick("590", "APRS PC Output", 0x50711, APRSSettings.pcOutputOptions),
        menu("591", "Network",
             choice("Network", 0x50960, ["APRS (APK103)", "Altnet"]),
             text("Altnet Address", 0x50961, 6, .code(extra: ""))),
        pick("592", "Voice Alert", 0x50713, APRSSettings.voiceAlertOptions),
        pick("593", "Voice Alert Frequency", 0x50714, APRSSettings.voiceAlertToneOptions),
        write("594", "Message Group Code", 0x50D00, 59, .codeList(count: 6, length: 9, extra: "-*"),
              "Up to 6 codes, with commas"),
        write("595", "Bulletin Group Code", 0x50D3B, 35, .codeList(count: 6, length: 5, extra: "-"),
              "Up to 6 codes, with commas"),
    ])

    // MARK: 600s

    private static func callsigns(select: String, selectAt: Int, listAt: Int, memoRule: SettingTextRule) -> [TMD750Field] {
        [choice(select, selectAt, (1...6).map { "Callsign \($0)" })] + (0..<6).flatMap { i in
            [text("Callsign \(i + 1)", listAt + 12 * i, 8, callsign),
             text("Callsign \(i + 1) Memo", listAt + 8 + 12 * i, 4, memoRule)]
        }
    }

    private static let dstarBasic = TMD750MenuSection(title: "Transmit and Receive", menus: [
        TMD750Menu(number: "610", title: "My Callsign", fields: callsigns(
            select: "Callsign in Use", selectAt: 0x50003, listAt: 0x50004, memoRule: .text)),
        TMD750Menu(number: "611", title: "TX Message", fields: [
            choice("Message in Use", 0x50F60, DSTARSettings.txMessageOptions),
        ] + (0..<5).map { text("Message \($0 + 1)", 0x50F61 + 20 * $0, 20) }),
        toggle("612", "Direct Reply", 0x50F00),
        pick("613", "Auto Reply Timing", 0x50F01, DSTARSettings.autoReplyTimingOptions),
        pick("614", "Data TX End Timing", 0x50F02, DSTARSettings.dataTxEndTimingOptions),
        enter("615", "EMR Volume Level", 0x50F03, .number(1...50, unit: "")),
        toggle("616", "RX AFC", 0x50F04),
        toggle("617", "FM Auto Detect on DV", 0x50F05),
        pick("618", "Data Frame Output", 0x50F06, DSTARSettings.dataFrameOutputOptions),
        pick("61A", "Auto Reply", 0x50F20, DSTARSettings.autoReplyOptions),
        bothBands("620", "Digital Squelch Type", offset: 14, DSTARSettings.digitalSquelchOptions, mask: 0x03),
        bothBands("621", "Digital Code", offset: 39, DSTARSettings.digitalCodeOptions, mask: 0x7F),
    ])

    private static let dstarGPS = TMD750MenuSection(title: "GPS Data", menus: [
        toggle("630", "GPS Information in Frame", 0x50F0A),
        TMD750Menu(number: "631", title: "GPS Sentences", fields: bits(DSTARSettings.gpsSentenceNames, 0x50F0B)),
        pick("632", "GPS Auto TX", 0x50F0C, DSTARSettings.gpsAutoTxOptions, "The radio transmits by itself unless this is off"),
    ])

    private static let dstarReceive = TMD750MenuSection(title: "Receive Notification", menus: [
        pick("640", "Display Method", 0x50F0D, DSTARSettings.rxBreakInDisplayOptions),
        pick("641", "Single Band Display Size", 0x50F0E, DSTARSettings.rxBreakInSizeOptions),
        pick("642", "Dual Band Display Size", 0x50F0F, DSTARSettings.rxBreakInSizeOptions),
        pick("643", "Display Hold Time", 0x50F10, DSTARSettings.rxBreakInHoldOptions),
        pick("644", "Callsign Announce", 0x50F11, DSTARSettings.callsignAnnounceOptions),
        toggle("645", "Standby Beep", 0x50F12),
    ])

    private static let dstarGateway = TMD750MenuSection(title: "DV Gateway", menus: [
        pick("650", "DV Gateway Mode", 0x51000, ["Off", "Direct Mode", "Terminal Mode"],
             "In Direct Mode and Terminal Mode the radio cannot be read or written until this is set to Off on the radio"),
        TMD750Menu(number: "651", title: "Gateway My Callsign", fields: callsigns(
            select: "Gateway Callsign in Use", selectAt: 0x51001, listAt: 0x51008, memoRule: .code(extra: " "))),
        write("660", "Gateway Callsign", 0x51841, 8, callsign),
        write("661", "Gateway Repeater Server", 0x51849, 64),
        pick("662", "Gateway Type", 0x51889, ["Japan", "Global"]),
        toggle("663", "UDP Hole Punch", 0x5188A),
        hosts("664", "Reflector Hosts", source: 0x51900, addresses: 0x51901),
        pick("670", "Terminal Mode Select", 0x51002, ["Reflector Terminal Mode", "Repeater Terminal Mode"]),
        write("671", "Gateway RPT1", 0x51050, 8, callsign),
        write("672", "Gateway RPT2", 0x51058, 8, callsign),
        write("673", "Gateway Device Information", 0x50FD0, 16),
        pick("680", "Repeater Monitor Timer", 0x51D00, units(["10", "20", "30", "60"], "min")),
        hosts("681", "Repeater Hosts", source: 0x51D01, addresses: 0x51D02),
    ])

    // MARK: 700s

    private static let network = TMD750MenuSection(title: "Network", menus: [
        toggle("700", "DHCP", 0x51437, "The five addresses below are used only while this is off"),
        enter("701", "IP Address", 0x51438, .ipAddress),
        enter("702", "Subnet Mask", 0x5143C, .ipAddress),
        enter("703", "Default Gateway", 0x51440, .ipAddress),
        enter("704", "Primary DNS Server", 0x51444, .ipAddress),
        enter("705", "Secondary DNS Server", 0x51448, .ipAddress),
        toggle("710", "Wireless LAN", 0x5144C),
    ])

    // MARK: 900s

    private static let display = TMD750MenuSection(title: "Display", menus: [
        pick("900", "LCD Brightness", 0x50521, (1...8).map { "Level \($0)" }),
        toggle("901", "Auto Brightness", 0x51805),
        write("902", "Power-on Message", 0x50570, 16),
        pick("903", "Single Band Display", 0x50522, ["Off", "GPS", "Date", "Demodulation Mode"]),
        pick("904", "Meter Type", 0x50523, RadioSettings.meterTypeOptions),
        pick("905", "Background Color", 0x50524, RadioSettings.bgColorOptions),
        toggle("906", "Information Backlight", 0x5054F),
    ])

    private static let audio = TMD750MenuSection(title: "Audio and Voice Guidance", menus: [
        TMD750Menu(number: "910", title: "Equalizer", fields: bits(["RX Equalizer", "TX Equalizer for FM", "TX Equalizer for DV"], 0x50525)),
        TMD750Menu(number: "911", title: "TX Equalizer Level", fields: (0..<4).map {
            options("TX \(RadioSettings.equalizerBands[$0])", 0x50526 + $0, RadioSettings.txEqualizerOptions)
        }),
        TMD750Menu(number: "912", title: "RX Equalizer Level", fields: (0..<5).map {
            options("RX \(RadioSettings.equalizerBands[$0])", 0x5052A + $0, RadioSettings.rxEqualizerOptions)
        }),
        pick("913", "USB Audio Output Level", 0x50533, levels),
        pick("914", "External Speaker", 0x5140B, ["Mode 1", "Mode 2"]),
        toggle("920", "Beep", 0x5052F),
        pick("921", "Beep Volume", 0x50530, levels),
        pick("922", "Voice Guidance", 0x50531, RadioSettings.voiceGuidanceOptions),
        pick("923", "Voice Guidance Volume", 0x50532, levels),
        pick("924", "Voice Guidance Speed", 0x50550, RadioSettings.vgSpeedOptions),
        pick("925", "Callsign Readout", 0x5054E, RadioSettings.callsignReadoutOptions),
    ])

    private static let panelKeys = [
        "Recording", "Voice Message 1", "Voice Message 2", "Voice Message 3", "Voice Message 4", "Voice Guidance", "VOICE",
        "Group Name", "GPS", "Track Log", "SHIFT", "STEP", "LOW", "Key Lock", "Lockout", "M>V", "T.SEL", "NEW", "Voice Alert",
        "LCD Brightness", "LCD Off", "DTMF CH0", "EchoLink CH0", "", "M.IN", "Weather Channel", "BAND", "CTRL", "MONITOR",
        "GRP.UP", "MENU", "MUTE", "DUAL",
    ]
    private static let microphoneKeys = panelKeys.filter { $0 != "M.IN" } + [
        "Screen Capture", "MODE", "A/B", "VFO", "MR", "CALL", "MSG", "LIST", "BCON", "REV", "TONE", "MHz", "MARK", "APRS",
        "OBJ", "ATT", "POS", "LOCK", "ENTER", "REPLY", "P.MONI", "WXi",
    ]
    /// The empty name marks a number that is not used.
    private static func key(_ number: String, _ title: String, _ address: Int, _ names: [String]) -> TMD750Menu {
        menu(number, title, options(title, address, SettingOption.list(names).filter { !$0.name.isEmpty }))
    }

    private static let bluetoothAndKeys = TMD750MenuSection(title: "Bluetooth and Keys", menus: [
        toggle("930", "Bluetooth", 0x50535, "If this is off, the app can only reach the radio by USB"),
        write("935", "Bluetooth Device Name", 0x50580, 19),
        toggle("936", "Bluetooth Auto Connect", 0x50536),
        key("940", "Panel PF1 Key", 0x50537, panelKeys),
        key("941", "Panel PF2 Key", 0x50538, panelKeys),
        pick("942", "Power Key", 0x51429, ["Power Key", "Power Key and Voice"]),
        key("943", "Microphone PF1 Key", 0x50539, microphoneKeys),
        key("944", "Microphone PF2 Key", 0x5053A, microphoneKeys),
        key("945", "Microphone PF3 Key", 0x5053B, microphoneKeys),
        key("946", "Microphone PF4 Key", 0x5053C, microphoneKeys),
        pick("947", "Cursor Shift", 0x5053D, RadioSettings.cursorShiftOptions),
        write("948", "Secret Access Code", 0x1080, 3, .digits,
              "TM-D750A only. Three digits, the same as in the handheld that controls this radio"),
        toggle("949", "Remote Answer Back", 0x51804, "TM-D750A only. The radio transmits a reply to the handheld that controls it"),
    ])

    private static let dateLockUnits = TMD750MenuSection(title: "Time, Lock and Units", menus: [
        menu("950", "Time Zone", options("Time Zone", 0x5053E, RadioSettings.timeZoneOptions)),
        toggle("951", "NTP Auto Correction", 0x51807),
        write("952", "NTP Server Address", 0x51808, 50),
        TMD750Menu(number: "960", title: "Key Lock Type", fields: bits(["Key Lock", "Frequency Lock"], 0x5053F)),
        toggle("961", "DTMF Keys Lock", 0x50540),
        toggle("962", "Microphone Keys Lock", 0x50541),
        pick("970", "Speed and Distance", 0x50542, RadioSettings.speedUnitOptions),
        pick("971", "Altitude and Rain", 0x50543, RadioSettings.altUnitOptions),
        pick("972", "Temperature", 0x50544, RadioSettings.tempUnitOptions),
        pick("973", "Latitude and Longitude", 0x50545, RadioSettings.latLonOptions),
        pick("974", "Grid Square Format", 0x50546, RadioSettings.gridSquareOptions),
    ])

    private static let interfaces = TMD750MenuSection(title: "Interfaces and System", menus: [
        pick("850", "SD Card Slot", 0x4F007, ["Main Unit", "Operation Panel"]),
        pick("980", "USB Function", 0x50547, ["COM and AF In/Out", "Mass Storage"],
             "With Mass Storage, the app cannot reach the radio by USB"),
        pick("981", "USB Audio In/Out", 0x50502, ["Off", "AF", "External Data"]),
        pick("982", "GPS Output Port", 0x50548, ports),
        pick("983", "APRS Output Port", 0x50549, ports),
        pick("984", "KISS Port", 0x5054A, ports),
        pick("985", "DV and DR Port", 0x5054B, ports),
        pick("986", "DV Gateway Port", 0x5054D, ports),
        pick("987", "External Data Band", 0x5142F, ["A Band", "B Band"]),
        pick("988", "External Data Speed", 0x51430, ["1200 bps", "9600 bps"]),
        pick("989", "Squelch Control Output Source", 0x51435, ["Off", "Busy", "Squelch", "TX", "Busy or TX", "Squelch or TX"]),
        pick("990", "Language", 0x1092, RadioSettings.languageOptions),
        pick("991", "Auto Power Off", 0x50534, units(["Off", "30", "60", "90", "120", "180"], "min")),
    ])
}
