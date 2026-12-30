// SlowDataDecoderTests.swift — Tests for the text sent along with D-STAR voice

import XCTest
@testable import TH_Programmer

final class SlowDataDecoderTests: XCTestCase {
    nonisolated deinit {}

    /// Frames as they are on the air: a sync frame, then scrambled blocks of
    /// six bytes in pairs of frames.
    private func frames(_ blocks: [[UInt8]], stream: UInt16 = 1) -> [DVFrame] {
        var result: [DVFrame] = []
        for start in stride(from: 0, to: blocks.count, by: 10) {
            result.append(DVFrame(streamID: stream, frameCounter: 0, ambeData: Data(count: 9), slowData: G2Protocol.syncSlowData))
            for (index, block) in blocks[start..<min(start + 10, blocks.count)].enumerated() {
                let bytes = block + [UInt8](repeating: 0x66, count: 6 - block.count)
                for half in 0..<2 {
                    let scramble: [UInt8] = [0x70, 0x4F, 0x93]
                    let plain: ArraySlice<UInt8> = bytes[(half * 3)..<(half * 3 + 3)]
                    let part: [UInt8] = zip(plain, scramble).map { (byte: UInt8, mask: UInt8) -> UInt8 in byte ^ mask }
                    let counter = UInt8(index * 2 + half + 1)
                    result.append(DVFrame(streamID: stream, frameCounter: counter, ambeData: Data(count: 9), slowData: Data(part)))
                }
            }
        }
        return result
    }

    private func message(_ text: String) -> [[UInt8]] {
        let bytes = Array(text.padding(toLength: 20, withPad: " ", startingAt: 0).utf8)
        return (0..<4).map { (index: Int) -> [UInt8] in
            let kind: UInt8 = 0x40 + UInt8(index)
            let start: Int = index * 5
            let part: ArraySlice<UInt8> = bytes[start..<(start + 5)]
            return [kind] + Array(part)
        }
    }

    private func gps(_ text: String) -> [[UInt8]] {
        let bytes = Array(text.utf8)
        return stride(from: 0, to: bytes.count, by: 5).map { (start: Int) -> [UInt8] in
            let end: Int = min(start + 5, bytes.count)
            let part: ArraySlice<UInt8> = bytes[start..<end]
            let kind: UInt8 = 0x30 + UInt8(part.count)
            return [kind] + Array(part)
        }
    }

    func testAMessageIsReportedOnceAndWhole() {
        let decoder = SlowDataDecoder()
        let all = frames(message("Coffee in the shack") + message("Coffee in the shack"))
        XCTAssertEqual(all.compactMap(decoder.feed).map(\.textMessage), ["Coffee in the shack"])
    }

    func testAMessageAcrossSuperframesAndOtherData() {
        let header: [[UInt8]] = Array(repeating: [0x55, 0x40, 0x41, 0x42, 0x43, 0x31], count: 8)
        let parts = message("TH-D75 portable")
        let decoder = SlowDataDecoder()
        XCTAssertEqual(frames(header + parts[0...1] + header + parts[2...3]).compactMap(decoder.feed).map(\.textMessage), ["TH-D75 portable"])
    }

    func testAnIncompleteMessageIsNotReported() {
        let decoder = SlowDataDecoder()
        XCTAssertEqual(frames(Array(message("Half of this")[0...2])).compactMap(decoder.feed), [])
    }

    func testANewTransmissionStartsAgain() {
        let decoder = SlowDataDecoder()
        _ = frames(Array(message("First station here")[0...1])).compactMap(decoder.feed)
        XCTAssertEqual(frames(Array(message("Other text entirely")[2...3]), stream: 2).compactMap(decoder.feed), [])
        XCTAssertEqual(frames(message("Third"), stream: 3).compactMap(decoder.feed).map(\.textMessage), ["Third"])
    }

    func testALostFrameDoesNotMixBlocks() {
        let decoder = SlowDataDecoder()
        var all = frames(message("Lost and found") + message("Lost and found"))
        all.remove(at: 2)
        XCTAssertEqual(all.compactMap(decoder.feed).map(\.textMessage), ["Lost and found"])
    }

    func testGPSLines() {
        let decoder = SlowDataDecoder()
        let line = "$$CRC1234,N0CALL>API51,DSTAR*:!3000.00N/09700.00W>"
        XCTAssertEqual(frames(gps(line + "\r\nmore")).compactMap(decoder.feed).map(\.gpsPosition), [line])
    }

    func testFillerHoldsNothing() {
        let decoder = SlowDataDecoder()
        for counter in 0..<21 {
            XCTAssertNil(decoder.feed(DVFrame(streamID: 1, frameCounter: UInt8(counter), ambeData: Data(count: 9), slowData: DExtraProtocol.fillerSlowData)))
        }
    }

    func testVoiceOverReadsTheMessage() {
        var station = HeardStation(callsign: "N0CALL", timestamp: Date())
        XCTAssertEqual(station.spoken, "N0CALL at \(station.timeString)")
        station.message = "Coffee"
        XCTAssertEqual(station.spoken, "N0CALL at \(station.timeString), message: Coffee")
    }

    /// Frames a real radio sent, one a line: the counter, then the three bytes.
    func testRealFrames() throws {
        guard let path = ProcessInfo.processInfo.environment["REAL_FRAMES"] else { throw XCTSkip("Set REAL_FRAMES to a file") }
        let decoder = SlowDataDecoder()
        for line in try String(contentsOfFile: path, encoding: .utf8).split(separator: "\n") {
            let numbers = line.split(separator: " ").compactMap { UInt16($0, radix: 16) }
            if let found = decoder.feed(DVFrame(streamID: numbers[0], frameCounter: UInt8(numbers[1]), ambeData: Data(count: 9), slowData: Data(numbers[2...4].map { UInt8($0) }))) {
                print("REAL", found)
            }
        }
    }
}
