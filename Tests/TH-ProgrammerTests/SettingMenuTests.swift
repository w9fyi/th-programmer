// SettingMenuTests.swift — The TH-D75 menus added on 27 December 2026

import AppKit
import SwiftUI
import XCTest
@testable import TH_Programmer

final class SettingMenuTests: XCTestCase {

    nonisolated deinit {}

    /// Changes one setting in a zeroed image, and checks that exactly these
    /// bytes change and that the setting reads back.
    private func check<S: ImageSettings>(_ menu: String, _ expected: [Int: UInt8],
                                         line: UInt = #line, _ change: (inout S) -> Void) {
        let before = Data(repeating: 0, count: MEMORY_SIZE)
        var after = before
        var settings = S(from: before)
        change(&settings)
        settings.write(to: &after)
        var changed: [Int: UInt8] = [:]
        for i in 0..<before.count where before[i] != after[i] { changed[i] = after[i] }
        XCTAssertEqual(changed, expected, "Menu \(menu)", line: line)
        XCTAssertEqual(S(from: after), settings, "Menu \(menu) read back", line: line)
    }

    private func bytes(_ text: String, at start: Int) -> [Int: UInt8] {
        Dictionary(uniqueKeysWithValues: text.utf8.enumerated().map { (start + $0.offset, $0.element) })
    }

    func testRadioMenus() {
        func radio(_ menu: String, _ expected: [Int: UInt8], line: UInt = #line, _ change: (inout RadioSettings) -> Void) {
            check(menu, expected, line: line, change)
        }
        radio("100", [0x758: 0xC0, 0x759: 0xAC, 0x75A: 0x0D, 0x75B: 0x0D, 0x75C: 0x40, 0x75D: 0x31, 0x75E: 0x2C, 0x75F: 0x0D]) {
            $0.vfoLimits[1] = SettingEntry.megahertz(216...259).bytes(from: "219-220")!
        }
        radio("163", bytes("HOME", at: 0x120)) { $0.dtmfNames[2] = "HOME" }
        radio("163", bytes("1*#A 9", at: 0xD0)) { $0.dtmfCodes[9] = "1*#A 9" }
        radio("164", bytes("ECHOTEST", at: 0x298)) { $0.echoLinkNames[9] = "ECHOTEST" }
        radio("164", bytes("9999", at: 0x208)) { $0.echoLinkCodes[1] = "9999" }
        radio("201", bytes("ONE", at: 0x14810)) { $0.groupNames[1] = "ONE" }
        radio("203", [0x10BD: 7]) { $0.groupLinks[29] = 7 }
        radio("400", [0x1100: 1]) { $0.gpsEnabled = true }
        radio("402", [0x1101: 4]) { $0.positionAmbiguity = 4 }
        radio("403", [0x1102: 1]) { $0.gpsOperatingMode = 1 }
        radio("404", [0x1103: 5]) { $0.gpsBatterySaver = 5 }
        radio("405", [0x1104: 1]) { $0.gpsPCOutput = true }
        radio("406", [0x1105: 0x11]) { $0.gpsOutputSentences[bit: 0] = true; $0.gpsOutputSentences[bit: 4] = true }
        radio("410", [0x1106: 1]) { $0.trackLog = true }
        radio("412", [0x1108: 2]) { $0.trackLogMethod = 2 }
        radio("413", [0x1110: 0x08, 0x1111: 0x07]) { $0.trackLogInterval = 1800 }
        radio("414", [0x1112: 0xE7, 0x1113: 0x03]) { $0.trackLogDistance = 999 }
        radio("911", [0x1067: 0x01]) { $0.rxEqualizer = true }
        radio("911", [0x1067: 0x06]) { $0.txEqualizerFM = true; $0.txEqualizerDV = true }
        radio("912", [0x1068: 12, 0x106B: 1]) { $0.txEqualizerLevels[0] = 12; $0.txEqualizerLevels[3] = 1 }
        radio("913", [0x106C: 18, 0x1070: 1]) { $0.rxEqualizerLevels[0] = 18; $0.rxEqualizerLevels[4] = 1 }
        radio("935", bytes("TH-D75", at: 0x10D0)) { $0.bluetoothName = "TH-D75" }
        radio("946", bytes("006", at: 0x1080)) { $0.secretAccessCode = "006" }
        radio("950", [0x1083: 36]) { $0.timeZone = 36 }
        radio("960", [0x1084: 3]) { $0.keyLockKeys = true; $0.keyLockFrequency = true }
        radio("985", [0x1093: 1]) { $0.dvGatewayInterface = 1 }
    }

    func testAPRSMenus() {
        func aprs(_ menu: String, _ expected: [Int: UInt8], line: UInt = #line, _ change: (inout APRSSettings) -> Void) {
            check(menu, expected, line: line, change)
        }
        aprs("504", [0x1378: 1, 0x1379: 3]) { $0.pathRelay = true; $0.pathRelayHops = 3 }
        aprs("504", bytes("TX", at: 0x137A).merging([0x137F: 2]) { a, _ in a }) { $0.pathRegionName = "TX"; $0.pathRegionHops = 2 }
        aprs("504", bytes("W1AW-1,WIDE2-1", at: 0x1380)) { $0.pathOthers[0] = "W1AW-1,WIDE2-1" }
        aprs("504", bytes("A", at: 0x13CF).merging(bytes("B", at: 0x1400)) { a, _ in a }) { $0.pathOthers[1] = "A"; $0.pathOthers[2] = "B" }
        aprs("516", [0x1940: 40, 0x1941: 41, 0x1942: 0xC0, 0x1943: 0x0D, 0x1944: 74, 0x1945: 2, 0x1946: 0x2C, 0x1947: 0x1A, 0x1948: 0x08]) {
            $0.objects[1].position = SettingEntry.position.bytes(from: "40.6892, -74.0445")!
        }
        aprs("516", [0x19C0: 2]) { $0.objectSelected = 2 }
        aprs("516", bytes("NET", at: 0x1909)) { $0.objects[0].name = "NET" }
        aprs("516", [0x1952: 3, 0x1953: 4, 0x1954: 0x5C, 0x1955: 0x59]) {
            $0.objects[1].type = 3; $0.objects[1].method = 4
            $0.objects[1].symbolTable = 0x5C; $0.objects[1].symbolCode = 0x59
        }
        aprs("516", bytes("HI", at: 0x1996)) { $0.objects[2].comment = "HI" }
        aprs("520", [0x1361: 1]) { $0.qsyInStatus = true }
        aprs("521", [0x1362: 1]) { $0.qsyToneNarrow = true }
        aprs("522", [0x1363: 1]) { $0.qsyShiftOffset = true }
        aprs("523", [0x1364: 250]) { $0.qsyLimit = 250 }
        aprs("540", [0x1213: 2]) { $0.waypointFormat = 2 }
        aprs("541", [0x1214: 9]) { $0.waypointLength = 9 }
        aprs("542", [0x1215: 1]) { $0.waypointOutput = 1 }
        aprs("550", [0x1365: 5]) { $0.positionLimit = 5 }
        aprs("551", [0x1366: 0x41]) { $0.filterTypes[bit: 0] = true; $0.filterTypes[bit: 6] = true }
        aprs("560", bytes("73", at: 0x1500)) { $0.userPhrases[0] = "73" }
        aprs("560", bytes("QRX", at: 0x1760)) { $0.userPhrases[19] = "QRX" }
        aprs("561", [0x14B0: 1]) { $0.autoReply = true }
        aprs("562", bytes("*", at: 0x14F5)) { $0.autoReplyTo = "*" }
        aprs("563", [0x14B1: 4]) { $0.autoReplyDelay = 4 }
        aprs("564", bytes("BUSY", at: 0x14B2)) { $0.autoReplyText = "BUSY" }
        aprs("570", [0x185E: 4]) { $0.rxBeep = 4 }
        aprs("571", [0x185F: 1]) { $0.txBeep = true }
        aprs("572", bytes("W1AW-9", at: 0x1860)) { $0.specialCall = "W1AW-9" }
        aprs("573", [0x1869: 2]) { $0.displayArea = 2 }
        aprs("574", [0x186A: 6]) { $0.interruptTime = 6 }
        aprs("575", [0x1219: 1]) { $0.aprsVoice = true }
        aprs("580", [0x146C: 1]) { $0.digipeatMyCall = true }
        aprs("581", [0x146D: 28]) { $0.uiCheck = 28 }
        aprs("582", [0x146E: 1]) { $0.uiDigipeat = true }
        aprs("583", bytes("WIDE1-1,TEMP", at: 0x146F)) { $0.uiDigiAliases = "WIDE1-1,TEMP" }
        aprs("584", [0x14A6: 1]) { $0.uiFlood = true }
        aprs("585", bytes("CA", at: 0x14A7)) { $0.uiFloodAlias = "CA" }
        aprs("586", [0x14AC: 2]) { $0.uiFloodSubstitution = 2 }
        aprs("587", [0x14A0: 1]) { $0.uiTrace = true }
        aprs("588", bytes("WIDE", at: 0x14A1)) { $0.uiTraceAlias = "WIDE" }
        aprs("590", [0x1216: 2]) { $0.pcOutput = 2 }
        aprs("591", bytes("APX", at: 0x1461).merging([0x1460: 1]) { a, _ in a }) { $0.network = 1; $0.altnetAddress = "APX" }
        aprs("592", [0x121A: 2]) { $0.voiceAlert = 2 }
        aprs("593", [0x121B: 12]) { $0.voiceAlertTone = 12 }
        aprs("594", bytes("ALL,QST", at: 0x1800)) { $0.messageGroups = "ALL,QST" }
        aprs("595", bytes("ARES", at: 0x183B)) { $0.bulletinGroups = "ARES" }
    }

    func testGatewayMenus() {
        func dstar(_ menu: String, _ expected: [Int: UInt8], line: UInt = #line, _ change: (inout DSTARSettings) -> Void) {
            check(menu, expected, line: line, change)
        }
        dstar("312", [0x1A21: 2]) { $0.autoReplyMessage = 2 }
        dstar("610", [0x02B0: 1]) { $0.myCallsignInUse = 1 }
        dstar("610", bytes("TEST", at: 0x02BD)) { $0.myCallsigns[1] = "TEST" }
        dstar("610", bytes("test", at: 0x02C5)) { $0.myCallsignMemos[1] = "test" }
        dstar("610", bytes("ID75", at: 0x02F5)) { $0.myCallsignMemos[5] = "ID75" }
        dstar("650", [0x1CA0: 1]) { $0.gatewayMode = 1 }
        dstar("651", [0x1CA1: 5]) { $0.gatewayCallSelected = 5 }
        dstar("651", bytes("W1AW", at: 0x1CA8)) { $0.gatewayCallsigns[0] = "W1AW" }
        dstar("651", bytes("ID75", at: 0x1CEC)) { $0.gatewaySuffixes[5] = "ID75" }
        dstar("652", bytes("DIRECT", at: 0x1CF0)) { $0.gatewayRPT1 = "DIRECT" }
        dstar("653", bytes("DIRECT", at: 0x1CF8)) { $0.gatewayRPT2 = "DIRECT" }
        dstar("654", bytes("TH-D75", at: 0x1AD0)) { $0.gatewayDeviceName = "TH-D75" }
    }

    func testAnObjectsPositionIsLeftAlone() {
        var image = Data(repeating: 0xA5, count: MEMORY_SIZE)
        var s = APRSSettings(from: image)
        s.objects[1].name = "NET"
        s.objects[1].comment = "HI"
        s.write(to: &image)
        XCTAssertEqual(Array(image[0x1940..<0x1949]), [UInt8](repeating: 0xA5, count: 9))
        XCTAssertEqual(image[0x1980], 0xA5)
    }

    /// The bits that share a byte with the directions are kept.
    func testAStoredPosition() {
        var image = Data(repeating: 0xA7, count: MEMORY_SIZE)
        let before = image
        var s = RadioSettings(from: image)
        s.positionSelected = 1
        s.positions[1].name = "HOME"
        s.positions[1].position = SettingEntry.position.bytes(from: "40.6892, -74.0445")!
        s.positions[1].altitude = SettingEntry.altitude.bytes(from: "-1")!
        s.write(to: &image)
        XCTAssertEqual(Array(image[0x1140..<0x1156]), [255, 255, 255, 255, 40, 41, 0xC0, 0x0D, 74, 2, 0x2C, 0x1A, 0xAB, 0xA7]
                       + Array("HOME".utf8) + [0, 0, 0, 0])
        XCTAssertEqual(image[0x11C0], 1)
        XCTAssertEqual((0..<MEMORY_SIZE).filter { image[$0] != before[$0] && !(0x1140..<0x1156).contains($0) }, [0x11C0])
        XCTAssertEqual(SettingEntry.position.show(RadioSettings(from: image).positions[1].position), "40.689200, -74.044500")
    }

    func testChoices() {
        XCTAssertEqual(RadioSettings.txEqualizerOptions.map(\.name).first, "-9 dB")
        XCTAssertEqual(RadioSettings.txEqualizerOptions[9].name, "0 dB")
        XCTAssertEqual(RadioSettings.txEqualizerOptions.map(\.name).last, "+3 dB")
        XCTAssertEqual(RadioSettings.rxEqualizerOptions.map(\.name).last, "+9 dB")
        let zones = Dictionary(uniqueKeysWithValues: RadioSettings.timeZoneOptions.map { ($0.value, $0.name) })
        XCTAssertEqual(zones[36], "UTC-5:00")
        XCTAssertEqual(zones[91], "UTC+8:45")
        XCTAssertEqual(zones[56], "UTC+0:00")
        XCTAssertEqual(zones[42], "UTC-3:30")
        XCTAssertEqual(zones[112], "UTC+14:00")
        XCTAssertEqual(APRSSettings.voiceAlertToneOptions.count, 50)
        XCTAssertEqual(APRSSettings.voiceAlertToneOptions[12], "100.0 Hz")
        XCTAssertEqual(APRSSettings.distanceLimitOptions.last, "2500")
    }

    func testGroupLinkSwitches() {
        var s = RadioSettings()
        s.groupLinks[0] = 9
        s.groupLinks[1] = 2
        s.setGroup(2, linked: true)
        XCTAssertEqual(Array(s.groupLinks.prefix(3)), [9, 2, 0xFF])
        s.setGroup(0, linked: true)
        s.setGroup(9, linked: false)
        XCTAssertEqual(Array(s.groupLinks.prefix(3)), [2, 0, 0xFF])
        XCTAssertEqual(s.groupLinks.count, 30)
        for group in 0..<30 { s.setGroup(group, linked: true) }
        XCTAssertEqual(Set(s.groupLinks), Set((0..<30).map { UInt8($0) }))
    }

    func testWhatCanBeTyped() {
        XCTAssertEqual(SettingTextRule.code(extra: "-*").clean("ja1*é!", maxLength: 9), "JA1*")
        XCTAssertEqual(SettingTextRule.digits.clean("0a067", maxLength: 3), "006")
        XCTAssertEqual(SettingTextRule.text.clean("Hi, 73\n", maxLength: 50), "Hi, 73")
        let list = SettingTextRule.codeList(count: 6, length: 5, extra: "-")
        XCTAssertEqual(list.clean("ares,toolong,", maxLength: 35), "ARES,TOOLO,")
        XCTAssertEqual(list.clean("1,2,3,4,5,6,7", maxLength: 35), "1,2,3,4,5,6")
    }

    func testTypedNumbers() {
        XCTAssertEqual(SettingNumberField.parse("1800", in: 2...1800, decimals: 0), 1800)
        for bad in ["1", "1801", "", "abc", "2.5", "-3", "1e99", "nan"] {
            XCTAssertNil(SettingNumberField.parse(bad, in: 2...1800, decimals: 0), bad)
        }
        XCTAssertEqual(SettingNumberField.parse("0.5", in: 1...999, decimals: 2), 50)
        XCTAssertEqual(SettingNumberField.parse("9.99", in: 1...999, decimals: 2), 999)
        XCTAssertEqual(SettingNumberField.parse("0,25", in: 1...999, decimals: 2), 25)
        XCTAssertNil(SettingNumberField.parse("10", in: 1...999, decimals: 2))
        XCTAssertEqual(SettingNumberField.show(50, decimals: 2), "0.50")
    }

    /// Showing the forms must not change what the image holds, whatever it holds.
    @MainActor
    func testShowingTheFormsChangesNothing() throws {
        final class Box<S> { var value: S; init(_ value: S) { self.value = value } }
        for fill in [UInt8(0), 0xFF, 0x61] {
            let image = Data(repeating: fill, count: MEMORY_SIZE)
            let radio = Box(RadioSettings(from: image)), aprs = Box(APRSSettings(from: image))
            let forms: [(String, AnyView)] = [
                ("radio", AnyView(RadioSettingsForm(settings: Binding(get: { radio.value }, set: { radio.value = $0 })))),
                ("aprs", AnyView(Form { APRSMenuSections(settings: Binding(get: { aprs.value }, set: { aprs.value = $0 })) }.formStyle(.grouped))),
            ]
            for (name, form) in forms {
                let host = NSHostingView(rootView: form.frame(width: 620, height: 5200))
                host.frame = NSRect(x: 0, y: 0, width: 620, height: 5200)
                let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.3))
                if fill == 0, let folder = ProcessInfo.processInfo.environment["FORM_PICTURES"],
                   let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: picture)
                    try picture.representation(using: .png, properties: [:])?
                        .write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
                }
            }
            XCTAssertEqual(radio.value, RadioSettings(from: image), "Radio, filled with \(fill)")
            XCTAssertEqual(aprs.value, APRSSettings(from: image), "APRS, filled with \(fill)")
        }
    }
}
