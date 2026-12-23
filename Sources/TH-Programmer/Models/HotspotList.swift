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

struct HotspotList: Sendable {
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

    private static func range(_ slot: Int) -> Range<Int> {
        let start = slot / 3 * 256 + slot % 3 * Hotspot.size
        return start..<start + Hotspot.size
    }

    private static func hotspot(_ slot: Int, in pages: Data) -> Hotspot { Hotspot(record: pages[range(slot)]) }
}

private extension Data {
    func word(_ offset: Int) -> UInt16 { UInt16(self[offset]) | UInt16(self[offset + 1]) << 8 }
    mutating func setWord(_ offset: Int, _ value: UInt16) {
        self[offset] = UInt8(value & 0xFF)
        self[offset + 1] = UInt8(value >> 8)
    }
}
