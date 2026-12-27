// HandheldFileTests.swift — TH-D74, TH-D75 and TM-D750 files, and DR mode

import SwiftUI
import XCTest
@testable import TH_Programmer

final class HandheldFileTests: XCTestCase {

    nonisolated deinit {}

    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func file(_ name: String, label: HandheldModel, tail: Data = Data()) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try (label.header + Data(repeating: 0x11, count: MEMORY_SIZE) + tail).write(to: url)
        return url
    }

    func testHeadersAreWholeAndNameTheRadio() {
        for model in [HandheldModel.d74, .d75] {
            XCTAssertEqual(model.header.count, 256)
            XCTAssertEqual(String(decoding: model.header[16..<22], as: UTF8.self), model.rawValue)
            XCTAssertEqual(model.header[128..<130], Data("K2".utf8))
        }
    }

    func testEachRadioHasItsOwnFileEnding() {
        let map = MemoryMap()
        XCTAssertEqual(map.fileExtension, "d75", "used when the handheld is not known")
        map.handheld = .d74
        XCTAssertEqual(map.fileExtension, "d74")
        let mobile = MemoryMap(data: Data(repeating: 0xFF, count: TMD750.imageSize), model: .tmd750)
        XCTAssertEqual(mobile.fileExtension, "d750ch")
        XCTAssertEqual(mobile.radioName, "TM-D750")
    }

    func testRadioNames() {
        XCTAssertEqual(HandheldModel(radioName: "TH-D74"), .d74)
        XCTAssertEqual(HandheldModel(radioName: "TH-D75"), .d75)
        XCTAssertNil(HandheldModel(radioName: "TM-D750"))
        XCTAssertNil(HandheldModel(radioName: "Radio"))
    }

    func testTHD74FileStaysTHD74() throws {
        let map = try MemoryMap.load(from: file("a.d74", label: .d74))
        XCTAssertEqual(map.handheld, .d74)
        let copy = folder.appendingPathComponent("copy.d74")
        try map.save(to: copy)
        XCTAssertEqual(try Data(contentsOf: copy), try Data(contentsOf: folder.appendingPathComponent("a.d74")))
    }

    func testOldTHD75FileLabelledTHD74IsPutRight() throws {
        let url = try file("a.d75", label: .d74)
        let map = try MemoryMap.load(from: url)
        XCTAssertEqual(map.handheld, .d75)
        try map.save(to: url)
        XCTAssertEqual(try Data(contentsOf: url).prefix(256), HandheldModel.d75.header)
    }

    func testFileWithoutAnEndingKeepsItsLabel() throws {
        let map = try MemoryMap.load(from: file("a", label: .d74))
        XCTAssertNil(map.handheld)
        XCTAssertEqual(map.fileExtension, "d75")
        let copy = folder.appendingPathComponent("copy")
        try map.save(to: copy)
        XCTAssertEqual(try Data(contentsOf: copy).prefix(256), HandheldModel.d74.header)
    }

    /// Kenwood's own files go on after the part this app reads.
    func testSavingKeepsTheRestOfALongerFile() throws {
        let tail = Data((0..<0x50000).map { UInt8(truncatingIfNeeded: $0 &* 7) })
        for model in [HandheldModel.d74, .d75] {
            let url = try file("long.\(model.fileExtension)", label: model, tail: tail)
            let before = try Data(contentsOf: url)
            let map = try MemoryMap.load(from: url)
            map.raw.setUInt8(0x22, at: 0x1013)
            try map.save(to: url)
            let after = try Data(contentsOf: url)
            XCTAssertEqual(after.count, before.count)
            XCTAssertEqual(after.indices.filter { after[$0] != before[$0] }, [256 + 0x1013])
        }
    }

    @MainActor
    func testSavePanelOffersTheRightEnding() {
        let map = MemoryMap()
        map.handheld = .d74
        let panel = MemorySavePanel.make(for: map)
        XCTAssertEqual(panel.nameFieldStringValue, "memory.d74")
        XCTAssertEqual(panel.allowedContentTypes.first?.preferredFilenameExtension, "d74")
        let namer = panel.delegate as? MemorySavePanel.Namer
        XCTAssertEqual(namer?.panel(panel, userEnteredFilename: "test-1", confirmed: true), "test-1.d74")
        XCTAssertEqual(namer?.panel(panel, userEnteredFilename: "test-1.d75", confirmed: true), "test-1.d74", "the ending says which radio it is for")
        XCTAssertEqual(MemorySavePanel.Namer.name("a.d74", ending: "d75"), "a.d74", "the handheld is not known")
        XCTAssertEqual(namer?.panel(panel, userEnteredFilename: "test-1", confirmed: false), "test-1")
    }

    /// The flags are as a TH-D75 holds them. Its scan limits, priority and
    /// weather channels each have a group of their own.
    func testSpecialChannelsKeepTheirGroup() {
        let map = MemoryMap(data: Data(count: MEMORY_SIZE))
        for (number, flags) in [(1000, [0xFF, 0, 0x1E, 0xFF]), (1100, [0xFF, 0, 0x1F, 0xFF]), (1101, [0, 0, 0x20, 0xFF])] as [(Int, [UInt8])] {
            map.raw.replaceSubrange(0x2000 + number * 4..<0x2004 + number * 4, with: flags)
        }
        func group(_ number: Int) -> UInt8 { map.raw[0x2000 + number * 4 + 2] }
        for (number, own) in [(1000, UInt8(0x1E)), (1100, 0x1F)] {
            var channel = map.channel(number: number)
            XCTAssertTrue(channel.empty)
            channel.empty = false; channel.freq = 146_000_000; channel.group = 4; channel.skip = true
            map.setChannel(channel)
            XCTAssertEqual(map.channel(number: number).freq, 146_000_000)
            XCTAssertEqual(group(number), own)
            XCTAssertFalse(map.channel(number: number).skip)
            channel.empty = true
            map.setChannel(channel)
            XCTAssertTrue(map.isEmpty(number: number))
            XCTAssertEqual(group(number), own)
        }

        let before = map.raw
        var weather = map.channel(number: 1101)
        weather.name = "Austin"; weather.freq = 146_000_000
        map.setChannel(weather)
        XCTAssertEqual(map.channel(number: 1101).name, "Austin")
        XCTAssertEqual(before.indices.filter { before[$0] != map.raw[$0] }.count, 6, "only the name")
    }

    /// A TH-D74 keeps many radio and D-STAR settings in other places.
    @MainActor
    func testTHD74AndTMD750SettingsAreClosed() {
        func reason(_ map: MemoryMap?, thd75Only: Bool) -> String? {
            HandheldOnly<EmptyView>.reason(feature: "D-STAR settings", thd75Only: thd75Only, map: map)
        }
        let map = MemoryMap()
        XCTAssertNil(reason(nil, thd75Only: true))
        XCTAssertNil(reason(map, thd75Only: true), "older files don't say which handheld they are from")
        map.handheld = .d75
        XCTAssertNil(reason(map, thd75Only: true))
        map.handheld = .d74
        XCTAssertNil(reason(map, thd75Only: false))
        XCTAssertEqual(reason(map, thd75Only: true),
                       "D-STAR settings can’t be edited for the TH-D74 yet. Its memories are on the Memories tab.")
        let mobile = MemoryMap(data: Data(repeating: 0xFF, count: TMD750.imageSize), model: .tmd750)
        XCTAssertNotNil(reason(mobile, thd75Only: false))
    }

    // MARK: - Where RPT1 and RPT2 come from

    /// The bytes are as downloaded from a TH-D75.
    func testRepeaterCallsAreLockedWhenTheRadioSetsThem() {
        var image = Data(count: MEMORY_SIZE)
        image.setUInt8(2, at: 0x0353)      // A band in DR mode, on a hotspot
        image.setUInt8(0x71, at: 0x0309)
        image.setUInt8(1, at: 0x0363)      // B band on an FM memory channel
        image.setUInt8(0x02, at: 0x0331)
        var settings = DSTARSettings(from: image)
        XCTAssertEqual(settings.aBandCallSource, .repeaterList)
        XCTAssertEqual(settings.bBandCallSource, .memoryChannel)
        XCTAssertNotNil(settings.aBandCallSource.note(band: "A"))
        XCTAssertNotNil(settings.bBandCallSource.note(band: "B"))

        image.setUInt8(0, at: 0x0353)      // both on DV, not on a channel
        image.setUInt8(0x10, at: 0x0309)
        image.setUInt8(0, at: 0x0363)
        image.setUInt8(0x10, at: 0x0331)
        settings = DSTARSettings(from: image)
        XCTAssertEqual(settings.aBandCallSource, .band)
        XCTAssertEqual(settings.bBandCallSource, .band)
        XCTAssertNil(settings.aBandCallSource.note(band: "A"))

        let blank = DSTARSettings(from: Data(repeating: 0xFF, count: MEMORY_SIZE))
        XCTAssertEqual(blank.aBandCallSource, .band)
    }
}

final class WindowTitleTests: XCTestCase {
    func testTitleNamesTheOpenMemoryThenTheChosenRadio() {
        XCTAssertEqual(RadioStore.titleName(memory: "TH-D75", radio: "TM-D750"), "TH-D75")
        XCTAssertEqual(RadioStore.titleName(memory: nil, radio: "TM-D750"), "TM-D750")
        XCTAssertEqual(RadioStore.titleName(memory: nil, radio: "TH-D74"), "TH-D74")
        XCTAssertEqual(RadioStore.titleName(memory: nil, radio: "the radio on USB"), "TH-Programmer")
        XCTAssertEqual(RadioStore.titleName(memory: nil, radio: nil), "TH-Programmer")
    }
}
