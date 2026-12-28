// G2Protocol.swift — Voice packets sent directly between D-STAR gateways
//
// The layout is DExtra's (see DVFrame.swift) with two differences: the stream number
// is big-endian, and bytes 5-7 are 00 15 09.

import Foundation

enum G2Protocol {

    static let port: UInt16 = 40000
    static let headerSize = 56
    static let voiceSize = 27
    /// Headers are repeated because a lost one loses the whole transmission.
    static let headerRepeats = 5
    static let syncSlowData = Data([0x55, 0x2D, 0x16])

    struct Header: Equatable, Sendable {
        var rpt2: String
        var rpt1: String
        var yourCall: String
        var myCall: String
        var suffix: String
    }

    enum Packet: Equatable, Sendable {
        case header(streamID: UInt16, Header)
        case voice(DVFrame)
    }

    static func build(_ header: Header, streamID: UInt16) -> Data {
        var packet = start(type: 0x10, streamID: streamID, counter: 0x80)
        packet += [0, 0, 0]
        for (text, length) in [(header.rpt2, 8), (header.rpt1, 8), (header.yourCall, 8), (header.myCall, 8), (header.suffix, 4)] {
            packet += text.padding(toLength: length, withPad: " ", startingAt: 0).utf8.map { $0 < 0x80 ? $0 : 0x20 }.prefix(length)
        }
        let crc = DVFrame.dstarCRC(data: packet, from: 15, count: 39)
        packet += [UInt8(crc & 0xFF), UInt8(crc >> 8)]
        return packet
    }

    static func build(_ frame: DVFrame) -> Data {
        var packet = start(type: 0x20, streamID: frame.streamID, counter: frame.frameCounter)
        packet += Data(frame.ambeData.prefix(9)) + Data(frame.slowData.prefix(3))
        return packet
    }

    static func parse(_ data: Data) -> Packet? {
        let bytes = [UInt8](data)
        guard bytes.starts(with: Array("DSVT".utf8)) else { return nil }
        if bytes.count == headerSize, bytes[4] == 0x10 {
            func text(_ range: Range<Int>) -> String { String(decoding: bytes[range].map { (0x20..<0x7F).contains($0) ? $0 : 0x20 }, as: UTF8.self) }
            return .header(streamID: UInt16(bytes[12]) << 8 | UInt16(bytes[13]),
                           Header(rpt2: text(18..<26), rpt1: text(26..<34), yourCall: text(34..<42),
                                  myCall: text(42..<50), suffix: text(50..<54)))
        }
        if bytes.count == voiceSize, bytes[4] == 0x20 {
            return .voice(DVFrame(streamID: UInt16(bytes[12]) << 8 | UInt16(bytes[13]), frameCounter: bytes[14],
                                  ambeData: Data(bytes[15..<24]), slowData: Data(bytes[24..<27])))
        }
        return nil
    }

    private static func start(type: UInt8, streamID: UInt16, counter: UInt8) -> Data {
        Data("DSVT".utf8) + [type, 0x00, 0x15, 0x09, 0x20, 0x00, 0x02, 0x01,
                             UInt8(streamID >> 8), UInt8(streamID & 0xFF), counter]
    }
}

/// Reads the 20-character text message and the GPS text carried in slow data.
struct G2TextReader {
    private static let scramble: [UInt8] = [0x70, 0x4F, 0x93]
    private var firstHalf: [UInt8]?
    private var parts: [Int: String] = [:]
    private var gpsLine: [UInt8] = []

    /// All four parts of the message have arrived.
    var isComplete: Bool { parts.count == 4 }
    /// The last whole line of GPS text.
    private(set) var gps = ""

    var text: String { (0..<4).compactMap { parts[$0] }.joined().trimmingCharacters(in: .whitespaces) }

    mutating func feed(_ frame: DVFrame) {
        guard frame.sequenceNumber != 0, frame.slowData.count == 3 else {
            firstHalf = nil
            return
        }
        let bytes = zip(frame.slowData, Self.scramble).map { $0 ^ $1 }
        // Six-byte blocks start on odd frames, after the sync frame.
        guard frame.sequenceNumber % 2 == 0 else {
            firstHalf = bytes
            return
        }
        guard let first = firstHalf else { return }
        firstHalf = nil
        let block = first + bytes
        // GPS text comes in lines, up to five characters in a block.
        if (0x31...0x35).contains(block[0]) {
            for byte in block[1...Int(block[0] & 0x0F)] {
                if byte == 0x0D || byte == 0x0A {
                    if !gpsLine.isEmpty { gps = String(decoding: gpsLine, as: UTF8.self) }
                    gpsLine = []
                } else if (0x20..<0x7F).contains(byte), gpsLine.count < 200 {
                    gpsLine.append(byte)
                }
            }
            return
        }
        guard (0x40...0x43).contains(block[0]) else { return }
        parts[Int(block[0] & 0x03)] = String(decoding: block[1...].map { (0x20..<0x7F).contains($0) ? $0 : 0x20 }, as: UTF8.self)
    }
}
