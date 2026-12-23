// CloneEchoTests.swift — The TH-D75 stops listening if the first block command is late

import XCTest
@testable import TH_Programmer

/// Delivers chunks at set times. Like SerialPort, a read that finds nothing
/// more keeps waiting until its timeout.
private final class TimedStream: RadioByteStream, @unchecked Sendable {
    private var chunks: [(at: Date, data: Data)]
    init(_ chunks: [(after: TimeInterval, text: String)]) {
        let start = Date()
        self.chunks = chunks.map { (start.addingTimeInterval($0.after), Data($0.text.utf8)) }
    }
    let isBluetooth = false
    func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func close() {}
    func write(_ data: Data) throws {}
    func read(count: Int, timeout: TimeInterval) throws -> Data { Data() }
    func readLine(timeout: TimeInterval) throws -> String { "" }
    func flushInput() {}
    func isHealthy() -> Bool { true }
    func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data {
        var got = Data()
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let next = chunks.first, next.at <= Date() { got += next.data; chunks.removeFirst() }
            usleep(1000)
        }
        return got
    }
}

final class CloneEchoTests: XCTestCase {
    func testReturnsPromptlyOnceTheReplyIsComplete() {
        let start = Date()
        let echo = THD75Connection.readCloneEcho(from: TimedStream([(0.1, "0M\r")]))
        XCTAssertEqual(echo, Data("0M\r".utf8))
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.4)
    }

    func testWaitsForTheWholeReplyAfterAGPSLine() {
        let echo = THD75Connection.readCloneEcho(from: TimedStream([(0, "$GPRMC,1*00\r\n0"), (0.1, "M"), (0.2, "\r")]))
        XCTAssertTrue(echo.suffix(3) == Data("0M\r".utf8))
    }

    func testGivesUpWhenTheRadioIsSilent() {
        XCTAssertTrue(THD75Connection.readCloneEcho(from: TimedStream([]), timeout: 0.2).isEmpty)
    }
}
