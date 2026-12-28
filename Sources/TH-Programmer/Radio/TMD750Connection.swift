// TMD750Connection.swift — TM-D750 programming session
//
// Unlike the TH-D75, the TM-D750 stays at one line speed and is read and
// written a page at a time by address:
//   R addr24 len → W addr24 len data, then 0x06 each way (len 0 means 256)
//   W addr24 len data → 0x06
//   E → 0x06, after which the radio restarts (about 12 seconds)
//
// Only pages holding channels, menu settings, the lists or the Wi-Fi networks are
// written, and only when something in them changed. Every page written is read
// back and compared.

import Foundation

enum TMD750Error: Error, LocalizedError, Equatable {
    case untestedFirmware(String)
    case programmingModeRefused(String)
    case lostSync(String, wrote: Bool)
    case verifyFailed(Int)
    case changedOnRadio([Int])
    case frequencyOutOfRange([Int])
    case settingsChangedOnRadio([String])
    case settingsNotValid([String])
    case unfamiliarSettings
    case clockRefused

    var errorDescription: String? {
        switch self {
        case .clockRefused: return "The TM-D750 did not take the new time. Leave its menus, then try again."
        case .untestedFirmware(let version):
            return "This TM-D750 has firmware \(version), which this app has not been checked against. Nothing was read or written."
        case .programmingModeRefused(let got):
            return "The TM-D750 did not enter programming mode (\(got.isEmpty ? "no answer" : got)). Nothing was written."
        case .lostSync(let detail, let wrote):
            return "Contact with the TM-D750 was lost (\(detail)). " + (wrote
                ? "Part of it may be written. Turn the radio off and on, then read from it again to see what it holds. For channels, settings and lists, the app saved a backup first."
                : "Nothing was written. If the radio shows MCP Mode, turn it off and on. Then try again.")
        case .verifyFailed(let address):
            return "The TM-D750 did not store the page at \(String(address, radix: 16)) correctly. "
                + "What the radio held before this upload is in the backup folder."
        case .changedOnRadio(let channels):
            return "These channels were changed on the radio since you downloaded: \(Self.list(channels)). "
                + "Nothing was written. Download again, then redo your edits."
        case .frequencyOutOfRange(let channels):
            return "These channels are outside the TM-D750’s 108 to 524 megahertz range: \(Self.list(channels)). Nothing was written."
        case .settingsChangedOnRadio(let menus):
            return "These menus were changed on the radio since you downloaded: \(menus.joined(separator: ", ")). "
                + "Nothing was written. Download again, then redo your edits."
        case .settingsNotValid(let menus):
            return "These menus hold values the TM-D750 does not take: \(menus.joined(separator: ", ")). Nothing was written."
        case .unfamiliarSettings:
            return "This TM-D750 stores its settings in a way this app does not know. Nothing was written."
        }
    }

    private static func list(_ channels: [Int]) -> String {
        let shown = channels.prefix(10).map(TMD750.channelName).joined(separator: ", ")
        return channels.count > 10 ? "\(shown), and \(channels.count - 10) more" : shown
    }
}

/// What an upload changed on the radio.
struct TMD750UploadResult: Equatable {
    var channels: [Int] = []
    /// Menu numbers.
    var menus: [String] = []

    var isEmpty: Bool { channels.isEmpty && menus.isEmpty }
}

final class TMD750Connection: @unchecked Sendable {

    private let port: any RadioByteStream
    private var inProgrammingMode = false
    /// True once a page was sent to be stored.
    private var wrote = false

    init(port: any RadioByteStream) { self.port = port }

    nonisolated deinit {}

    // MARK: - Operations

    /// Read every regular channel, and the settings the radio is using.
    func download(progress: ((CloneProgress) -> Void)? = nil) throws -> MemoryMap {
        try session {
            MemoryMap(data: try readImage(message: "Reading from TM-D750", progress), model: .tmd750)
        }
    }

    /// Write the channels and settings that differ, and return what was written.
    ///
    /// - Parameters:
    ///   - baseline: the image last read from this radio. Only channels edited
    ///     since then are written, and an edit is refused if the radio's copy
    ///     has changed too. Nil (an image from a file) writes every difference.
    ///   - includeSettings: false leaves the radio's settings alone.
    ///   - backup: receives what the radio holds before anything is written.
    ///     If it throws, nothing is written.
    func upload(_ map: MemoryMap, baseline: Data?, includeSettings: Bool = true, backup: (MemoryMap) throws -> Void,
                progress: ((CloneProgress) -> Void)? = nil) throws -> TMD750UploadResult {
        precondition(map.model == .tmd750)
        let settings = includeSettings ? TMD750Settings(image: map.raw) : nil
        return try session {
            let current = try readImage(message: "Checking TM-D750", profile: settings?.profile, progress)
            let different = TMD750.changedSlots(from: current, to: map.raw)
            let slots: [Int]
            if let baseline {
                let edited = Set(TMD750.changedSlots(from: baseline, to: map.raw))
                slots = different.filter(edited.contains)
                let conflicts = slots.filter { TMD750.slot($0, in: baseline) != TMD750.slot($0, in: current) }
                guard conflicts.isEmpty else { throw TMD750Error.changedOnRadio(conflicts) }
            } else {
                slots = different
            }
            let outOfRange = slots.filter {
                let channel = map.channel(number: $0)
                return !channel.empty && !(108_000_000...524_000_000).contains(channel.freq)
            }
            guard outOfRange.isEmpty else { throw TMD750Error.frequencyOutOfRange(outOfRange) }
            var changes = TMD750SettingChanges(image: current)
            if let settings {
                // Settings are only written over settings stored the known way.
                guard TMD750Settings(image: current) != nil else { throw TMD750Error.unfamiliarSettings }
                changes = try settings.changes(on: current, baseline: baseline)
            }
            let result = TMD750UploadResult(channels: slots, menus: changes.menus)
            guard !result.isEmpty else { return result }

            try backup(MemoryMap(data: current, model: .tmd750))
            try write(slots, from: map.raw, settings: changes.image, over: current, progress)
            return result
        }
    }

    func readHotspots(progress: ((CloneProgress) -> Void)? = nil) throws -> HotspotList {
        try session { try HotspotList(pages: try readHotspotPages(progress)) }
    }

    /// Add the hotspots the radio doesn't have yet, and return those added.
    /// `backup` receives the stored list first; if it throws, nothing is written.
    func addHotspots(_ hotspots: [Hotspot], backup: (Data) throws -> Void,
                     progress: ((CloneProgress) -> Void)? = nil) throws -> [Hotspot] {
        try session {
            let current = try readHotspotPages(progress)
            let (added, steps) = try HotspotList(pages: current).adding(hotspots)
            guard !added.isEmpty else { return [] }
            try backup(current)
            var stored = current
            for step in steps {
                try writeHotspotPages(step, over: stored)
                stored = step
            }
            return added
        }
    }

    /// Replace the list. If the radio no longer holds `old`, nothing is written.
    func updateHotspots(from old: HotspotList, to new: HotspotList, backup: (Data) throws -> Void,
                        progress: ((CloneProgress) -> Void)? = nil) throws {
        try updateList(at: [HotspotList.addresses], from: old.pages, to: new.pages, backup: backup, progress: progress)
    }

    /// Read whole pages of a list, one range after the other.
    func readList(at ranges: [Range<Int>], message: String, progress: ((CloneProgress) -> Void)? = nil) throws -> Data {
        try session {
            let addresses = Self.pages(of: ranges)
            var pages = Data()
            for (done, address) in addresses.enumerated() {
                pages += try readPage(address)
                progress?(CloneProgress(message: message, current: done + 1, total: addresses.count))
            }
            return pages
        }
    }

    /// Write the pages of a list that were changed. If the radio no longer
    /// holds those pages as they were read, nothing is written.
    func updateList(at ranges: [Range<Int>], from old: Data, to new: Data, backup: (Data) throws -> Void,
                    progress: ((CloneProgress) -> Void)? = nil) throws {
        let addresses = Self.pages(of: ranges)
        precondition(old.count == addresses.count * 256 && new.count == old.count)
        func page(_ index: Int, of list: Data) -> Data { Data(list.dropFirst(index * 256).prefix(256)) }
        let changed = addresses.indices.filter { page($0, of: old) != page($0, of: new) }
        guard !changed.isEmpty else { return }
        try session {
            for (done, index) in changed.enumerated() {
                guard try readPage(addresses[index]) == page(index, of: old) else { throw HandheldListError.changedOnRadio }
                progress?(CloneProgress(message: "Checking the list", current: done + 1, total: changed.count * 2))
            }
            try backup(old)
            for (done, index) in changed.enumerated() {
                try writePage(addresses[index], page(index, of: new))
                progress?(CloneProgress(message: "Writing the list", current: changed.count + done + 1, total: changed.count * 2))
            }
        }
    }

    private static func pages(of ranges: [Range<Int>]) -> [Int] {
        ranges.flatMap { stride(from: $0.lowerBound, to: $0.upperBound, by: 256) }
    }

    private static let lists = [HotspotList.addresses, RepeaterList.addresses, CallsignList.addresses,
                                RepeaterPlaceNames.addresses]

    private func writeHotspotPages(_ new: Data, over stored: Data) throws {
        for offset in stride(from: 0, to: new.count, by: 256) {
            let page = new.subdata(in: offset..<offset + 256)
            guard page != stored.subdata(in: offset..<offset + 256) else { continue }
            try writePage(HotspotList.addresses.lowerBound + offset, page)
        }
    }

    private func readHotspotPages(_ progress: ((CloneProgress) -> Void)?) throws -> Data {
        let addresses = Array(stride(from: HotspotList.addresses.lowerBound, to: HotspotList.addresses.upperBound, by: 256))
        var pages = Data()
        for (done, address) in addresses.enumerated() {
            pages += try readPage(address)
            progress?(CloneProgress(message: "Reading hotspots", current: done + 1, total: addresses.count))
        }
        return pages
    }

    // MARK: - Wi-Fi

    func readWiFi() throws -> TMD750WiFiList { try session { try readWiFiList() } }

    /// Change the saved networks and return them. If the radio stores one
    /// wrongly, the earlier ones are put back.
    func changeWiFi(_ change: (inout TMD750WiFiList) throws -> Void) throws -> TMD750WiFiList {
        try session {
            let old = try readWiFiList()
            var new = old
            try change(&new)
            let places = old.records.indices.filter { old.records[$0] != new.records[$0] }
            func write(_ list: TMD750WiFiList) throws {
                for place in places { try writePage(TMD750WiFiList.addresses[place], list.records[place].bytes) }
            }
            do {
                try write(new)
            } catch TMD750Error.verifyFailed {
                do { try write(old) } catch TMD750Error.verifyFailed { throw TMD750WiFiError.notRestored }
                throw TMD750WiFiError.restored
            }
            return new
        }
    }

    private func readWiFiList() throws -> TMD750WiFiList {
        try TMD750WiFiList(stored: TMD750WiFiList.addresses.map { try readPage($0, count: TMD750WiFiRecord.size) })
    }

    // MARK: - Clock

    /// Set the clock with the command RT, which needs no programming mode and
    /// no restart. Returns what it showed before and after, as YYMMDDHHMMSS.
    func setClock(_ time: () -> String) throws -> (before: String, after: String) {
        defer {
            (port as? BluetoothLinkStream)?.disconnect()
            port.close()
        }
        try identify()
        let before = try reply(to: "RT", prefix: "RT ")
        let wanted = time()
        guard try reply(to: "RT \(wanted)", prefix: "RT ") == wanted else { throw TMD750Error.clockRefused }
        let after = try reply(to: "RT", prefix: "RT ")
        // The seconds may only be right from the next full minute on.
        guard [wanted, time()].contains(where: { $0.prefix(10) == after.prefix(10) }) else { throw TMD750Error.clockRefused }
        return (before, after)
    }

    static func clockText(_ date: Date, in zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "%02d%02d%02d%02d%02d%02d", c.year! % 100, c.month!, c.day!, c.hour!, c.minute!, c.second!)
    }

    // MARK: - Session

    private func session<T>(_ body: () throws -> T) throws -> T {
        var entered = false
        defer {
            if let link = port as? BluetoothLinkStream {
                // Let the restart begin before dropping the connection.
                if entered { Thread.sleep(forTimeInterval: 5) }
                link.disconnect()
            }
            port.close()
        }
        try identify()

        port.flushInput()
        try port.write(Data("0M PROGRAM\r".utf8))
        let answer = try port.readLine(timeout: 3)
        guard answer == "0M" else { throw TMD750Error.programmingModeRefused(answer) }
        inProgrammingMode = true
        entered = true

        do {
            let result = try body()
            try leave()
            return result
        } catch {
            // After lost sync the radio may still be waiting for page bytes, so
            // sending more could be taken as data. `leave` is a no-op then.
            try? leave()
            throw error
        }
    }

    /// Open the port, and check the radio and its firmware.
    private func identify() throws {
        try port.open(baudRate: 9600, hardwareFlowControl: false, twoStopBits: false)
        Thread.sleep(forTimeInterval: 0.3)
        port.flushInput()
        // Over Bluetooth the radio holds its first answer: for about 5 seconds
        // after an earlier connection, and 20 or more after a restart. Ask
        // once and wait, so late answers can't pile up.
        try RadioIdentity.require(.tmd750, on: port,
                                  attempts: port.isBluetooth ? 1 : 3, timeout: port.isBluetooth ? 35 : 1)

        let version = try reply(to: "FV", prefix: "FV ")
        RadioFirmware.note(version, for: "TM-D750")
        guard TMD750.testedFirmware.contains(version) else { throw TMD750Error.untestedFirmware(version) }
    }

    private func reply(to command: String, prefix: String) throws -> String {
        try port.write(Data((command + "\r").utf8))
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            let line = try port.readLine(timeout: max(0.05, deadline.timeIntervalSinceNow))
            if line.hasPrefix(prefix) { return String(line.dropFirst(prefix.count)) }
        }
        return "unknown"
    }

    private func leave() throws {
        guard inProgrammingMode else { return }
        inProgrammingMode = false
        try framed("ending the session") {
            try port.write(Data([UInt8(ascii: "E")]))
            try expectACK()
        }
    }

    /// Run one exchange; any failure inside it means framing can't be trusted.
    private func framed<T>(_ what: String, _ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch {
            inProgrammingMode = false
            throw TMD750Error.lostSync("\(what): \(error.localizedDescription)", wrote: wrote)
        }
    }

    // MARK: - Pages

    private static func header(_ letter: Character, _ address: Int, _ count: Int) -> Data {
        let page = count == 256 && address % 256 == 0
            && (TMD750.readRanges + lists).contains { $0.contains(address) }
        let wifi = count == TMD750WiFiRecord.size && TMD750WiFiList.addresses.contains(address)
        precondition(page || wifi || TMD750Settings.isPage(address, count), "Address outside the TM-D750 areas this app uses")
        return Data([letter.asciiValue!, UInt8(address >> 16 & 0xFF), UInt8(address >> 8 & 0xFF),
                     UInt8(address & 0xFF), UInt8(count & 0xFF)])
    }

    private func expectACK() throws {
        let byte = try port.read(count: 1, timeout: 3)
        guard byte.first == 0x06 else { throw CloneError.unexpectedResponse("06", byte.map { String($0, radix: 16) }.joined()) }
    }

    private func readPage(_ address: Int, count: Int = 256) throws -> Data {
        let request = Self.header("R", address, count)
        return try framed("reading \(String(address, radix: 16))") {
            try port.write(request)
            let head = try port.read(count: 5, timeout: 3)
            let kind = head.first
            guard head.dropFirst().elementsEqual(request.dropFirst()),
                  kind == UInt8(ascii: "W") || kind == UInt8(ascii: "Z") else {
                throw CloneError.unexpectedBlockResponse(address / 256, head)
            }
            // "Z" is a page filled with a single repeated byte.
            let page = kind == UInt8(ascii: "W")
                ? try port.read(count: count, timeout: 3)
                : Data(repeating: try port.read(count: 1, timeout: 3).first!, count: count)
            try port.write(Data([0x06]))
            try expectACK()
            return page
        }
    }

    private func writePage(_ address: Int, _ page: Data) throws {
        let head = Self.header("W", address, page.count)
        wrote = true
        try framed("writing \(String(address, radix: 16))") {
            try port.write(head + page)
            try expectACK()
        }
        guard try readPage(address, count: page.count) == page else { throw TMD750Error.verifyFailed(address) }
    }

    /// The channels, and the settings of the set the radio is using.
    ///
    /// - Parameter profile: another set to read as well.
    private func readImage(message: String, profile: Int? = nil, _ progress: ((CloneProgress) -> Void)?) throws -> Data {
        var image = Data(repeating: 0xFF, count: TMD750.imageSize), done = 0
        // Which set is in use is known only after the first read.
        func read(_ pages: [(address: Int, count: Int)], of total: Int) throws {
            for page in pages {
                image.replaceSubrange(page.address..<page.address + page.count,
                                      with: try readPage(page.address, count: page.count))
                done += 1
                progress?(CloneProgress(message: message, current: done, total: total))
            }
        }
        try read([(TMD750Settings.profilePlace & ~0xFF, 0x100)], of: Self.channelPages.count)
        let profiles = Set([TMD750Settings.profile(in: image)] + (profile.map { [$0] } ?? []))
        let rest = Self.channelPages + TMD750Settings.pages(profiles: profiles).filter { $0.address != TMD750Settings.profilePlace & ~0xFF }
        try read(rest, of: rest.count + 1)
        return image
    }

    private static let channelPages: [(address: Int, count: Int)] = TMD750.readRanges.flatMap {
        stride(from: $0.lowerBound, to: $0.upperBound, by: 256).map { ($0, 256) }
    }

    private func write(_ slots: [Int], from new: Data, settings: Data, over current: Data,
                       _ progress: ((CloneProgress) -> Void)?) throws {
        // Three passes, so an interruption never leaves a used slot pointing at
        // half-written data: free cleared slots, write contents, mark used.
        func image(_ base: Data, _ slots: [Int], _ parts: [Int]) -> Data {
            slots.reduce(into: base) { image, slot in
                let ranges = TMD750.slotRanges(slot)
                for part in parts { image.replaceSubrange(ranges[part], with: new.subdata(in: ranges[part])) }
            }
        }
        let cleared = slots.filter { new[TMD750.slotRanges($0)[0].lowerBound] == 0xFF }
        // `settings` is the radio's own memory with the new settings in it.
        let first = image(settings, cleared, [0])
        let second = image(first, slots, [1, 2])
        let third = image(second, slots, [0])

        let pages = Self.channelPages + TMD750Settings.pages(profiles: Set(0...5))
        var work: [(Int, Data)] = []
        for (before, after) in [(current, settings), (settings, first), (first, second), (second, third)] {
            for page in pages {
                let range = page.address..<page.address + page.count
                let bytes = after.subdata(in: range)
                if bytes != before.subdata(in: range) { work.append((page.address, bytes)) }
            }
        }
        for (done, item) in work.enumerated() {
            try writePage(item.0, item.1)
            progress?(CloneProgress(message: "Writing to TM-D750", current: done + 1, total: work.count))
        }
    }
}

// MARK: - Async wrappers

extension TMD750Connection {
    private convenience init(portPath: String) {
        if let address = THD75BluetoothLink.address(fromPseudoPath: portPath) {
            self.init(port: BluetoothLinkStream(address: address))
        } else {
            self.init(port: SerialPort(path: portPath))
        }
    }

    static func asyncDownload(portPath: String, onProgress: @escaping @Sendable (CloneProgress) -> Void) async throws -> MemoryMap {
        try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath).download(progress: onProgress)
        }.value
    }

    static func asyncReadHotspots(portPath: String, onProgress: @escaping @Sendable (CloneProgress) -> Void) async throws -> HotspotList {
        try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath).readHotspots(progress: onProgress)
        }.value
    }

    static func asyncAddHotspots(portPath: String, hotspots: [Hotspot], backup: @escaping @Sendable (Data) throws -> Void,
                                 onProgress: @escaping @Sendable (CloneProgress) -> Void) async throws -> [Hotspot] {
        try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath).addHotspots(hotspots, backup: backup, progress: onProgress)
        }.value
    }

    static func asyncUpdateHotspots(portPath: String, from old: HotspotList, to new: HotspotList,
                                    backup: @escaping @Sendable (Data) throws -> Void,
                                    onProgress: @escaping @Sendable (CloneProgress) -> Void) async throws {
        try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath).updateHotspots(from: old, to: new, backup: backup, progress: onProgress)
        }.value
    }

    static func asyncReadList(portPath: String, at ranges: [Range<Int>], message: String,
                              onProgress: @escaping @Sendable (CloneProgress) -> Void) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath).readList(at: ranges, message: message, progress: onProgress)
        }.value
    }

    static func asyncUpdateList(portPath: String, at ranges: [Range<Int>], from old: Data, to new: Data,
                                backup: @escaping @Sendable (Data) throws -> Void,
                                onProgress: @escaping @Sendable (CloneProgress) -> Void) async throws {
        try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath).updateList(at: ranges, from: old, to: new, backup: backup, progress: onProgress)
        }.value
    }

    static func asyncReadWiFi(portPath: String) async throws -> TMD750WiFiList {
        try await Task.detached(priority: .userInitiated) { try TMD750Connection(portPath: portPath).readWiFi() }.value
    }

    static func asyncChangeWiFi(portPath: String, _ change: @escaping @Sendable (inout TMD750WiFiList) throws -> Void) async throws -> TMD750WiFiList {
        try await Task.detached(priority: .userInitiated) { try TMD750Connection(portPath: portPath).changeWiFi(change) }.value
    }

    static func asyncSetClock(portPath: String) async throws -> (before: String, after: String) {
        try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath).setClock { clockText(Date()) }
        }.value
    }

    static func asyncUpload(portPath: String, map: MemoryMap, baseline: Data?, includeSettings: Bool,
                            backup: @escaping @Sendable (MemoryMap) throws -> Void,
                            onProgress: @escaping @Sendable (CloneProgress) -> Void) async throws -> TMD750UploadResult {
        // Work on a copy so edits made while uploading can't change what is sent.
        let copy = MemoryMap(data: map.raw, model: map.model)
        return try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath)
                .upload(copy, baseline: baseline, includeSettings: includeSettings, backup: backup, progress: onProgress)
        }.value
    }
}
