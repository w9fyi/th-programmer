// HandheldListsTests.swift — The TH-D75's VFO menus, and its three lists

import AppKit
import SwiftUI
import Vision
import XCTest
@testable import TH_Programmer

// MARK: - Menus 103 and 140

final class VFOBandTests: XCTestCase {
    nonisolated deinit {}

    private func changes(in image: Data, _ change: (inout RadioSettings) -> Void) -> [Int: UInt8] {
        var after = image, settings = RadioSettings(from: image)
        change(&settings)
        settings.write(to: &after)
        XCTAssertEqual(RadioSettings(from: after), settings)
        return Dictionary(uniqueKeysWithValues: (0..<image.count).filter { image[$0] != after[$0] }.map { ($0, after[$0]) })
    }

    /// Band A is on its 430 MHz VFO, and band B on a memory channel.
    private func image(mode: UInt8 = 0x10) -> Data {
        var image = Data(count: MEMORY_SIZE)
        for start in [0x300, 0x460, 0x328] {
            for (i, byte) in ([0x20, 0xF2, 0x96, 0x1A] as [UInt8]).enumerated() { image[start + i] = byte }   // 446.1 MHz
            image[start + 9] = mode
        }
        image[0x363] = 1
        return image
    }

    func testOffset() {
        let five = SettingEntry.offset.bytes(from: "5")!
        XCTAssertEqual(five, [0x40, 0x4B, 0x4C, 0x00])
        XCTAssertEqual(changes(in: image()) { $0.offsets[2] = five },
                       [0x464: 0x40, 0x465: 0x4B, 0x466: 0x4C, 0x304: 0x40, 0x305: 0x4B, 0x306: 0x4C], "the VFO in use")
        XCTAssertEqual(changes(in: image()) { $0.offsets[0] = five }, [0x404: 0x40, 0x405: 0x4B, 0x406: 0x4C], "another band")
        XCTAssertEqual(changes(in: image()) { $0.offsets[4] = five }, [0x634: 0x40, 0x635: 0x4B, 0x636: 0x4C], "memory mode")
    }

    /// As a TH-D75 stored it: byte 9 went from 0x10 to 0x68 and back.
    func testNarrowFM() {
        XCTAssertEqual(changes(in: image(mode: 0x00)) { $0.fmNarrow[1] = true }, [0x469: 0x68, 0x309: 0x68])
        XCTAssertEqual(changes(in: image(mode: 0x68)) { $0.fmNarrow[1] = false }, [0x469: 0x00, 0x309: 0x00])
        XCTAssertEqual(changes(in: image(mode: 0x10)) { $0.fmNarrow[1] = true }, [0x469: 0x18, 0x309: 0x18], "DV stays DV")
        XCTAssertEqual(changes(in: image(mode: 0x00)) { $0.fmNarrow[4] = true }, [0x639: 0x68], "memory mode")
    }

    func testOffsetsThatCanBeTyped() {
        for (text, shown) in [("0", "0.00"), ("0.6", "0.60"), ("7.6", "7.60"), ("29.95", "29.95")] {
            XCTAssertEqual(SettingEntry.offset.bytes(from: text).map(SettingEntry.offset.show), shown)
        }
        for bad in ["", "-1", "30", "0.62", "five", "nan", "inf"] { XCTAssertNil(SettingEntry.offset.bytes(from: bad), bad) }
    }
}

// MARK: - Lists

private func link(_ data: inout Data, _ offset: Int, _ value: Int) {
    data[offset] = UInt8(value & 0xFF); data[offset + 1] = UInt8(value >> 8)
}
private func put(_ data: inout Data, _ offset: Int, _ text: String) {
    data.replaceSubrange(offset..<offset + text.utf8.count, with: Data(text.utf8))
}

/// Two repeaters, in slots 4 and 0 in that order.
private func repeaterPages() -> Data {
    var d = Data(count: RepeaterList.addresses.count)
    for slot in 0..<1500 { d[slot / 3 * 256 + slot % 3 * 80 + 75] = 0x10 }
    for (slot, name, previous, next) in [(4, "First", 0xFFFF, 0), (0, "Second", 4, 0xFFFF)] {
        let start = slot / 3 * 256 + slot % 3 * 80
        put(&d, start, name); put(&d, start + 16, "Texas"); put(&d, start + 32, "W5ABC  B"); put(&d, start + 40, "W5ABC  G")
        for (i, byte) in ([0x20, 0xF2, 0x96, 0x1A] as [UInt8]).enumerated() { d[start + 48 + i] = byte }
        d[start + 75] = 0
        link(&d, start + 76, previous); link(&d, start + 78, next)
    }
    link(&d, 0x1F3F0, 4); link(&d, 0x1F3F2, 0)
    return d
}

private func emptyCallsignImage() -> Data {
    var d = Data(count: MEMORY_SIZE)
    for slot in 0..<300 { for i in 56..<64 { d[0x25000 + slot * 64 + i] = 0xFF } }
    return d
}

private func emptyStations() -> Data {
    var d = Data(repeating: 0xFF, count: 256)
    for slot in 0..<10 { for i in 5..<21 { d[slot * 24 + i] = 0 } }
    return d
}

final class HandheldListsTests: XCTestCase {
    nonisolated deinit {}

    func testRepeatersAreEditedInPlace() throws {
        let pages = repeaterPages()
        var list = try RepeaterList(pages: pages)
        XCTAssertEqual(list.repeaters.map(\.name), ["First", "Second"])
        XCTAssertEqual(ListMegahertz.show(list.repeaters[0].frequency), "446.1")
        XCTAssertTrue(list.repeaters[0].matches("w5abc 446"))
        XCTAssertFalse(list.repeaters[0].matches("w5abc 145"))

        var edited = list.repeaters[1]
        edited.name = "Abilene"
        try list.update(edited)
        XCTAssertEqual((0..<pages.count).filter { pages[$0] != list.pages[$0] }, Array(0..<7), "only the name")
        XCTAssertEqual(list.repeaters[1], edited)
        edited.rpt1 = ""
        XCTAssertThrowsError(try list.update(edited))
        XCTAssertEqual(list.repeaters[1].rpt1, "W5ABC  B")
    }

    func testRepeatersAreAddedToTheirGroupAndRemoved() throws {
        var pages = repeaterPages()
        for start in [256 + 80, 0] { pages[start + 71] = 0x32; pages[start + 72] = 0x99; pages[start + 67] = 1; pages[start + 66] = 0x20 }
        pages[72] = 0x9A   // the second is in another group
        // A free place, as the radio leaves it.
        var free = Data(repeating: 0xFF, count: 80)
        for zeros in [0..<48, 56..<64, 74..<75] { free.replaceSubrange(zeros, with: Data(count: zeros.count)) }
        free[64] = 0xFB
        free[75] = 0xF0
        for slot in 0..<1500 where slot != 0 && slot != 4 {
            let start = slot / 3 * 256 + slot % 3 * 80
            pages.replaceSubrange(start..<start + 80, with: free)
        }
        var list = try RepeaterList(pages: pages)
        XCTAssertEqual(list.places.map(\.group), [0x99, 0x9A])
        var new = ListedRepeater(slot: -1, name: "New", area: "Austin", rpt1: "W5XYZ  B", rpt2: "W5XYZ  G", frequency: 440_650_000,
                                 offset: 5_000_000, isPlus: true, place: list.places[0], position: ListedPosition(latitude: 30.5, longitude: -97.75))
        let slot = try list.add(new)
        XCTAssertEqual(list.repeaters.map(\.name), ["First", "New", "Second"], "at the end of its group")
        XCTAssertEqual(slot, 1)
        XCTAssertEqual([UInt8](list.pages[80 + 56..<80 + 68]), [30, 30, 0, 0, 97, 45, 0, 0, 0x08, 2, 0x20, 2])
        XCTAssertEqual(list.repeaters[1].position, new.position)
        XCTAssertEqual(list.repeaters[1].place, new.place)
        try list.remove(slot: slot)
        XCTAssertEqual(list.pages, pages, "as it was")

        new.place = list.places[1]; new.position = nil
        try list.add(new)
        XCTAssertEqual(list.repeaters.map(\.name), ["First", "Second", "New"])
        XCTAssertEqual(try RepeaterList(pages: list.pages), list, "the first and last are right")
        XCTAssertEqual(try RepeaterList(pages: pages).removed(in: list), [])
        try list.remove(slot: 4)
        XCTAssertEqual(list.repeaters.map(\.name), ["Second", "New"])
        try list.remove(slot: 0)
        XCTAssertThrowsError(try list.remove(slot: 1), "one stays")
        new.place = RepeaterPlace(region: 1, country: 1, group: 1)
        XCTAssertThrowsError(try list.add(new))
        new.place = list.places[0]; new.position = ListedPosition(latitude: 91, longitude: 0)
        XCTAssertThrowsError(try list.add(new))
        XCTAssertEqual(list.repeaters.count, 1)
    }

    /// Runs where the copies of the author's radio are, and nowhere else.
    func testRepeatersOfARealTMD750() throws {
        let file = URL(filePath: #filePath)
            .appending(path: "../../../../kenwood-tm-d750/backups/2026-12-23-after-afternoon-restore.img").standardized
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "no copy of a real radio here")
        let image = try Data(contentsOf: file), pages = Data(image[RepeaterList.addresses])
        let names = RepeaterPlaceNames(pages: Data(image[RepeaterPlaceNames.addresses]))
        var list = try RepeaterList(pages: pages)
        XCTAssertEqual(list.places.count, 103)
        XCTAssertTrue(list.places.allSatisfy { names.name(of: $0) != nil })
        let w5 = try XCTUnwrap(list.places.first { names.name(of: $0) == "USA, W5" })
        let slot = try list.add(ListedRepeater(slot: -1, name: "Test", area: "Texas", rpt1: "W5XYZ  B", rpt2: "W5XYZ  G",
                                               frequency: 440_650_000, offset: 5_000_000, isPlus: true, place: w5))
        XCTAssertEqual(slot, 1455)
        XCTAssertEqual(list.repeaters.count, 1456)
        try list.remove(slot: slot)
        XCTAssertEqual(list.pages, pages, "a freed slot looks as the radio's own")
    }

    func testDamagedLinksAreRefused() {
        var broken = repeaterPages()
        link(&broken, 78, 4)   // back to the first: a loop
        XCTAssertThrowsError(try RepeaterList(pages: broken))
        broken = repeaterPages()
        link(&broken, 0x1F3F0, 0)   // the first entry is left out
        XCTAssertThrowsError(try RepeaterList(pages: broken))
        XCTAssertThrowsError(try RepeaterList(pages: Data(count: 256)))
    }

    func testCallsignList() throws {
        var image = emptyCallsignImage()
        var list = try CallsignList(image: image)
        XCTAssertEqual(list.callsigns, [])
        for (name, call) in [("Echo", "       E"), ("Unlink", "       U"), ("CQ", "CQCQCQ")] { try list.add(name: name, callsign: call) }
        XCTAssertEqual(list.callsigns.map(\.name), ["Echo", "Unlink", "CQ"])
        XCTAssertEqual(list.callsigns[0].callsign, "       E", "the spaces count")
        try list.remove(slot: 1)
        XCTAssertEqual(list.callsigns.map(\.slot), [0, 2])
        try list.add(name: "Again", callsign: "W1AW")
        XCTAssertEqual(list.callsigns.map(\.slot), [0, 2, 1], "a free slot is used, at the end of the list")
        try list.remove(slot: 0)
        XCTAssertEqual(list.callsigns.map(\.name), ["CQ", "Again"])
        XCTAssertThrowsError(try list.add(name: "x", callsign: "   "))
        list.write(to: &image)
        XCTAssertEqual(try CallsignList(image: image), list)
        for slot in [2, 1] { try list.remove(slot: slot) }
        list.write(to: &image)
        XCTAssertEqual(image, emptyCallsignImage())
    }

    func testCallsignListIsFullAt300() throws {
        var list = try CallsignList(image: emptyCallsignImage())
        for i in 0..<300 { try list.add(name: "\(i)", callsign: "W1AW") }
        XCTAssertThrowsError(try list.add(name: "x", callsign: "W1AW")) { XCTAssertEqual($0 as? HandheldListError, .full("callsign list")) }
    }

    /// 91.5 MHz in channel 1, as a TH-D75 stored it.
    func testFMStations() throws {
        var list = try FMStationList(pages: emptyStations())
        XCTAssertTrue(list.stations.allSatisfy { $0.frequency == nil })
        try list.update(FMStation(slot: 1, frequency: 91_500_000, name: "KUT"))
        XCTAssertEqual(Array(list.pages[24..<48]), [0xE0, 0x2D, 0x74, 0x05, 0x00] + Array("KUT".utf8) + [UInt8](repeating: 0, count: 13) + [0xFF, 0xFF, 0xFF])
        XCTAssertEqual(list.stations[1], FMStation(slot: 1, frequency: 91_500_000, name: "KUT"))
        for bad: UInt32 in [75_900_000, 108_100_000, 91_520_000] {
            XCTAssertThrowsError(try list.update(FMStation(slot: 2, frequency: bad, name: "")))
        }
        try list.update(FMStation(slot: 1, frequency: nil, name: ""))
        XCTAssertEqual(list.pages, emptyStations())
    }

    /// The lists of a real TH-D75, where a copy of its memory is at hand.
    func testRealLists() throws {
        let file = URL(filePath: #filePath).appending(
            path: "../../../../OpenD74-d75/backups/d75/sd-card-2026-12-27/12272026_061408.d75").standardized
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "no copy of a real radio here")
        let image = Data(try Data(contentsOf: file).dropFirst(256))

        let repeaters = try RepeaterList(pages: image[RepeaterList.addresses])
        XCTAssertEqual(repeaters.repeaters.count, 1457)
        XCTAssertEqual(repeaters.pages, Data(image[RepeaterList.addresses]))
        XCTAssertTrue(repeaters.repeaters.allSatisfy { !$0.name.isEmpty && ListedRepeater.frequencies.contains($0.frequency) })

        let callsigns = try CallsignList(image: image)
        XCTAssertEqual(callsigns.callsigns.count, 291)
        // Adding an entry and removing it again leaves the list as it was.
        var changed = callsigns
        try changed.remove(slot: try changed.add(name: "TEST", callsign: "W1AW"))
        XCTAssertEqual(changed.callsigns, callsigns.callsigns)
        XCTAssertNoThrow(try FMStationList(pages: image[FMStationList.addresses]))

        let hotspots = try HotspotList(pages: image[HotspotList.addresses])
        XCTAssertFalse(hotspots.hotspots.isEmpty)
        for hotspot in hotspots.hotspots {
            XCTAssertEqual(Hotspot(hotspot.entry).record.prefix(76), hotspot.record.prefix(76), "a new one is stored as the radio does it")
        }

        // Showing the settings and saving them unchanged changes nothing.
        var same = Data(image.prefix(MEMORY_SIZE))
        RadioSettings(from: same).write(to: &same)
        XCTAssertEqual(same, Data(image.prefix(MEMORY_SIZE)))
    }

    /// The same for a TM-D750, as it was after a reset.
    func testRealTMD750Lists() throws {
        let file = URL(filePath: #filePath).appending(
            path: "../../../../kenwood-tm-d750/backups/2026-12-22-before-voice-guidance.img").standardized
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "no copy of a real radio here")
        let image = try Data(contentsOf: file)
        XCTAssertEqual(try RepeaterList(pages: image[RepeaterList.addresses]).repeaters.count, 1455)
        let pages = CallsignList.tmd750Addresses.reduce(into: Data()) { $0 += image[$1] }
        let callsigns = try CallsignList(tmd750Pages: pages)
        XCTAssertTrue(callsigns.callsigns.isEmpty)
        var changed = callsigns
        try changed.remove(slot: try changed.add(name: "TEST", callsign: "W1AW"))
        XCTAssertEqual(changed.pages, pages)

        let map = MemoryMap(data: image, model: .tmd750)
        XCTAssertEqual(TMD750.callChannels.map { map.channel(number: $0).name },
                       ["Call VHF (FM)", "Call VHF (DV)", "Call 220M (FM)", "Call 220M (DV)", "Call UHF (FM)", "Call UHF (DV)"])
        XCTAssertTrue(TMD750.callChannels.allSatisfy { TMD750.callProblem(map.channel(number: $0)) == nil })
    }
}

// MARK: - Writing pages

/// A TH-D75 in clone mode that can be read and written.
private final class PageRadio: RadioByteStream, @unchecked Sendable {
    let isBluetooth = false
    var memory = Data(repeating: 0x55, count: 0x50000)
    var written: [Int] = []
    var finished = 0
    var ignoresWrites = false
    private var replies = Data()

    func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func close() {}
    func flushInput() { replies = Data() }
    func isHealthy() -> Bool { true }
    func write(_ data: Data) throws {
        let block = data.count >= 5 ? Int(data[1]) << 8 | Int(data[2]) : 0
        switch (data.first, data.count) {
        case (UInt8(ascii: "R"), 5):
            replies += Data([0x57, data[1], data[2], 0, 0]) + memory[block * 256..<(block + 1) * 256]
        case (UInt8(ascii: "W"), 261):
            written.append(block)
            if !ignoresWrites { memory.replaceSubrange(block * 256..<(block + 1) * 256, with: data.dropFirst(5)) }
            replies.append(0x06)
        case (0x06, 1): replies.append(0x06)
        case (UInt8(ascii: "E"), 1): finished += 1
        default: XCTFail("unexpected \(data as NSData)")
        }
    }
    func read(count: Int, timeout: TimeInterval) throws -> Data {
        guard replies.count >= count else { throw SerialError.timeout(replies.count, count) }
        defer { replies = Data(replies.dropFirst(count)) }
        return Data(replies.prefix(count))
    }
    func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data {
        try read(count: min(maxCount, replies.count), timeout: timeout)
    }
    func readLine(timeout: TimeInterval) throws -> String { throw SerialError.timeout(0, 1) }
}

final class PageWriteTests: XCTestCase {
    nonisolated deinit {}
    private struct NoBackup: Error {}

    private let old = Data(repeating: 0x55, count: 0x400)
    private var new: Data { var d = old; d[0x110] = 1; d[0x3FF] = 2; return d }

    func testOnlyChangedPagesAreWritten() throws {
        let radio = PageRadio()
        var backups: [Data] = []
        try THD75Connection(port: radio).updatePages(at: 0x2A000, from: old, to: new) {
            XCTAssertEqual(radio.written, [], "the backup comes first")
            backups.append($0)
        }
        XCTAssertEqual(backups, [old])
        XCTAssertEqual(radio.written, [0x2A1, 0x2A3])
        XCTAssertEqual(Data(radio.memory[0x2A000..<0x2A400]), new)
        XCTAssertEqual((0..<radio.memory.count).filter { radio.memory[$0] != 0x55 }, [0x2A110, 0x2A3FF])
        XCTAssertEqual(radio.finished, 1)
    }

    func testNothingIsWrittenWhenTheRadioChangedOrNoBackupIsMade() {
        let radio = PageRadio()
        radio.memory[0x2A300] = 9
        XCTAssertThrowsError(try THD75Connection(port: radio).updatePages(at: 0x2A000, from: old, to: new) { _ in XCTFail("no backup") }) {
            XCTAssertEqual($0 as? HandheldListError, .changedOnRadio)
        }
        radio.memory[0x2A300] = 0x55
        XCTAssertThrowsError(try THD75Connection(port: radio).updatePages(at: 0x2A000, from: old, to: new) { _ in throw NoBackup() })
        XCTAssertEqual(radio.written, [])
        XCTAssertEqual(radio.finished, 2)
    }

    func testAnotherPageCanStopTheWrite() throws {
        let radio = PageRadio()
        radio.memory[0x0690] = 7
        XCTAssertThrowsError(try THD75Connection(port: radio).updatePages(
            at: 0x2A000, from: old, to: new,
            checking: (0x0600, { if $0[0x90] == 7 { throw HandheldListError.hotspotInUse("shed") } }),
            backup: { _ in XCTFail("no backup") })) {
            XCTAssertEqual($0 as? HandheldListError, .hotspotInUse("shed"))
        }
        XCTAssertEqual(radio.written, [])
        XCTAssertEqual(radio.finished, 1)
        try THD75Connection(port: radio).updatePages(at: 0x2A000, from: old, to: new, checking: (0x0600, { _ in }), backup: { _ in })
        XCTAssertEqual(radio.written, [0x2A1, 0x2A3])
    }

    func testAWriteThatWasNotKeptIsReported() {
        let radio = PageRadio()
        radio.ignoresWrites = true
        XCTAssertThrowsError(try THD75Connection(port: radio).updatePages(at: 0x2A000, from: old, to: new) { _ in }) {
            XCTAssertEqual($0 as? HandheldListError, .notStored)
        }
        XCTAssertEqual(radio.finished, 1)
    }
}

// MARK: - Screens

private final class Found: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var texts: [String] = []
    func add(_ new: [String]) { lock.withLock { texts += new } }
}

@MainActor
final class RadioSettingsScreenTests: XCTestCase {
    private struct Screen: View {
        let downloaded: RadioSettings
        @State private var settings = RadioSettings()
        // The settings arrive after the form is there, as they do in the app.
        var body: some View { RadioSettingsForm(settings: $settings).onAppear { settings = downloaded } }
    }

    /// Reads the text on the form as it is drawn. Two loops in one section once
    /// drew the offset rows twice and the FM Narrow rows not at all.
    func testEveryRowIsDrawnOnce() throws {
        var image = Data(count: MEMORY_SIZE)
        var settings = RadioSettings(from: image)
        settings.vfoLimits = VFOBand.limits.map {
            SettingEntry.megahertz($0.range).bytes(from: "\($0.range.lowerBound)-\($0.range.upperBound)")!
        }
        settings.offsets = Array(repeating: SettingEntry.offset.bytes(from: "7.6")!, count: VFOBand.offsets.count)
        for i in 0..<5 { settings.positions[i].position = SettingEntry.position.bytes(from: "40.6892, -74.0445")! }
        settings.write(to: &image)
        let host = NSHostingView(rootView: Screen(downloaded: RadioSettings(from: image)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 8000), styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = NSRect(x: 0, y: 0, width: 700, height: 8000)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1))

        // In strips, because small text in a very tall picture is not found.
        // They overlap, and each counts only the text in its own part.
        let whole = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: whole)
        let picture = try XCTUnwrap(whole.cgImage)
        let strip = 1400, margin = 100
        let found = Found()
        DispatchQueue.concurrentPerform(iterations: (picture.height + strip - 1) / strip) { index in
            let own = index * strip..<(index + 1) * strip
            let top = max(own.lowerBound - margin, 0), bottom = min(own.upperBound + margin, picture.height)
            guard let part = picture.cropping(to: CGRect(x: 0, y: top, width: picture.width, height: bottom - top)) else { return }
            let request = VNRecognizeTextRequest()
            request.usesLanguageCorrection = false
            try? VNImageRequestHandler(cgImage: part).perform([request])
            found.add((request.results ?? []).filter { own.contains(top + Int((1 - $0.boundingBox.midY) * CGFloat(bottom - top))) }
                .compactMap { $0.topCandidates(1).first?.string })
        }
        let seen = found.texts
        let plain = { (text: String) in text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let rows = seen.map(plain)
        let wanted = VFOBand.limits.map { "Tuning Range, \($0.name)" } + VFOBand.offsets.map { "Offset, \($0.name)" }
            + VFOBand.narrow.map { "FM Narrow, \($0.name)" }
            + (1...5).flatMap { ["Position \($0) Name", "Position \($0)", "Position \($0) Altitude"] }
            + RadioSettings.equalizerBands.map { "RX \($0)" } + RadioSettings.equalizerBands.prefix(4).map { "TX \($0)" }
        for row in wanted { XCTAssertEqual(rows.filter { $0 == plain(row) }.count, 1, "\(row) in \(seen)") }
        XCTAssertEqual(seen.filter { $0 == "7.60" }.count, VFOBand.offsets.count, "the downloaded offsets are shown")
        XCTAssertEqual(seen.filter { $0.contains("40.689200") }.count, 5, "the downloaded positions are shown")
        for i in 0..<10 { XCTAssertEqual(rows.filter { $0 == "channel\(i)code" }.count, 2, "DTMF and EchoLink channel \(i)") }
    }
}
