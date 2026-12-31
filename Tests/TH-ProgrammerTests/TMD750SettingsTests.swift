// TMD750SettingsTests.swift — TM-D750 menu tables, their storage, and what an upload changes

import SwiftUI
import XCTest
@testable import TH_Programmer

final class TMD750SettingsTests: XCTestCase {

    /// An image with settings in one set. Everything else is unread (0xFF).
    private func image(profile: Int = 0) -> Data {
        var image = Data(repeating: 0xFF, count: TMD750.imageSize)
        for page in TMD750Settings.pages(profiles: [profile]) {
            image.replaceSubrange(page.address..<page.address + page.count, with: Data(count: page.count))
        }
        image.setUInt8(UInt8(profile), at: TMD750Settings.profilePlace)
        let links = 0x50551 + profile * 0x2000
        image.replaceSubrange(links..<links + GROUP_COUNT, with: Data(repeating: 0xFF, count: GROUP_COUNT))
        return image
    }

    private func settings(profile: Int = 0) -> TMD750Settings { TMD750Settings(image: image(profile: profile))! }

    private func field(_ menu: String, _ name: String? = nil) -> TMD750Field {
        let fields = TMD750Settings.allMenus.first { $0.number == menu }!.fields
        return name.map { name in fields.first { $0.name == name }! } ?? fields[0]
    }

    // MARK: Tables

    func testMenusAreUniqueAndNoTwoSettingsShareABit() {
        let menus = TMD750Settings.allMenus
        XCTAssertEqual(Set(menus.map(\.number)).count, menus.count)
        var used: [Int: UInt8] = [:]
        for menu in menus {
            XCTAssertEqual(Set(menu.fields.map(\.id)).count, menu.fields.count, menu.number)
            for field in menu.fields {
                for (i, mask) in field.mask.enumerated() {
                    XCTAssertEqual(used[field.address + i, default: 0] & mask, 0, "\(menu.number) \(field.name)")
                    used[field.address + i, default: 0] |= mask
                }
            }
        }
    }

    func testEverySettingIsReadInEverySet() {
        for profile in 0...5 {
            var read = IndexSet()
            for page in TMD750Settings.pages(profiles: [profile]) { read.insert(integersIn: page.address..<page.address + page.count) }
            for range in TMD750.readRanges { read.insert(integersIn: range) }
            let settings = settings(profile: profile)
            for menu in TMD750Settings.allMenus {
                for field in menu.fields {
                    let start = settings.address(of: field)
                    XCTAssertTrue(read.contains(integersIn: start..<start + field.mask.count), "\(profile) \(menu.number)")
                }
            }
        }
    }

    func testPrivateAndRefusedAreasAreNeverRead() {
        for page in TMD750Settings.pages(profiles: Set(0...5)) {
            let range = page.address..<page.address + page.count
            XCTAssertFalse(range.overlaps(0x1A0..<0x1E0), "the radio stops answering after this")
            for profile in 0..<6 {
                let start = 0x50000 + profile * 0x2000
                XCTAssertFalse(range.overlaps(start + 0x1200..<start + 0x1400), "paired Bluetooth devices")
                XCTAssertFalse(range.overlaps(start + 0x1480..<start + 0x1800), "Wi-Fi networks")
            }
        }
    }

    // MARK: Values

    func testEverySettingCanBeSetAndTouchesOnlyItsOwnBits() {
        let before = settings(profile: 2)
        for menu in TMD750Settings.allMenus {
            for field in menu.fields {
                var after = before
                switch field.kind {
                case .toggle, .narrow: after[isOn: field] = true; XCTAssertTrue(after[isOn: field])
                case let .choice(options, _):
                    let value = options.last!.value
                    after[byte: field] = value; XCTAssertEqual(after[byte: field], value)
                case let .text(rule, length):
                    let text = rule.clean("1A", maxLength: length)
                    after[text: field] = text; XCTAssertEqual(after[text: field], text)
                case let .entry(entry):
                    let typed: String
                    switch entry {
                    case let .number(range, _): typed = "\(range.upperBound)"
                    case let .word(range, decimals, _): typed = decimals == 0 ? "\(range.upperBound)" : "9.99"
                    case .ipAddress: typed = "192.168.0.1"
                    case let .megahertz(range): typed = "\(range.lowerBound)-\(range.upperBound)"
                    case .position: typed = "-12.345678, -98.765432"
                    case .altitude: typed = "-500"
                    case .offset: typed = "7.60"
                    }
                    let bytes = entry.bytes(from: typed)
                    XCTAssertNotNil(bytes, "\(menu.number) \(field.name)")
                    after.set(field, bytes ?? []); XCTAssertEqual(entry.show(after.bytes(field)), typed)
                case .groups: after.setGroup(29, linked: true, field); XCTAssertTrue(after.isGroupLinked(29, field))
                }
                XCTAssertTrue(field.accepts(after.bytes(field)), "\(menu.number) \(field.name)")
                let start = before.address(of: field)
                for (i, own) in field.mask.enumerated() {
                    var mask = own
                    if case .narrow = field.kind { mask = 0x78 }   // FM and NFM go with it
                    XCTAssertEqual((after.image[start + i] ^ before.image[start + i]) & ~mask, 0, "\(menu.number) \(field.name)")
                }
                let range = start..<start + field.mask.count
                var elsewhere = after.image
                elsewhere.replaceSubrange(range, with: before.image.subdata(in: range))
                XCTAssertTrue(elsewhere == before.image, "\(menu.number) \(field.name)")
            }
        }
    }

    func testTypedSettingsAreStoredTheWayTheRadioDoes() {
        XCTAssertEqual(SettingEntry.ipAddress.bytes(from: "192.168.0.1"), [1, 0, 168, 192])
        XCTAssertEqual(SettingEntry.megahertz(136...173).bytes(from: "136-173"),
                       [0x00, 0x32, 0x1B, 0x08, 0x80, 0x07, 0x5F, 0x0A])   // 136 and 174 MHz
        // 40° 41.352', 74° 2.67' W
        XCTAssertEqual(SettingEntry.position.bytes(from: "40.6892, -74.0445"), [40, 41, 0xC0, 0x0D, 74, 2, 0x2C, 0x1A, 0x08])
        XCTAssertEqual(SettingEntry.altitude.bytes(from: "-1"), [255, 255, 255, 255])
        XCTAssertEqual(SettingEntry.word(2...1800, decimals: 0, unit: "").bytes(from: "1800"), [0x08, 0x07])
        for (entry, text) in [(SettingEntry.ipAddress, "192.168.0"), (.ipAddress, "192.168.0.256"), (.megahertz(136...173), "173-136"),
                              (.megahertz(136...173), "136-174"), (.position, "91, 0"), (.position, "40"), (.altitude, "15001"),
                              (.number(1...10, unit: ""), "11"), (.word(2...1800, decimals: 0, unit: ""), "2.5"), (.position, "nan, 0")] {
            XCTAssertNil(entry.bytes(from: text), text)
        }
    }

    func testPositionsKeepEveryStoredDigit() {
        for minutes in stride(from: 0, to: 600_000, by: 37) {
            let bytes: [UInt8] = [89, UInt8(minutes / 10_000), UInt8(minutes % 10_000 & 0xFF), UInt8(minutes % 10_000 >> 8),
                                  179, UInt8(minutes / 10_000), UInt8(minutes % 10_000 & 0xFF), UInt8(minutes % 10_000 >> 8), 0x0C]
            guard minutes > 0 else { continue }
            XCTAssertEqual(SettingEntry.position.bytes(from: SettingEntry.position.show(bytes)), bytes)
        }
    }

    func testSettingsAreFoundOnlyWhereTheyWereRead() {
        XCTAssertNil(TMD750Settings(image: Data(repeating: 0xFF, count: TMD750.imageSize)))
        XCTAssertNil(TMD750Settings(image: Data(count: 100)))
        XCTAssertEqual(settings(profile: 3).profileName, "PM 3")
        var elsewhere = image(profile: 0)
        elsewhere.setUInt8(1, at: TMD750Settings.profilePlace)   // PM 1 is in use, but was not read
        XCTAssertNil(TMD750Settings(image: elsewhere))
        var otherFormat = image()
        otherFormat.setUInt8(1, at: 0x0A)
        XCTAssertNil(TMD750Settings(image: otherFormat))
    }

    func testMenusAreFoundByNumberAndName() {
        func numbers(_ search: String) -> [String] {
            TMD750SettingsView.found(search, in: TMD750Settings.radioSections).flatMap { $0.menus.map(\.number) }
        }
        XCTAssertEqual(numbers("903"), ["903"])
        XCTAssertEqual(numbers("time zone"), ["950"])
        XCTAssertEqual(numbers("nothing like this"), [])
        XCTAssertEqual(numbers("").count, TMD750Settings.radioSections.flatMap(\.menus).count)
    }

    // MARK: Merging

    func testSavingKeepsWhatWasEditedElsewhere() {
        let original = settings()
        var edited = original, newer = original
        edited[isOn: field("920")] = true
        newer[isOn: field("960", "Frequency Lock")] = true
        edited[isOn: field("960", "Key Lock")] = true
        let moved = edited.moved(from: original, to: newer)
        XCTAssertTrue(moved[isOn: field("920")] && moved[isOn: field("960", "Key Lock")] && moved[isOn: field("960", "Frequency Lock")])
    }

    func testOnlyEditedSettingsAreSent() throws {
        let baseline = settings()
        var edited = baseline, radio = baseline
        edited[isOn: field("920")] = true
        radio[isOn: field("110")] = true
        let changes = try edited.changes(on: radio.image, baseline: baseline.image)
        XCTAssertEqual(changes.menus, ["920"])
        XCTAssertTrue(TMD750Settings(image: changes.image)![isOn: field("110")], "the radio's own change stays")

        radio[byte: field("921")] = 3; edited[byte: field("921")] = 5
        XCTAssertThrowsError(try edited.changes(on: radio.image, baseline: baseline.image)) {
            XCTAssertEqual($0 as? TMD750Error, .settingsChangedOnRadio(["921"]))
        }
    }

    func testAFileWithAnUnknownValueIsRefused() {
        var file = settings()
        file[byte: field("921")] = 200
        XCTAssertThrowsError(try file.changes(on: image(), baseline: nil)) {
            XCTAssertEqual($0 as? TMD750Error, .settingsNotValid(["921"]))
        }
    }

    /// The record of a VFO band, and the copy in use when the side is on it.
    func testVFOSettingsReachTheCopyInUse() {
        var image = image(profile: 1)
        let shift = 0x2000
        for (record, hertz) in [(0x50330, UInt32(144_390_000)), (0x503C0, 440_000_000), (0x50128, 144_390_000)] {
            image.setUInt32LE(hertz, at: record + shift)
            image.setUInt32LE(600_000, at: record + shift + 4)
        }
        image.setUInt8(5, at: 0x50164 + shift)
        func edited(_ image: Data, _ menu: String, _ name: String, _ change: (inout TMD750Settings, TMD750Field) -> Void) -> [Int] {
            var settings = TMD750Settings(image: image)!
            change(&settings, field(menu, name))
            return image.indices.filter { image[$0] != settings.image[$0] }.map { $0 - shift }
        }
        let narrow: (inout TMD750Settings, TMD750Field) -> Void = { $0[isOn: $1] = true }
        let offset: (inout TMD750Settings, TMD750Field) -> Void = { $0.set($1, SettingEntry.offset.bytes(from: "5")!) }
        XCTAssertEqual(edited(image, "102", "B Band, 144 MHz", narrow), [0x50131, 0x50339])
        XCTAssertEqual(edited(image, "102", "B Band, 430 MHz", narrow), [0x503C9])
        XCTAssertEqual(edited(image, "140", "B Band, 144 MHz", offset), [0x5012C, 0x5012D, 0x5012E, 0x50334, 0x50335, 0x50336])
        image.setUInt8(1, at: 0x50163 + shift)   // memory mode
        XCTAssertEqual(edited(image, "102", "B Band, 144 MHz", narrow), [0x50339])
        image.setUInt8(0, at: 0x50163 + shift)
        image.setUInt32LE(146_520_000, at: 0x50128 + shift)   // CALL mode
        XCTAssertEqual(edited(image, "102", "B Band, 144 MHz", narrow), [0x50339])
    }

    /// The bytes a TM-D750 stored when its own menus were changed.
    func testNarrowFMAndDigitalSquelchAreStoredTheWayTheRadioDoes() {
        XCTAssertEqual([0x08, 0x38, 0x18, 0x28].map(TMD750VFOBand.withMatchingMode), [0x38, 0x38, 0x18, 0x28])
        XCTAssertEqual([0x00, 0x30, 0x11, 0x33].map(TMD750VFOBand.withMatchingMode), [0x00, 0x00, 0x11, 0x03])
        var image = image()
        image.setUInt8(0x88, at: 0x5010E)
        image.setUInt8(0x80, at: 0x50127)
        var settings = TMD750Settings(image: image)!
        settings[byte: field("620", "A Band")] = 2
        settings[byte: field("621", "A Band")] = 37
        settings[byte: field("850")] = 1
        XCTAssertEqual([0x5010E, 0x50127, 0x4F007].map { settings.image[$0] }, [0x8A, 0xA5, 1])
    }

    /// The cross band repeater's menus are shared by all sets. Menu 949 is not.
    func testRepeaterAndRemoteControlMenusAreStoredWhereTheMapSays() {
        let before = settings(profile: 2)
        var after = before
        after[byte: field("143")] = 2
        after[isOn: field("144")] = true
        after[text: field("145")] = "N0CALL"
        after[byte: field("146")] = 1
        after[byte: field("313")] = 3
        after[text: field("948")] = "123"
        after[isOn: field("949")] = true
        let changed = Dictionary(uniqueKeysWithValues: after.image.indices
            .filter { after.image[$0] != before.image[$0] }.map { ($0, after.image[$0]) })
        var expected: [Int: UInt8] = [0x4F001: 2, 0x4F003: 1, 0x4F004: 1, 0x4F005: 3, 0x51804 + 2 * 0x2000: 1]
        for (i, byte) in "N0CALL".utf8.enumerated() { expected[0x4F05A + i] = byte }
        for (i, byte) in "123".utf8.enumerated() { expected[0x1080 + i] = byte }
        XCTAssertEqual(changed, expected)
    }

    // MARK: A real radio's memory

    /// Runs where the copies of the author's radio are, and nowhere else.
    func testRealRadioMemoryHoldsValuesThisAppKnows() throws {
        let folder = URL(filePath: #filePath).appending(path: "../../../../kenwood-tm-d750/backups").standardized
        let files = ["2026-12-23-restored-with-aprs-band-b.img", "2026-12-23-before-afternoon-restore.img",
                     "2026-12-27-app-download.img"]
            .map { folder.appending(path: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
        try XCTSkipIf(files.isEmpty, "no copies of a real radio here")
        for file in files {
            let image = try Data(contentsOf: file)
            let settings = try XCTUnwrap(TMD750Settings(image: image))
            for menu in TMD750Settings.allMenus {
                for field in menu.fields {
                    XCTAssertTrue(field.accepts(settings.bytes(field)), "\(menu.number) \(field.name) \(settings.bytes(field))")
                    // Showing a setting and storing it again changes nothing.
                    guard case let .entry(entry) = field.kind else { continue }
                    XCTAssertEqual(entry.bytes(from: entry.show(settings.bytes(field))).map { zip($0, field.mask).map { $0 & $1 } },
                                   settings.bytes(field), "\(menu.number) \(field.name)")
                }
            }
        }
    }
}

// MARK: - Screens

@MainActor
final class TMD750SettingsScreenTests: XCTestCase {
    private struct AllMenus: View {
        let sections: [TMD750MenuSection]
        @State var settings: TMD750Settings
        var body: some View {
            VStack {
                ForEach(sections.flatMap(\.menus)) { menu in
                    ForEach(menu.fields) { TMD750FieldView(menu: menu, field: $0, settings: $settings) }
                }
            }
        }
    }

    /// Every control can be laid out, for settings that are all zero.
    func testEveryControlIsDrawn() throws {
        var image = Data(count: TMD750.imageSize)
        image.setUInt8(5, at: TMD750Settings.profilePlace)
        let settings = try XCTUnwrap(TMD750Settings(image: image))
        for sections in [TMD750Settings.radioSections, TMD750Settings.aprsSections, TMD750Settings.dstarSections] {
            let view = NSHostingView(rootView: AllMenus(sections: sections, settings: settings).frame(width: 600))
            view.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(view.fittingSize.height, 500)
        }
    }

    func testEverySettingHasAnUnambiguousSpokenName() {
        for tab in [TMD750Settings.radioSections, TMD750Settings.aprsSections, TMD750Settings.dstarSections] {
            for menu in tab.flatMap(\.menus) {
                XCTAssertFalse(menu.title.isEmpty)
                XCTAssertEqual(Set(menu.fields.map(\.name)).count, menu.fields.count, menu.number)
            }
        }
    }
}
