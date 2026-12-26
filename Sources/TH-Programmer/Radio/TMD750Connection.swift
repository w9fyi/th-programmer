// TMD750Connection.swift — TM-D750 programming session
//
// Unlike the TH-D75, the TM-D750 stays at one line speed and is read and
// written a page at a time by address:
//   R addr24 len → W addr24 len data, then 0x06 each way (len 0 means 256)
//   W addr24 len data → 0x06
//   E → 0x06, after which the radio restarts (about 12 seconds)
//
// Only pages holding regular channels are written, and only when a channel in
// them changed. Every page written is read back and compared.

import Foundation

enum TMD750Error: Error, LocalizedError, Equatable {
    case untestedFirmware(String)
    case programmingModeRefused(String)
    case lostSync(String)
    case verifyFailed(Int)
    case changedOnRadio([Int])
    case frequencyOutOfRange([Int])

    var errorDescription: String? {
        switch self {
        case .untestedFirmware(let version):
            return "This TM-D750 has firmware \(version), which this app has not been checked against. Nothing was read or written."
        case .programmingModeRefused(let got):
            return "The TM-D750 did not enter programming mode (\(got.isEmpty ? "no answer" : got)). Nothing was written."
        case .lostSync(let detail):
            return "Contact with the TM-D750 was lost (\(detail)). Turn the radio off and on, then download again to see what it holds."
        case .verifyFailed(let address):
            return "The TM-D750 did not store the page at \(String(address, radix: 16)) correctly. "
                + "The channels from before this upload are in the backup folder."
        case .changedOnRadio(let channels):
            return "These channels were changed on the radio since you downloaded: \(Self.list(channels)). "
                + "Nothing was written. Download again, then redo your edits."
        case .frequencyOutOfRange(let channels):
            return "These channels are outside the TM-D750’s 108 to 524 megahertz range: \(Self.list(channels)). Nothing was written."
        }
    }

    private static func list(_ channels: [Int]) -> String {
        let shown = channels.prefix(10).map(String.init).joined(separator: ", ")
        return channels.count > 10 ? "\(shown), and \(channels.count - 10) more" : shown
    }
}

final class TMD750Connection: @unchecked Sendable {

    private let port: any RadioByteStream
    private var inProgrammingMode = false

    init(port: any RadioByteStream) { self.port = port }

    nonisolated deinit {}

    // MARK: - Operations

    /// Read every regular channel.
    func download(progress: ((CloneProgress) -> Void)? = nil) throws -> MemoryMap {
        try session {
            MemoryMap(data: try readChannels(message: "Reading from TM-D750", progress), model: .tmd750)
        }
    }

    /// Write the channels that differ, and return their numbers.
    ///
    /// - Parameters:
    ///   - baseline: the image last read from this radio. Only channels edited
    ///     since then are written, and an edit is refused if the radio's copy
    ///     has changed too. Nil (an image from a file) writes every difference.
    ///   - backup: receives the radio's channels before anything is written.
    ///     If it throws, nothing is written.
    func upload(_ map: MemoryMap, baseline: Data?, backup: (MemoryMap) throws -> Void,
                progress: ((CloneProgress) -> Void)? = nil) throws -> [Int] {
        precondition(map.model == .tmd750)
        return try session {
            let current = try readChannels(message: "Checking TM-D750", progress)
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
            guard !slots.isEmpty else { return [] }

            try backup(MemoryMap(data: current, model: .tmd750))
            try write(slots, from: map.raw, over: current, progress)
            return slots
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
                for offset in stride(from: 0, to: step.count, by: 256) {
                    let page = step.subdata(in: offset..<offset + 256)
                    guard page != stored.subdata(in: offset..<offset + 256) else { continue }
                    try writePage(HotspotList.addresses.lowerBound + offset, page)
                }
                stored = step
            }
            return added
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

    func readWiFi() throws -> TMD750WiFiRecord {
        try session { try TMD750WiFiRecord(bytes: readPage(TMD750WiFiRecord.address, count: TMD750WiFiRecord.size)) }
    }

    /// Replace the saved network. If the radio stores it wrongly, the earlier
    /// record is put back.
    func writeWiFi(name: String, password: String) throws {
        try TMD750WiFiRecord.check(name: name, password: password)
        try session {
            let address = TMD750WiFiRecord.address
            let old = try TMD750WiFiRecord(bytes: readPage(address, count: TMD750WiFiRecord.size))
            let new = try old.replacing(name: name, password: password)
            guard new != old else { return }
            do {
                try writePage(address, new.bytes)
            } catch TMD750Error.verifyFailed {
                do { try writePage(address, old.bytes) } catch TMD750Error.verifyFailed { throw TMD750WiFiError.notRestored }
                throw TMD750WiFiError.restored
            }
        }
    }

    // MARK: - Session

    private func session<T>(_ body: () throws -> T) throws -> T {
        try port.open(baudRate: 9600, hardwareFlowControl: false, twoStopBits: false)
        var entered = false
        defer {
            if let link = port as? BluetoothLinkStream {
                // Let the restart begin before dropping the connection.
                if entered { Thread.sleep(forTimeInterval: 5) }
                link.disconnect()
            }
            port.close()
        }
        Thread.sleep(forTimeInterval: 0.3)
        port.flushInput()
        // Over Bluetooth the radio holds its first answer: for about 5 seconds
        // after an earlier connection, and 20 or more after a restart. Ask
        // once and wait, so late answers can't pile up.
        try RadioIdentity.require(.tmd750, on: port,
                                  attempts: port.isBluetooth ? 1 : 3, timeout: port.isBluetooth ? 35 : 1)

        let version = try reply(to: "FV", prefix: "FV ")
        guard TMD750.testedFirmware.contains(version) else { throw TMD750Error.untestedFirmware(version) }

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
            throw TMD750Error.lostSync("\(what): \(error.localizedDescription)")
        }
    }

    // MARK: - Pages

    private static func header(_ letter: Character, _ address: Int, _ count: Int) -> Data {
        let page = count == 256 && address % 256 == 0
            && (TMD750.readRanges.contains { $0.contains(address) } || HotspotList.addresses.contains(address))
        let wifi = count == TMD750WiFiRecord.size && address == TMD750WiFiRecord.address
        precondition(page || wifi, "Address outside the TM-D750 areas this app uses")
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
        try framed("writing \(String(address, radix: 16))") {
            try port.write(head + page)
            try expectACK()
        }
        guard try readPage(address, count: page.count) == page else { throw TMD750Error.verifyFailed(address) }
    }

    private func readChannels(message: String, _ progress: ((CloneProgress) -> Void)?) throws -> Data {
        let pages = TMD750.readRanges.flatMap { stride(from: $0.lowerBound, to: $0.upperBound, by: 256) }
        var image = Data(repeating: 0xFF, count: TMD750.imageSize)
        for (done, address) in pages.enumerated() {
            image.replaceSubrange(address..<address + 256, with: try readPage(address))
            progress?(CloneProgress(message: message, current: done + 1, total: pages.count))
        }
        return image
    }

    private func write(_ slots: [Int], from new: Data, over current: Data,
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
        let first = image(current, cleared, [0])
        let second = image(first, slots, [1, 2])
        let third = image(second, slots, [0])

        var work: [(Int, Data)] = []
        for (before, after) in [(current, first), (first, second), (second, third)] {
            for range in TMD750.readRanges {
                for address in stride(from: range.lowerBound, to: range.upperBound, by: 256) {
                    let page = after.subdata(in: address..<address + 256)
                    if page != before.subdata(in: address..<address + 256) { work.append((address, page)) }
                }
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

    static func asyncReadWiFi(portPath: String) async throws -> TMD750WiFiRecord {
        try await Task.detached(priority: .userInitiated) { try TMD750Connection(portPath: portPath).readWiFi() }.value
    }

    static func asyncWriteWiFi(portPath: String, name: String, password: String) async throws {
        try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath).writeWiFi(name: name, password: password)
        }.value
    }

    static func asyncUpload(portPath: String, map: MemoryMap, baseline: Data?, backup: @escaping @Sendable (MemoryMap) throws -> Void,
                            onProgress: @escaping @Sendable (CloneProgress) -> Void) async throws -> [Int] {
        // Work on a copy so edits made while uploading can't change what is sent.
        let copy = MemoryMap(data: map.raw, model: map.model)
        return try await Task.detached(priority: .userInitiated) {
            try TMD750Connection(portPath: portPath)
                .upload(copy, baseline: baseline, backup: backup, progress: onProgress)
        }.value
    }
}
