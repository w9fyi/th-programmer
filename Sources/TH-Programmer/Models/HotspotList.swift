// HotspotList.swift — The D-STAR hotspot list (Menu 230)
//
// The TH-D75 and TM-D750 keep the list at the same address in the same form:
// 30 records of 80 bytes, three to a 256-byte page. Used records are chained
// by slot number, and the last page ends with the first and last slot numbers.
// Checked on a TH-D75 holding a hotspot, and by comparing the repeater lists
// of both radios, which use the same records.

import Foundation

struct Hotspot: Equatable, Sendable {
    static let size = 80

    /// The stored record, including bytes this app gives no meaning to.
    fileprivate(set) var record: Data

    var name: String { text(0..<16) }
    var subName: String { text(16..<32) }
    var rpt1: String { text(32..<40) }
    var rpt2: String { text(40..<48) }
    var frequency: UInt32 { (0..<4).reduce(0) { $0 | UInt32(record[48 + $1]) << (8 * $1) } }

    fileprivate init(record: Data) { self.record = Data(record) }

    /// A new simplex hotspot. The other bytes are those a TH-D75 stored for one
    /// whose position was not set.
    init(_ entry: HotspotEntry) {
        record = Data(repeating: 0, count: 56) + Data(repeating: 0xFF, count: 8)
        record += Data([0, 0, 0x24, 0, 0, 0, 0, 0, 0, 0, 0, 0x0E, 0xFF, 0xFF, 0xFF, 0xFF])
        change(to: entry)
    }

    var entry: HotspotEntry {
        HotspotEntry(name: name, subName: subName, rpt1: rpt1, rpt2: rpt2, frequency: frequency)
    }

    /// Stores what differs, and leaves every other byte alone.
    fileprivate mutating func change(to new: HotspotEntry) {
        let old = entry
        if new.name != old.name { setText(new.name, 0..<16) }
        if new.subName != old.subName { setText(new.subName, 16..<32) }
        if new.rpt1 != old.rpt1 { setText(new.rpt1, 32..<40) }
        if new.rpt2 != old.rpt2 { setText(new.rpt2, 40..<48) }
        if new.frequency != old.frequency {
            for i in 0..<4 { record[48 + i] = UInt8(new.frequency >> (8 * UInt32(i)) & 0xFF) }
        }
    }

    private mutating func setText(_ text: String, _ range: Range<Int>) {
        let bytes = Data(text.utf8.prefix(range.count))
        record.replaceSubrange(range, with: bytes + Data(repeating: 0, count: range.count - bytes.count))
    }

    fileprivate var isEmpty: Bool { record[75] & 0x10 != 0 }
    fileprivate var previous: UInt16 {
        get { record.word(76) }
        set { record.setWord(76, newValue) }
    }
    fileprivate var next: UInt16 {
        get { record.word(78) }
        set { record.setWord(78, newValue) }
    }

    /// True if both would reach the same hotspot, wherever they sit in a list.
    func matches(_ other: Hotspot) -> Bool {
        name == other.name && rpt1 == other.rpt1 && rpt2 == other.rpt2 && frequency == other.frequency
    }

    private func text(_ range: Range<Int>) -> String {
        String(decoding: record[range].prefix { $0 != 0 && $0 != 0xFF }, as: UTF8.self)
            .trimmingCharacters(in: .whitespaces)
    }
}

/// The parts of a hotspot the app edits.
struct HotspotEntry: Equatable, Sendable {
    var name = "", subName = "", rpt1 = "", rpt2 = ""
    var frequency: UInt32 = 0

    func check() throws {
        guard !name.isEmpty else { throw HandheldListError.notValid("Enter a name for the hotspot.") }
        guard !rpt1.isEmpty else { throw HandheldListError.notValid("Enter the hotspot’s RPT1 callsign.") }
        guard (108_000_000...524_000_000).contains(frequency) else {
            throw HandheldListError.notValid("Enter a frequency from 108 to 524 megahertz.")
        }
        guard frequency % 5_000 == 0 || frequency % 6_250 == 0 else {
            throw HandheldListError.notValid("Enter a frequency in steps of 5 or 6.25 kilohertz.")
        }
    }
}

enum HotspotListError: Error, LocalizedError, Equatable {
    case damaged
    case full(room: Int, needed: Int)
    case outOfRange(String)

    var errorDescription: String? {
        switch self {
        case .damaged:
            return "The hotspot list on this radio is not in the expected form. Nothing was written."
        case .full(let room, let needed):
            return "The TM-D750 holds \(HotspotList.capacity) hotspots and has room for \(room) more, "
                + "but \(needed) need adding. Nothing was written."
        case .outOfRange(let name):
            return "The hotspot \(name) is outside the TM-D750’s 108 to 524 megahertz range. Nothing was written."
        }
    }
}

struct HotspotList: Equatable, Sendable {
    static let addresses = 0x49400..<0x49E00
    static let capacity = 30
    private static let ends = 0x9F0
    private static let none: UInt16 = 0xFFFF

    /// The list's ten pages as stored.
    let pages: Data
    /// The hotspots in the order the radio shows them.
    let hotspots: [Hotspot]
    private let slots: [Int]

    init(pages: Data) throws {
        let pages = Data(pages)
        guard pages.count == Self.addresses.count else { throw HotspotListError.damaged }
        var hotspots: [Hotspot] = [], slots: [Int] = []
        var slot = pages.word(Self.ends), previous = Self.none
        while slot != Self.none {
            guard slot < Self.capacity, !slots.contains(Int(slot)) else { throw HotspotListError.damaged }
            let hotspot = Self.hotspot(Int(slot), in: pages)
            guard !hotspot.isEmpty, hotspot.previous == previous else { throw HotspotListError.damaged }
            hotspots.append(hotspot)
            slots.append(Int(slot))
            previous = slot
            slot = hotspot.next
        }
        let used = (0..<Self.capacity).filter { !Self.hotspot($0, in: pages).isEmpty }
        guard previous == pages.word(Self.ends + 2), used == slots.sorted() else { throw HotspotListError.damaged }
        self.pages = pages
        self.hotspots = hotspots
        self.slots = slots
    }

    /// The images to store, in order, to add the hotspots that are missing to
    /// the end of the list. New records go in first and are linked last, so an
    /// interruption leaves the existing list as it was. Empty if none are missing.
    func adding(_ new: [Hotspot]) throws -> (added: [Hotspot], steps: [Data]) {
        var added: [Hotspot] = []
        for hotspot in new where !(hotspots + added).contains(where: hotspot.matches) { added.append(hotspot) }
        guard !added.isEmpty else { return ([], []) }
        if let bad = added.first(where: { !(108_000_000...524_000_000).contains($0.frequency) }) {
            throw HotspotListError.outOfRange(bad.name)
        }
        let free = (0..<Self.capacity).filter { !slots.contains($0) }
        guard added.count <= free.count else {
            throw HotspotListError.full(room: free.count, needed: added.count)
        }

        var records = pages
        for (index, hotspot) in added.enumerated() {
            var hotspot = hotspot
            hotspot.previous = index > 0 ? UInt16(free[index - 1]) : slots.last.map(UInt16.init) ?? Self.none
            hotspot.next = index + 1 < added.count ? UInt16(free[index + 1]) : Self.none
            records.replaceSubrange(Self.range(free[index]), with: hotspot.record)
        }
        var linked = records
        if let last = slots.last {
            linked.setWord(Self.range(last).lowerBound + 78, UInt16(free[0]))
        } else {
            linked.setWord(Self.ends, UInt16(free[0]))
        }
        linked.setWord(Self.ends + 2, UInt16(free[added.count - 1]))
        return (added, [records, linked])
    }

    // MARK: Editing

    // A hotspot keeps its slot when it is edited or moved, as the radio may
    // refer to it by that.

    mutating func update(at index: Int, to entry: HotspotEntry) throws {
        guard hotspots.indices.contains(index), hotspots[index].entry != entry else { return }
        try entry.check()
        var hotspot = hotspots[index]
        hotspot.change(to: entry)
        var pages = pages
        pages.replaceSubrange(Self.range(slots[index]), with: hotspot.record)
        self = try Self(pages: pages)
    }

    mutating func add(_ entry: HotspotEntry) throws {
        try entry.check()
        guard let slot = (0..<Self.capacity).first(where: { !slots.contains($0) }) else {
            throw HandheldListError.full("hotspot list")
        }
        var pages = pages
        pages.replaceSubrange(Self.range(slot), with: Hotspot(entry).record)
        self = try Self.linked(pages, slots + [slot])
    }

    mutating func remove(at index: Int) throws {
        guard hotspots.indices.contains(index) else { return }
        var pages = pages, slots = slots
        pages.replaceSubrange(Self.range(slots.remove(at: index)), with: Self.emptyRecord)
        self = try Self.linked(pages, slots)
    }

    mutating func move(from index: Int, to place: Int) throws {
        guard hotspots.indices.contains(index), hotspots.indices.contains(place) else { return }
        var slots = slots
        slots.insert(slots.remove(at: index), at: place)
        self = try Self.linked(pages, slots)
    }

    /// The hotspots of this list that `new` removes, or changes other than in name.
    func changed(in new: HotspotList) -> [Hotspot] {
        zip(slots, hotspots).filter { slot, old in
            guard let index = new.slots.firstIndex(of: slot) else { return true }
            let now = new.hotspots[index]
            return now.rpt1 != old.rpt1 || now.rpt2 != old.rpt2 || now.frequency != old.frequency
        }.map(\.1)
    }

    private static let emptyRecord = Data(repeating: 0, count: 48) + Data(repeating: 0xFF, count: 8)
        + Data(repeating: 0, count: 8) + Data([0xFB]) + Data(repeating: 0xFF, count: 9)
        + Data([0x00, 0xF0, 0xFF, 0xFF, 0xFF, 0xFF])

    private static func linked(_ pages: Data, _ slots: [Int]) throws -> HotspotList {
        var pages = pages
        for (index, slot) in slots.enumerated() {
            let start = range(slot).lowerBound
            pages.setWord(start + 76, index > 0 ? UInt16(slots[index - 1]) : none)
            pages.setWord(start + 78, index + 1 < slots.count ? UInt16(slots[index + 1]) : none)
        }
        pages.setWord(ends, slots.first.map(UInt16.init) ?? none)
        pages.setWord(ends + 2, slots.last.map(UInt16.init) ?? none)
        return try HotspotList(pages: pages)
    }

    private static func range(_ slot: Int) -> Range<Int> {
        let start = slot / 3 * 256 + slot % 3 * Hotspot.size
        return start..<start + Hotspot.size
    }

    private static func hotspot(_ slot: Int, in pages: Data) -> Hotspot { Hotspot(record: pages[range(slot)]) }
}

/// A TH-D75 keeps a copy of what each band uses in DR mode, laid out like a
/// memory channel. Kenwood's menus do not edit or clear a hotspot in use there.
enum DRModeRecord {
    static let page = 0x0600..<0x0700
    private static let starts = [0x90, 0xC0]

    static func uses(_ hotspot: Hotspot, page: Data) -> Bool {
        uses(frequency: hotspot.frequency, rpt1: hotspot.rpt1, rpt2: hotspot.rpt2, page: page)
    }

    static func uses(frequency wanted: UInt32, rpt1: String, rpt2: String, page: Data) -> Bool {
        let page = Data(page)
        return starts.contains { start in
            let record = page.subdata(in: start..<start + 40)
            func text(_ range: Range<Int>) -> String {
                String(decoding: record[range].prefix { $0 != 0 && $0 != 0xFF }, as: UTF8.self).trimmingCharacters(in: .whitespaces)
            }
            let frequency = (0..<4).reduce(UInt32(0)) { $0 | UInt32(record[$1]) << (8 * UInt32($1)) }
            return frequency == wanted && text(23..<31) == rpt1 && text(31..<39) == rpt2
        }
    }
}

private extension Data {
    func word(_ offset: Int) -> UInt16 { UInt16(self[offset]) | UInt16(self[offset + 1]) << 8 }
    mutating func setWord(_ offset: Int, _ value: UInt16) {
        self[offset] = UInt8(value & 0xFF)
        self[offset + 1] = UInt8(value >> 8)
    }
}
