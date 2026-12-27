// HandheldLists.swift — The repeater, callsign and FM station lists
//
// On a TH-D75 the callsign list is part of the image the app downloads. The
// other two lie beyond it and are read and written by themselves, as the
// hotspots are. A TM-D750 has the first two, at the same addresses and in the
// same form, and both are read by themselves. Checked against the lists of a
// TH-D75 and a TM-D750 with firmware 1.03, 27 December 2026.

import Foundation

enum HandheldListError: Error, LocalizedError, Equatable {
    case damaged(String)
    case full(String)
    case notValid(String)
    case changedOnRadio
    case notStored
    case hotspotInUse(String)

    var errorDescription: String? {
        switch self {
        case .damaged(let list): return "The \(list) is not in the expected form, so it can’t be edited here."
        case .full(let list): return "The \(list) is full. Remove an entry first."
        case .notValid(let need): return need
        case .changedOnRadio:
            return "This list was changed on the radio after it was read here. Nothing was written. Read it again, then make your changes."
        case .hotspotInUse(let name):
            return "The TH-D75 uses the hotspot \(name) in DR mode, so only its name can be changed. Choose another repeater or hotspot there on the radio, then write again. Nothing was written."
        case .notStored:
            return "The radio did not keep everything that was written. Read the list again to see what it holds. A backup was saved first."
        }
    }
}

// MARK: - Repeaters (Menu 210)

struct ListedRepeater: Identifiable, Equatable, Sendable {
    /// Kenwood's list has repeaters from the 10 metre band to 23 centimetres.
    static let frequencies: ClosedRange<UInt32> = 28_000_000...1_300_000_000

    let slot: Int
    var name: String
    var area: String
    var rpt1: String
    var rpt2: String
    var frequency: UInt32
    var offset: UInt32
    var id: Int { slot }

    func matches(_ search: String) -> Bool {
        search.split(separator: " ").allSatisfy { word in
            [name, area, rpt1, rpt2, ListMegahertz.show(frequency)].contains { $0.localizedCaseInsensitiveContains(word) }
        }
    }
}

/// 1,500 records of 80 bytes, three to a page, chained by slot number in the
/// order the radio shows them. Entries are edited in place, which leaves the
/// chain and the bytes this app gives no meaning to as they are.
struct RepeaterList: Equatable, Sendable {
    static let addresses = 0x2A000..<0x49400
    private static let capacity = 1500
    private static let ends = 0x493F0 - addresses.lowerBound
    private static let title = "repeater list"

    private(set) var pages: Data
    private(set) var repeaters: [ListedRepeater]

    init(pages: Data) throws {
        let pages = Data(pages)
        guard pages.count == Self.addresses.count else { throw HandheldListError.damaged(Self.title) }
        let used = (0..<Self.capacity).filter { pages[Self.start($0) + 75] & 0x10 == 0 }
        let order = try pages.chain(first: pages.word(Self.ends), used: used, capacity: Self.capacity, title: Self.title) {
            (Self.start($0) + 76, Self.start($0) + 78)
        }
        self.pages = pages
        repeaters = order.map { Self.repeater($0, in: pages) }
    }

    mutating func update(_ new: ListedRepeater) throws {
        guard let index = repeaters.firstIndex(where: { $0.slot == new.slot }) else { return }
        let old = repeaters[index]
        guard new != old else { return }
        guard !new.name.isEmpty, !new.rpt1.isEmpty else {
            throw HandheldListError.notValid("A repeater needs a name and an RPT1 callsign.")
        }
        let start = Self.start(new.slot)
        if new.name != old.name { pages.setListText(new.name, at: start, length: 16) }
        if new.area != old.area { pages.setListText(new.area, at: start + 16, length: 16) }
        if new.rpt1 != old.rpt1 { pages.setListText(new.rpt1, at: start + 32, length: 8, fill: 0x20) }
        if new.rpt2 != old.rpt2 { pages.setListText(new.rpt2, at: start + 40, length: 8, fill: new.rpt2.isEmpty ? 0 : 0x20) }
        if new.frequency != old.frequency { pages.setLong(start + 48, new.frequency) }
        if new.offset != old.offset { pages.setLong(start + 52, new.offset) }
        repeaters[index] = Self.repeater(new.slot, in: pages)
    }

    private static func start(_ slot: Int) -> Int { slot / 3 * 256 + slot % 3 * 80 }

    private static func repeater(_ slot: Int, in pages: Data) -> ListedRepeater {
        let start = start(slot)
        return ListedRepeater(slot: slot, name: pages.listText(at: start, length: 16),
                              area: pages.listText(at: start + 16, length: 16),
                              rpt1: pages.listText(at: start + 32, length: 8),
                              rpt2: pages.listText(at: start + 40, length: 8),
                              frequency: pages.long(start + 48), offset: pages.long(start + 52))
    }
}

// MARK: - Callsigns (Menu 220)

struct ListedCallsign: Identifiable, Equatable, Sendable {
    let slot: Int
    var name: String
    var callsign: String
    var id: Int { slot }

    func matches(_ search: String) -> Bool {
        search.split(separator: " ").allSatisfy { word in
            [name, callsign].contains { $0.localizedCaseInsensitiveContains(word) }
        }
    }
}

/// 300 records of 64 bytes, chained like the repeaters. The first entry is the
/// one with none before it. A TM-D750 also has a place for the first and last
/// slot, on the last page of the repeater list; a TH-D75 leaves that empty.
struct CallsignList: Equatable, Sendable {
    static let addresses = 0x25000..<0x29B00
    /// Read and written with the records on a TM-D750.
    static let tmd750Addresses = [addresses, 0x49300..<0x49400]
    private static let ends = 0xF4
    private static let capacity = 300
    private static let size = 64
    private static let title = "callsign list"

    private(set) var records: Data
    private(set) var callsigns: [ListedCallsign] = []
    /// The page with the first and last slot, for a TM-D750.
    private var endsPage: Data?
    var pages: Data { records + (endsPage ?? Data()) }

    /// - Parameter pages: `tmd750Addresses`, one after the other.
    init(tmd750Pages pages: Data) throws {
        let pages = Data(pages)
        guard pages.count == Self.addresses.count + 256 else { throw HandheldListError.damaged(Self.title) }
        records = Data(pages.prefix(Self.addresses.count))
        endsPage = Data(pages.suffix(256))
        try load()
    }

    init(image: Data) throws {
        guard image.count >= Self.addresses.upperBound else { throw HandheldListError.damaged(Self.title) }
        records = Data(image[image.startIndex + Self.addresses.lowerBound..<image.startIndex + Self.addresses.upperBound])
        try load()
    }

    private mutating func load() throws {
        let records = records
        let used = (0..<Self.capacity).filter { records[$0 * Self.size + 59] == 0 }
        let first = used.filter { records.word($0 * Self.size + 60) == Data.noSlot }
        guard first.count == (used.isEmpty ? 0 : 1) else { throw HandheldListError.damaged(Self.title) }
        let order = try records.chain(first: first.first.map(UInt16.init) ?? Data.noSlot, used: used,
                                      capacity: Self.capacity, title: Self.title) {
            ($0 * Self.size + 60, $0 * Self.size + 62)
        }
        callsigns = order.map {
            ListedCallsign(slot: $0, name: records.listText(at: $0 * Self.size, length: 16),
                           callsign: records.listText(at: $0 * Self.size + 16, length: 8, trim: false))
        }
    }

    mutating func update(_ new: ListedCallsign) throws {
        guard let old = callsigns.first(where: { $0.slot == new.slot }), new != old else { return }
        try Self.check(new.callsign)
        let start = new.slot * Self.size
        if new.name != old.name { records.setListText(new.name, at: start, length: 16) }
        if new.callsign != old.callsign { records.setListText(new.callsign, at: start + 16, length: 8) }
        try load()
    }

    /// A list whose entries have no stored ends, as on a TH-D75, stays so.
    private mutating func storeEnds(wasEmpty: Bool) {
        guard var page = endsPage, wasEmpty || page.word(Self.ends) != Data.noSlot else { return }
        page.setWord(Self.ends, callsigns.first.map { UInt16($0.slot) } ?? Data.noSlot)
        page.setWord(Self.ends + 2, callsigns.last.map { UInt16($0.slot) } ?? Data.noSlot)
        endsPage = page
    }

    /// Adds an entry to the end of the list.
    @discardableResult
    mutating func add(name: String, callsign: String) throws -> Int {
        try Self.check(callsign)
        let wasEmpty = callsigns.isEmpty
        guard let slot = (0..<Self.capacity).first(where: { records[$0 * Self.size + 59] != 0 }) else {
            throw HandheldListError.full(Self.title)
        }
        let start = slot * Self.size
        records.replaceSubrange(start..<start + Self.size, with: Data(repeating: 0, count: 56) + [0xFF, 0xFF, 0xFF, 0] + Data(repeating: 0xFF, count: 4))
        records.setListText(name, at: start, length: 16)
        records.setListText(callsign, at: start + 16, length: 8)
        if let last = callsigns.last?.slot {
            records.setWord(last * Self.size + 62, UInt16(slot))
            records.setWord(start + 60, UInt16(last))
        }
        try load()
        storeEnds(wasEmpty: wasEmpty)
        return slot
    }

    mutating func remove(slot: Int) throws {
        guard callsigns.contains(where: { $0.slot == slot }) else { return }
        let start = slot * Self.size
        let previous = records.word(start + 60), next = records.word(start + 62)
        if previous != Data.noSlot { records.setWord(Int(previous) * Self.size + 62, next) }
        if next != Data.noSlot { records.setWord(Int(next) * Self.size + 60, previous) }
        records.replaceSubrange(start..<start + Self.size, with: Data(repeating: 0, count: 56) + Data(repeating: 0xFF, count: 8))
        try load()
        storeEnds(wasEmpty: false)
    }

    func write(to image: inout Data) {
        for (i, byte) in records.enumerated() { image.setUInt8(byte, at: Self.addresses.lowerBound + i) }
    }

    private static func check(_ callsign: String) throws {
        guard !callsign.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw HandheldListError.notValid("Enter a callsign.")
        }
    }
}

// MARK: - FM stations (Menu 710)

struct FMStation: Identifiable, Equatable, Sendable {
    let slot: Int
    /// In hertz, or nil for a free channel.
    var frequency: UInt32?
    var name: String
    var id: Int { slot }
}

/// Ten records of 24 bytes: the frequency, 0 when used and 0xFF when free, the
/// name, and three bytes that are always 0xFF.
struct FMStationList: Equatable, Sendable {
    static let addresses = 0x4CD00..<0x4CE00
    static let capacity = 10
    static let range: ClosedRange<Double> = 76...108
    private static let size = 24

    private(set) var pages: Data

    init(pages: Data) throws {
        let pages = Data(pages)
        guard pages.count == Self.addresses.count,
              (0..<Self.capacity).allSatisfy({ [0x00, 0xFF].contains(pages[$0 * Self.size + 4]) }) else {
            throw HandheldListError.damaged("FM radio list")
        }
        self.pages = pages
    }

    var stations: [FMStation] {
        (0..<Self.capacity).map { slot in
            let start = slot * Self.size
            guard pages[start + 4] == 0 else { return FMStation(slot: slot, frequency: nil, name: "") }
            return FMStation(slot: slot, frequency: pages.long(start), name: pages.listText(at: start + 5, length: 16))
        }
    }

    mutating func update(_ station: FMStation) throws {
        guard (0..<Self.capacity).contains(station.slot), station != stations[station.slot] else { return }
        let start = station.slot * Self.size
        guard let frequency = station.frequency else {
            pages.replaceSubrange(start..<start + 21, with: Data(repeating: 0xFF, count: 5) + Data(repeating: 0, count: 16))
            return
        }
        guard Self.range.contains(Double(frequency) / 1_000_000), frequency % 50_000 == 0 else {
            throw HandheldListError.notValid("Enter 76 to 108 megahertz, in steps of 0.05.")
        }
        pages.setLong(start, frequency)
        pages[start + 4] = 0
        pages.setListText(station.name, at: start + 5, length: 16)
    }
}

// MARK: - Frequencies

enum ListMegahertz {
    /// At least one decimal, and no more than are needed.
    static func show(_ hertz: UInt32) -> String {
        var text = String(format: "%d.%06d", hertz / 1_000_000, hertz % 1_000_000)
        while text.hasSuffix("0"), !text.hasSuffix(".0") { text.removeLast() }
        return text
    }

    static func parse(_ text: String) -> UInt32? {
        let text = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text), value.isFinite, (0...4_000).contains(value) else { return nil }
        return UInt32((value * 1_000_000).rounded())
    }
}

// MARK: - Stored forms

private extension Data {
    static let noSlot: UInt16 = 0xFFFF

    func word(_ offset: Int) -> UInt16 { UInt16(self[offset]) | UInt16(self[offset + 1]) << 8 }
    mutating func setWord(_ offset: Int, _ value: UInt16) {
        self[offset] = UInt8(value & 0xFF)
        self[offset + 1] = UInt8(value >> 8)
    }

    func long(_ offset: Int) -> UInt32 { UInt32(word(offset)) | UInt32(word(offset + 2)) << 16 }
    mutating func setLong(_ offset: Int, _ value: UInt32) {
        setWord(offset, UInt16(value & 0xFFFF))
        setWord(offset + 2, UInt16(value >> 16))
    }

    /// Text up to the first zero or 0xFF byte. The radio's own lists have
    /// accented letters in them.
    func listText(at offset: Int, length: Int, trim: Bool = true) -> String {
        let bytes = self[offset..<offset + length].prefix { $0 != 0 && $0 != 0xFF }
        let text = String(bytes: bytes, encoding: .isoLatin1) ?? ""
        return trim ? text.trimmingCharacters(in: .whitespaces) : text
    }

    mutating func setListText(_ text: String, at offset: Int, length: Int, fill: UInt8 = 0) {
        let bytes = (text.data(using: .isoLatin1, allowLossyConversion: true) ?? Data()).prefix(length)
        replaceSubrange(offset..<offset + length, with: bytes + Data(repeating: fill, count: length - bytes.count))
    }

    /// The used slots in the order of their links. Throws unless the links
    /// lead through every used slot once, forward and back.
    func chain(first: UInt16, used: [Int], capacity: Int, title: String, links: (Int) -> (Int, Int)) throws -> [Int] {
        let isUsed = Set(used)
        var order: [Int] = [], seen = Set<Int>()
        var slot = first, previous = Self.noSlot
        while slot != Self.noSlot {
            let index = Int(slot)
            guard index < capacity, isUsed.contains(index), seen.insert(index).inserted else {
                throw HandheldListError.damaged(title)
            }
            let (back, forward) = links(index)
            guard word(back) == previous else { throw HandheldListError.damaged(title) }
            order.append(index)
            previous = slot
            slot = word(forward)
        }
        guard order.count == used.count else { throw HandheldListError.damaged(title) }
        return order
    }
}
