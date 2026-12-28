// APRSPacket.swift — KISS framing, AX.25 UI frames and APRS messages
//
// Pure encoding and decoding, no radio access, so all of it can be tested.

import Foundation

// MARK: - KISS

enum KISS {
    static let end: UInt8 = 0xC0, escape: UInt8 = 0xDB, escapedEnd: UInt8 = 0xDC, escapedEscape: UInt8 = 0xDD
    /// Tells the TNC to leave KISS mode.
    static let exit = Data([end, 0xFF, end])

    /// Wrap an AX.25 frame as KISS data for port 0.
    static func frame(_ packet: Data) -> Data {
        var out = Data([end, 0x00])
        for byte in packet {
            switch byte {
            case end: out += [escape, escapedEnd]
            case escape: out += [escape, escapedEscape]
            default: out.append(byte)
            }
        }
        out.append(end)
        return out
    }

    /// Collects bytes as they arrive and returns whole data frames.
    struct Decoder {
        private var buffer: [UInt8] = []
        private var inFrame = false, escaped = false, damaged = false
        private static let limit = 1024

        mutating func receive(_ data: Data) -> [Data] {
            var frames: [Data] = []
            for byte in data {
                if byte == KISS.end {
                    // The low nibble of the first byte is the command; 0 is data.
                    if inFrame, !damaged, !escaped, buffer.count > 1, buffer[0] & 0x0F == 0 {
                        frames.append(Data(buffer.dropFirst()))
                    }
                    buffer.removeAll(keepingCapacity: true)
                    inFrame = true; escaped = false; damaged = false
                } else if inFrame {
                    if escaped {
                        escaped = false
                        switch byte {
                        case KISS.escapedEnd: buffer.append(KISS.end)
                        case KISS.escapedEscape: buffer.append(KISS.escape)
                        default: damaged = true
                        }
                    } else if byte == KISS.escape {
                        escaped = true
                    } else {
                        buffer.append(byte)
                    }
                    if buffer.count > Self.limit { damaged = true; buffer.removeAll(keepingCapacity: true) }
                }
            }
            return frames
        }
    }
}

// MARK: - Station address

/// A callsign with an SSID from 0 to 15, such as AI5OS-1.
struct APRSAddress: Hashable, Sendable, CustomStringConvertible {
    let call: String
    let ssid: Int

    init?(_ text: String) {
        let parts = text.trimmingCharacters(in: .whitespaces).uppercased()
            .split(separator: "-", omittingEmptySubsequences: false)
        guard let call = parts.first, (1...6).contains(call.utf8.count), parts.count <= 2,
              call.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) }) else { return nil }
        if parts.count == 2 {
            guard let number = Int(parts[1]), (0...15).contains(number), String(number) == parts[1] else { return nil }
            ssid = number
        } else {
            ssid = 0
        }
        self.call = String(call)
    }

    var description: String { ssid == 0 ? call : "\(call)-\(ssid)" }

    /// Seven AX.25 bytes: the call shifted left one bit, then the SSID byte.
    fileprivate func encoded(last: Bool, command: Bool) -> Data {
        var out = Data(call.utf8.map { $0 << 1 })
        while out.count < 6 { out.append(0x40) }
        out.append(0x60 | UInt8(ssid) << 1 | (last ? 1 : 0) | (command ? 0x80 : 0))
        return out
    }

    fileprivate init?(ax25 bytes: ArraySlice<UInt8>) {
        let bytes = Array(bytes)
        let letters = bytes.prefix(6).map { $0 >> 1 }
        let call = String(decoding: letters, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        self.init("\(call)-\(Int(bytes[6] >> 1 & 0x0F))")
    }
}

// MARK: - Packet

struct APRSPacket: Equatable, Sendable {
    var source: String
    var destination: String
    var path: [String]
    var info: Data

    /// Decode an AX.25 UI frame. Anything else, or a damaged one, is nil.
    init?(ax25 data: Data) {
        let bytes = [UInt8](data)
        var addresses: [APRSAddress] = []
        var used: [Bool] = []
        var index = 0
        while true {
            guard index + 7 <= bytes.count, addresses.count < 10,
                  let address = APRSAddress(ax25: bytes[index..<index + 7]) else { return nil }
            addresses.append(address)
            used.append(bytes[index + 6] & 0x80 != 0)
            index += 7
            if bytes[index - 1] & 1 == 1 { break }
        }
        guard addresses.count >= 2, index + 2 <= bytes.count,
              bytes[index] & 0xEF == 0x03, bytes[index + 1] == 0xF0 else { return nil }
        destination = addresses[0].description
        source = addresses[1].description
        path = zip(addresses, used).dropFirst(2).map { $0.description + ($1 ? "*" : "") }
        info = Data(bytes[(index + 2)...])
    }

    /// The packet carried inside a third-party packet, which is how gateways
    /// put internet traffic on the air: }SOURCE>DEST,PATH:data
    var unwrapped: APRSPacket {
        guard info.first == UInt8(ascii: "}"),
              let colon = info.firstIndex(of: UInt8(ascii: ":")) else { return self }
        let header = String(decoding: info[info.index(after: info.startIndex)..<colon], as: UTF8.self)
        let halves = header.split(separator: ">", maxSplits: 1)
        guard halves.count == 2, !halves[0].isEmpty, halves[0].count <= 9 else { return self }
        let route = halves[1].split(separator: ",").map(String.init)
        guard let destination = route.first else { return self }
        var inner = self
        inner.source = String(halves[0]).uppercased()
        inner.destination = destination
        inner.path = Array(route.dropFirst())
        inner.info = Data(info[info.index(after: colon)...])
        return inner
    }

    /// A few words on what the packet is, for the list of stations heard.
    var kind: String {
        switch info.first.map({ Character(UnicodeScalar($0)) }) {
        case "!", "=", "/", "@": return "position"
        case "`", "'": return "mobile position"
        case ":": return "message"
        case ">": return "status"
        case ";", ")": return "object"
        case "_": return "weather"
        case "T": return "telemetry"
        default: return "packet"
        }
    }

    static func encode(source: APRSAddress, destination: APRSAddress, path: [APRSAddress], info: Data) -> Data {
        var out = destination.encoded(last: false, command: true)
        out += source.encoded(last: path.isEmpty, command: false)
        for (index, hop) in path.enumerated() { out += hop.encoded(last: index == path.count - 1, command: false) }
        return out + [0x03, 0xF0] + info
    }
}

// MARK: - Message

enum APRSMessage: Equatable, Sendable {
    /// `replyAck` is the number of our message that this one also confirms.
    case text(to: String, body: String, number: String?, replyAck: String?)
    case ack(to: String, number: String)
    case reject(to: String, number: String)

    static let maximumLength = 67

    init?(info: Data) {
        let bytes = [UInt8](info)
        guard bytes.count >= 11, bytes[0] == UInt8(ascii: ":"), bytes[10] == UInt8(ascii: ":") else { return nil }
        let to = String(decoding: bytes[1..<10], as: UTF8.self).trimmingCharacters(in: .whitespaces).uppercased()
        guard !to.isEmpty else { return nil }
        let rest = String(decoding: bytes[11...], as: UTF8.self).trimmingCharacters(in: .newlines)

        for (word, isAck) in [("ack", true), ("rej", false)] where rest.lowercased().hasPrefix(word) {
            // "ack12" or "ack12}34"; longer text is an ordinary message.
            let number = String(rest.dropFirst(3).reversed().drop { $0 == " " }.reversed())
            let own = String(number.prefix { $0 != "}" })
            if (1...5).contains(number.count), !own.isEmpty, own.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
                self = isAck ? .ack(to: to, number: own) : .reject(to: to, number: own)
                return
            }
        }

        if let brace = rest.lastIndex(of: "{") {
            let number = rest[rest.index(after: brace)...].trimmingCharacters(in: .whitespaces)
            if (1...5).contains(number.count) {
                let parts = number.split(separator: "}", omittingEmptySubsequences: false)
                let reply = parts.count == 2 && !parts[1].isEmpty ? String(parts[1]) : nil
                self = .text(to: to, body: String(rest[..<brace]), number: number, replyAck: reply)
                return
            }
        }
        self = .text(to: to, body: rest, number: nil, replyAck: nil)
    }

    var info: Data {
        func padded(_ to: String) -> String { to.padding(toLength: 9, withPad: " ", startingAt: 0) }
        switch self {
        case .text(let to, let body, let number, _):
            return Data(":\(padded(to)):\(body)\(number.map { "{" + $0 } ?? "")".utf8)
        case .ack(let to, let number): return Data(":\(padded(to)):ack\(number)".utf8)
        case .reject(let to, let number): return Data(":\(padded(to)):rej\(number)".utf8)
        }
    }

    /// Why this text can't be sent, or nil when it can.
    static func problem(with body: String) -> String? {
        if body.trimmingCharacters(in: .whitespaces).isEmpty { return "Type a message." }
        if body.count > maximumLength { return "The message is \(body.count - maximumLength) characters too long." }
        if body.contains(where: { "|~{".contains($0) }) { return "APRS messages can’t contain |, ~ or {." }
        if !body.utf8.allSatisfy({ (32...126).contains($0) }) {
            return "APRS messages can only use plain letters, numbers and punctuation."
        }
        return nil
    }
}
