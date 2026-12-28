// KISSLiveTests.swift — Receive packets from a real TM-D750 over USB
//
// Never transmits. Skipped unless a port is given:
//   TMD750_KISS_PORT=/dev/cu.usbmodem0x001 swift test --filter KISSLiveTests

import XCTest
@testable import TH_Programmer

final class KISSLiveTests: XCTestCase {
    func testReceiveOnlyThenRestore() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["TMD750_KISS_PORT"] else { throw XCTSkip("TMD750_KISS_PORT is not set") }
        let seconds = Double(environment["TMD750_KISS_SECONDS"] ?? "") ?? 30

        let session = KISSSession(port: SerialPort(path: path))
        print("Radio callsign:", try session.start())
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { session.stop() }
        var frames = 0
        try session.run { frame in
            frames += 1
            let packet = APRSPacket(ax25: frame)
            print("Heard:", packet.map { "\($0.source) \($0.kind) \(String(decoding: $0.info, as: UTF8.self))" } ?? "undecoded \(frame.count) bytes")
        }
        print("Frames heard:", frames)
    }
}
