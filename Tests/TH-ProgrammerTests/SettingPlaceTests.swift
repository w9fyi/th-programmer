// SettingPlaceTests.swift — Each setting is stored where the radio keeps it,
// and saving changes nothing else

import XCTest
@testable import TH_Programmer

final class SettingPlaceTests: XCTestCase {

    nonisolated deinit {}

    /// An image where every byte has some value, so any stray write shows.
    private func filledImage() -> Data {
        var seed: UInt32 = 7
        return Data((0..<MEMORY_SIZE).map { _ in
            seed = seed &* 1_103_515_245 &+ 12_345
            return UInt8(truncatingIfNeeded: seed >> 16)
        })
    }

    private func changes(_ before: Data, _ after: Data) -> [Int: UInt8] {
        XCTAssertEqual(before.count, after.count)
        var result: [Int: UInt8] = [:]
        for i in 0..<before.count where before[i] != after[i] { result[i] = after[i] }
        return result
    }

    /// Changes one setting in a zeroed image and returns the bytes that differ.
    private func edit<S: ImageSettings>(_ type: S.Type, _ change: (inout S) -> Void) -> [Int: UInt8] {
        let map = MemoryMap(data: Data(repeating: 0, count: MEMORY_SIZE))
        let before = map.raw
        var settings = S(from: before)
        change(&settings)
        switch settings {
        case let s as RadioSettings: map.setRadioSettings(s)
        case let s as APRSSettings: map.setAPRSSettings(s)
        case let s as DSTARSettings: map.setDSTARSettings(s)
        default: XCTFail("Unknown settings")
        }
        return changes(before, map.raw)
    }

    // MARK: - Saving leaves everything else alone

    func testSavingWithoutEditsChangesNothing() {
        for image in [filledImage(), Data(repeating: 0xFF, count: MEMORY_SIZE), Data(repeating: 0, count: MEMORY_SIZE)] {
            let map = MemoryMap(data: image)
            map.setRadioSettings(map.radioSettings())
            XCTAssertEqual(changes(image, map.raw), [:], "Radio tab")
            map.setAPRSSettings(map.aprsSettings())
            XCTAssertEqual(changes(image, map.raw), [:], "APRS tab")
            map.setDSTARSettings(map.dstarSettings())
            XCTAssertEqual(changes(image, map.raw), [:], "D-STAR tab")
        }
    }

    func testOneEditInAFilledImageChangesOnlyThatSetting() {
        let image = filledImage()

        let radio = MemoryMap(data: image)
        var r = radio.radioSettings()
        r.voxGain = r.voxGain == 3 ? 4 : 3
        radio.setRadioSettings(r)
        XCTAssertEqual(changes(image, radio.raw), [0x101C: r.voxGain])

        let aprs = MemoryMap(data: image)
        var a = aprs.aprsSettings()
        a.txDelay = a.txDelay == 3 ? 4 : 3
        aprs.setAPRSSettings(a)
        XCTAssertEqual(changes(image, aprs.raw), [0x120F: a.txDelay])

        let dstar = MemoryMap(data: image)
        var d = dstar.dstarSettings()
        d.autoReplyTiming = d.autoReplyTiming == 3 ? 4 : 3
        dstar.setDSTARSettings(d)
        XCTAssertEqual(changes(image, dstar.raw), [0x1A01: d.autoReplyTiming])
    }

    func testNoTwoSettingsShareAPlace() {
        func bits<S>(_ places: [SettingPlace<S>]) -> [Int] {
            places.flatMap { place -> [Int] in
                switch place {
                case let .byte(_, o), let .flag(_, o): return (0..<8).map { o * 8 + $0 }
                case let .word(_, o): return (o * 8..<(o + 2) * 8).map { $0 }
                case let .lowBits(_, o, m), let .bit(_, o, m): return (0..<8).filter { m & (1 << $0) != 0 }.map { o * 8 + $0 }
                case let .text(_, o, n), let .callsign(_, o, n): return (o * 8..<(o + n) * 8).map { $0 }
                case let .bytes(_, o, mask):
                    return mask.enumerated().flatMap { i, m in (0..<8).filter { m & (1 << $0) != 0 }.map { (o + i) * 8 + $0 } }
                }
            }
        }
        // The APRS callsign (0x1200, 9 bytes) and symbol table (0x1367) are written on their own.
        let special = (0x1200 * 8..<0x1209 * 8).map { $0 } + (0x1367 * 8..<0x1368 * 8).map { $0 }
        let all = bits(RadioSettings.places) + bits(APRSSettings.places) + bits(DSTARSettings.places) + special
        XCTAssertEqual(all.count, Set(all).count)
    }

    // MARK: - Settings that used to change another one

    func testRadioSettingsAreStoredInTheirOwnPlace() {
        func check(_ menu: String, _ expected: [Int: UInt8], _ change: (inout RadioSettings) -> Void) {
            XCTAssertEqual(edit(RadioSettings.self, change), expected, "Menu \(menu)")
        }
        check("141", [0x1018: 1]) { $0.autoRepeaterShift = true }
        check("143", [0x101A: 1]) { $0.toneBurstHold = true }
        check("153", [0x101E: 1]) { $0.voxTxOnBusy = true }
        check("161", [0x1020: 6]) { $0.dtmfPause = 6 }
        check("162", [0x1021: 1]) { $0.dtmfTxHold = true }
        check("171", [0x1026: 1]) { $0.cwReverse = true }
        check("180", [0x1027: 1]) { $0.qsoLog = true }
        check("181", [0x1028: 1]) { $0.ledControlRx = true }
        check("181", [0x1028: 2]) { $0.ledControlFmRadio = true }
        check("903", [0x10C0: 0x48, 0x10C1: 0x49]) { $0.powerOnMessage = "HI" }
        check("907", [0x1096: 2]) { $0.infoBacklight = 2 }
        check("918", [0x1097: 3]) { $0.voiceGuidanceSpeed = 3 }
        check("919", [0x1095: 2]) { $0.callsignReadout = 2 }
        check("91A", [0x1075: 6]) { $0.usbAudioOutputLevel = 6 }
        check("923", [0x1094: 1]) { $0.batteryCharging = 1 }
        check("961", [0x1085: 1]) { $0.dtmfLock = true }
        check("962", [0x1086: 1]) { $0.micLock = true }
        check("963", [0x1087: 1]) { $0.volumeLock = true }
        check("970", [0x1088: 2]) { $0.speedUnit = 2 }
        check("971", [0x1089: 1]) { $0.altitudeUnit = 1 }
        check("972", [0x108A: 1]) { $0.tempUnit = 1 }
        check("973", [0x108B: 1]) { $0.latLongUnit = 1 }
        check("974", [0x108C: 2]) { $0.gridSquare = 2 }
        check("980", [0x108D: 1]) { $0.usbFunction = 1 }
        check("981", [0x108E: 1]) { $0.pcOutputGpsInterface = 1 }
        check("982", [0x108F: 1]) { $0.pcOutputAprsInterface = 1 }
        check("983", [0x1090: 1]) { $0.kissInterface = 1 }
        check("984", [0x1091: 1]) { $0.dvDrInterface = 1 }
        check("990", [0x1092: 1]) { $0.language = 1 }
    }

    /// The menus that got their controls on 27 December 2026.
    func testSettingsWithNewControls() {
        XCTAssertEqual(edit(RadioSettings.self) { $0.scanTimeRestart = 5 }, [0x100E: 5], "132")
        XCTAssertEqual(edit(RadioSettings.self) { $0.scanCarrierRestart = 2 }, [0x100F: 2], "133")
        XCTAssertEqual(edit(RadioSettings.self) { $0.callKey = 1 }, [0x1019: 1], "142")
        XCTAssertEqual(edit(RadioSettings.self) { $0.fmRadioAutoMute = 3 }, [0x1041: 3], "701")
        XCTAssertEqual(edit(RadioSettings.self) { $0.displayBacklightTimer = 10 }, [0x1061: 10], "901")
        XCTAssertEqual(edit(APRSSettings.self) { $0.aprsLockFreq = true; $0.aprsLockKey = true }, [0x120A: 5], "509")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.txMessageSelected = 5 }, [0x1A60: 5], "611")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.txMessage5 = "HI" }, [0x1AB1: 0x48, 0x1AB2: 0x49], "611")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.gpsAutoTx = 10 }, [0x1A0C: 10], "632")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.rxBreakInDisplay = 3 }, [0x1A0D: 3], "640")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.rxBreakInSizeSingle = 1 }, [0x1A0E: 1], "641")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.rxBreakInSizeDual = 1 }, [0x1A0F: 1], "642")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.rxBreakInHoldTime = 7 }, [0x1A10: 7], "643")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.callsignAnnounce = 4 }, [0x1A11: 4], "644")
        XCTAssertEqual(edit(DSTARSettings.self) { $0.standbyBeep = true }, [0x1A12: 1], "645")
    }

    /// Menu 631 keeps one bit for each sentence, and the top bit is not ours.
    func testGPSSentencesAreOneBitEach() {
        XCTAssertEqual(DSTARSettings.gpsSentenceNames.count, 7)
        for bit in 0..<7 {
            XCTAssertEqual(edit(DSTARSettings.self) { $0.gpsSentences[bit: bit] = true }, [0x1A0B: 1 << bit])
        }
        let map = MemoryMap(data: Data(repeating: 0xFF, count: MEMORY_SIZE))
        var s = map.dstarSettings()
        s.gpsSentences[bit: 4] = false
        map.setDSTARSettings(s)
        XCTAssertEqual(map.raw[0x1A0B], 0xEF)
    }

    func testStatusTextKeepsItsTXRate() {
        let map = MemoryMap(data: Data(repeating: 0, count: MEMORY_SIZE))
        for start in [0x1230, 0x1260, 0x1290, 0x12C0, 0x1300] { map.raw[start + 42] = 4 }
        var s = map.aprsSettings()
        XCTAssertEqual([s.statusTxRate1, s.statusTxRate2, s.statusTxRate3, s.statusTxRate4, s.statusTxRate5],
                       [4, 4, 4, 4, 4])
        s.statusText1 = String(repeating: "A", count: 50)
        s.statusTxRate5 = 2
        map.setAPRSSettings(s)
        let after = map.aprsSettings()
        XCTAssertEqual(after.statusText1, String(repeating: "A", count: 42))
        XCTAssertEqual(after.statusTxRate1, 4)
        XCTAssertEqual(map.raw[0x132A], 2)
    }

    func testAPRSCallsignLayout() {
        // The radio stores AI5OS-7 as "AI5OS", a zero byte, "-7".
        let map = MemoryMap(data: Data(repeating: 0, count: MEMORY_SIZE))
        map.raw.replaceSubrange(0x1200..<0x1208, with: [0x41, 0x49, 0x35, 0x4F, 0x53, 0, 0x2D, 0x37])
        XCTAssertEqual(map.aprsSettings().myCallsign, "AI5OS")
        XCTAssertEqual(map.aprsSettings().mySSID, 7)

        for (call, ssid) in [("W5KA", 9), ("AI5OS", 15), ("KD5ABC", 15), ("KD5ABC", 0)] as [(String, UInt8)] {
            var s = map.aprsSettings()
            s.myCallsign = call
            s.mySSID = ssid
            map.setAPRSSettings(s)
            XCTAssertEqual(map.aprsSettings().myCallsign, call)
            XCTAssertEqual(map.aprsSettings().mySSID, ssid)
            XCTAssertEqual(map.raw[0x1206], ssid == 0 ? 0 : 0x2D)
            XCTAssertEqual(map.raw[0x1209], 0)
        }
    }

    func testDSTARSettingsAreStoredInTheirOwnPlace() {
        func places(_ change: (inout DSTARSettings) -> Void) -> [Int] {
            edit(DSTARSettings.self, change).keys.sorted()
        }
        let call = "ABCDEFGH"
        XCTAssertEqual(places { $0.myCallsigns[0] = call }, Array(0x02B1..<0x02B9))
        XCTAssertEqual(places { $0.myCallsignMemos[0] = "ID75" }, Array(0x02B9..<0x02BD))
        XCTAssertEqual(places { $0.aBandRPT1 = call }, Array(0x0317..<0x031F))
        XCTAssertEqual(places { $0.aBandRPT2 = call }, Array(0x031F..<0x0327))
        XCTAssertEqual(places { $0.bBandRPT1 = call }, Array(0x033F..<0x0347))
        XCTAssertEqual(places { $0.bBandRPT2 = call }, Array(0x0347..<0x034F))
        XCTAssertEqual(edit(DSTARSettings.self) { $0.digitalCode = 99 }, [0x0327: 99])
        XCTAssertEqual(edit(DSTARSettings.self) { $0.gpsDataTxMode = true }, [0x1A0A: 1])
    }

    func testDigitalSquelchKeepsTheOtherBitsOfItsByte() {
        let map = MemoryMap(data: Data(repeating: 0, count: MEMORY_SIZE))
        map.raw[0x030E] = 0x98
        var s = map.dstarSettings()
        XCTAssertEqual(DSTARSettings.digitalSquelchOptions[Int(s.digitalSquelchType)], "Off")
        s.digitalSquelchType = 2   // Callsign Squelch, seen on the radio as 0x9A
        map.setDSTARSettings(s)
        XCTAssertEqual(map.raw[0x030E], 0x9A)
        s.digitalSquelchType = 1   // Code Squelch
        map.setDSTARSettings(s)
        XCTAssertEqual(map.raw[0x030E], 0x99)
    }

    // MARK: - Choices

    func testChoicesFollowTheStoredOrder() {
        XCTAssertEqual(RadioSettings.micSensOptions, ["High", "Medium", "Low"])
        XCTAssertEqual(RadioSettings.brightnessOptions, ["Low", "Medium", "High"])
        XCTAssertEqual(RadioSettings.backlightOptions, ["Manual", "On", "Auto", "Auto (DC-IN)"])
        XCTAssertEqual(RadioSettings.scanResumeOptions, ["Time", "Carrier", "Seek"])
        XCTAssertEqual(RadioSettings.voxDelayOptions[4], "1500 ms")
        XCTAssertEqual(RadioSettings.voxDelayOptions.count, 7)
        XCTAssertEqual(RadioSettings.beatShiftOptions.count, 8)
        XCTAssertEqual(RadioSettings.balanceOptions.count, 10)
        XCTAssertEqual(APRSSettings.beaconModeOptions, ["Manual", "PTT", "Auto", "SmartBeaconing"])
        XCTAssertEqual(APRSSettings.positionCommentOptions[7], "CUSTOM 0")
        XCTAssertEqual(APRSSettings.positionCommentOptions[14], "EMERGENCY!")
        XCTAssertEqual(DSTARSettings.digitalSquelchOptions, ["Off", "Code Squelch", "Callsign Squelch"])
    }

    func testKeyChoicesMatchTheFactorySettings() {
        // Factory settings from Kenwood's manual, and their values in a real TH-D75 file.
        func name(_ value: UInt8, _ options: [SettingOption]) -> String? {
            options.first { $0.value == value }?.name
        }
        XCTAssertEqual(name(0x0A, RadioSettings.pfKeyOptions), "Balance")
        XCTAssertEqual(name(0x0B, RadioSettings.pfKeyOptions), "GPS")
        XCTAssertEqual(name(0x22, RadioSettings.micKeyOptions), "A/B")
        XCTAssertEqual(name(0x23, RadioSettings.micKeyOptions), "VFO")
        XCTAssertEqual(name(0x24, RadioSettings.micKeyOptions), "MR")
        for options in [RadioSettings.pfKeyOptions, RadioSettings.micKeyOptions] {
            XCTAssertEqual(Set(options.map(\.value)).count, options.count)
        }
    }

    func testSixtyMinuteWeatherScanIsStoredAsTheRadioStoresIt() {
        // Set to 60 minutes on a TH-D75 and downloaded: 3 at 0x1013. An upload of 4 showed Off.
        XCTAssertEqual(RadioSettings.weatherScanOptions.firstIndex(of: "60 min"), 3)
        var data = Data(count: MEMORY_SIZE)
        data[0x1013] = 3
        XCTAssertEqual(RadioSettings(from: data).scanWeatherAuto, 3)
    }

    func testAnUnlistedValueIsShownAndNotReplaced() {
        let options = SettingOption.list(["Off", "On"])
        XCTAssertEqual(SettingOption.including(1, in: options), options)
        XCTAssertEqual(SettingOption.including(9, in: options).last, SettingOption(value: 9, name: "Unknown (9)"))
    }
}
