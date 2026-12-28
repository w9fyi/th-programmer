// CloneUploadTests.swift — An upload carries on after the connection drops

import XCTest
@testable import TH_Programmer

/// Stands in for a TH-D75 in clone mode. It keeps its memory between connections.
private final class FakeRadio: @unchecked Sendable {
    var memory = Data(repeating: 0, count: 172_800)
    var name = "TH-D75"
    var sessions = 0
    var finished = 0
    var blocksReceived: [Int] = []
    /// Blocks at which the radio stops answering, once each.
    var drops: [Int] = []
    /// Connections that fail to open, counted from the second one.
    var refusals = 0
    /// Times it was put into clone mode.
    var entered = 0
}

private final class FakeRadioStream: RadioByteStream, @unchecked Sendable {
    private let radio: FakeRadio
    private var replies = Data()
    private var isOpen = false
    let isBluetooth: Bool
    init(_ radio: FakeRadio, bluetooth: Bool = true) { self.radio = radio; isBluetooth = bluetooth }

    func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {
        if radio.sessions > 0, radio.refusals > 0 { radio.refusals -= 1; throw LinkError.connectFailed("test") }
        radio.sessions += 1
        isOpen = true
    }
    func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func close() { isOpen = false }
    func flushInput() { replies = Data() }
    func isHealthy() -> Bool { isOpen }

    func write(_ data: Data) throws {
        guard isOpen else { throw LinkError.notConnected }
        if data.count == 261, data[0] == UInt8(ascii: "W") {
            let block = Int(data[1]) << 8 | Int(data[2])
            if let drop = radio.drops.firstIndex(of: block) {
                radio.drops.remove(at: drop)
                isOpen = false
                return
            }
            radio.blocksReceived.append(block)
            radio.memory.replaceSubrange(block * 256..<(block + 1) * 256, with: data.dropFirst(5))
            replies.append(0x06)
        } else {
            switch String(decoding: data, as: UTF8.self) {
            case "ID\r": replies += Data("ID \(radio.name)\r".utf8)
            case "TY\r": replies += Data("TY K,2\r".utf8)
            case "FV\r": replies += Data("FV 1.03\r".utf8)
            case "0M PROGRAM\r": radio.entered += 1; replies += Data("0M\r".utf8)
            case "E": radio.finished += 1
            default: XCTFail("unexpected \(data as NSData)")
            }
        }
    }
    func read(count: Int, timeout: TimeInterval) throws -> Data {
        guard replies.count >= count else {
            throw isOpen ? SerialError.timeout(replies.count, count) : SerialError.portDied
        }
        defer { replies = Data(replies.dropFirst(count)) }
        return Data(replies.prefix(count))
    }
    func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data {
        try read(count: min(maxCount, replies.count), timeout: timeout)
    }
    func readLine(timeout: TimeInterval) throws -> String {
        let line = replies.prefix { $0 != 0x0D }
        replies = Data(replies.dropFirst(line.count + 1))
        return String(decoding: line, as: UTF8.self)
    }
}

final class CloneUploadTests: XCTestCase {
    nonisolated deinit {}

    private let map = CloneUploadTests.image(from: .d75)

    private static func image(from handheld: HandheldModel?) -> MemoryMap {
        let map = MemoryMap(data: Data((0..<172_800).map { UInt8(truncatingIfNeeded: $0 / 256 + $0) }))
        map.handheld = handheld
        return map
    }

    private func upload(_ file: MemoryMap? = nil, to radio: FakeRadio, bluetooth: Bool = true, patience: TimeInterval = 20,
                        progress: ((CloneProgress) -> Void)? = nil) throws {
        try THD75Connection.upload(file ?? map, patience: patience, pause: 0, connect: {
            THD75Connection(port: FakeRadioStream(radio, bluetooth: bluetooth))
        }, progress: progress)
    }

    private func assertStops(_ radio: FakeRadio, bluetooth: Bool = true, patience: TimeInterval = 20,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try upload(to: radio, bluetooth: bluetooth, patience: patience), file: file, line: line) { error in
            guard case CloneError.uploadStopped(bluetooth) = error else {
                return XCTFail("\(error)", file: file, line: line)
            }
            XCTAssertTrue(error.localizedDescription.contains("Uploading again is safe"), file: file, line: line)
            XCTAssertEqual(error.localizedDescription.contains("Bluetooth"), bluetooth, file: file, line: line)
        }
        XCTAssertEqual(radio.finished, 0, file: file, line: line)
    }

    func testWritesEveryBlockOnce() throws {
        let radio = FakeRadio()
        try upload(to: radio)
        XCTAssertEqual(radio.memory, map.raw)
        XCTAssertEqual(radio.blocksReceived, Array(0..<675))
        XCTAssertEqual([radio.sessions, radio.finished], [1, 1])
    }

    func testCarriesOnFromTheBlockThatWasNotConfirmed() throws {
        let radio = FakeRadio()
        radio.drops = [442, 613]
        var messages: [String] = []
        var counts: [Int] = []
        try upload(to: radio) { messages.append($0.message); counts.append($0.current) }
        XCTAssertEqual(radio.memory, map.raw)
        XCTAssertEqual(radio.blocksReceived, Array(0..<675))
        XCTAssertEqual([radio.sessions, radio.finished], [3, 1])
        XCTAssertEqual(messages.filter { $0 == THD75Connection.reconnectingMessage }.count, 2)
        XCTAssertEqual(counts, counts.sorted(), "progress must not go backwards")
    }

    func testKeepsTryingWhileTheRadioRestarts() throws {
        let radio = FakeRadio()
        radio.drops = [10]
        radio.refusals = 3
        try upload(to: radio)
        XCTAssertEqual(radio.memory, map.raw)
        XCTAssertEqual([radio.sessions, radio.finished], [2, 1])
    }

    func testStopsAfterTooManyDrops() {
        let radio = FakeRadio()
        radio.drops = [5, 5, 5, 5]
        assertStops(radio)
        XCTAssertEqual(radio.sessions, 4)
    }

    func testStopsWhenTheRadioDoesNotComeBack() {
        let radio = FakeRadio()
        radio.drops = [5]
        radio.refusals = .max
        assertStops(radio, patience: 0.2)
    }

    func testDoesNotReconnectOverUSB() {
        let radio = FakeRadio()
        radio.drops = [5]
        assertStops(radio, bluetooth: false)
        XCTAssertEqual(radio.sessions, 1)
    }

    func testNeverWritesToAnotherRadio() {
        let radio = FakeRadio()
        radio.name = "TM-D750"
        XCTAssertThrowsError(try upload(to: radio)) { XCTAssertTrue($0 is RadioIdentityError, "\($0)") }
        XCTAssertTrue(radio.blocksReceived.isEmpty)
        XCTAssertEqual(radio.sessions, 1)
    }

    /// The two handhelds keep many settings in different places.
    func testNeverWritesAFileFromTheOtherHandheld() {
        for (file, name) in [(HandheldModel.d74, "TH-D75"), (.d75, "TH-D74")] {
            let radio = FakeRadio()
            radio.name = name
            XCTAssertThrowsError(try upload(Self.image(from: file), to: radio)) {
                XCTAssertEqual($0 as? RadioIdentityError,
                               .wrongHandheld(connected: HandheldModel(rawValue: name)!, file: file))
                XCTAssertTrue($0.localizedDescription.hasPrefix(
                    "These memories and settings are from a \(file.rawValue), but the connected radio is a \(name)."))
                XCTAssertTrue($0.localizedDescription.contains("nothing was written"))
            }
            XCTAssertEqual([radio.sessions, radio.entered, radio.blocksReceived.count], [1, 0, 0])
        }
    }

    func testWritesATHD74FileToATHD74() throws {
        let radio = FakeRadio()
        radio.name = "TH-D74"
        try upload(Self.image(from: .d74), to: radio)
        XCTAssertEqual(radio.memory, map.raw)
    }

    func testDoesNotConnectForAFileFromAnUnknownHandheld() {
        let radio = FakeRadio()
        XCTAssertThrowsError(try upload(Self.image(from: nil), to: radio)) {
            XCTAssertEqual($0 as? RadioIdentityError, .unknownHandheldFile)
        }
        XCTAssertEqual(radio.sessions, 0)
    }
}
