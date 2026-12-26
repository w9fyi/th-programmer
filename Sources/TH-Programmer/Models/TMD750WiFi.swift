// TMD750WiFi.swift — The TM-D750's saved Wi-Fi network
//
// 128 bytes at 0x51480, checked on firmware 1.03 (2026-12-25):
//   0–31 network name, zero padded     32 always seen as 1 (probably security)
//   33–96 password, zero padded        97 always seen as 1 (probably Auto Reconnect)
//   98–127 0xFF

import Foundation

enum TMD750WiFiError: Error, LocalizedError, Equatable {
    case badName, badPassword, unfamiliarRecord, restored, notRestored

    var errorDescription: String? {
        switch self {
        case .badName: return "The network name must be 1 to 32 characters. Accented letters and symbols count as more than one."
        case .badPassword: return "The password must be 8 to 63 characters, using plain letters, numbers and symbols."
        case .unfamiliarRecord:
            return "The Wi-Fi settings on this TM-D750 are not laid out as expected. Nothing was written. Set Wi-Fi up on the radio, in Menu 711."
        case .restored: return "The TM-D750 did not store the new network correctly, so its earlier Wi-Fi settings were put back."
        case .notRestored:
            return "The TM-D750 did not store the new network correctly, and its earlier settings could not be put back. "
                + "Check Wi-Fi on the radio, in Menu 711."
        }
    }
}

/// Holds a password, so never print or log one.
struct TMD750WiFiRecord: Equatable, Sendable {
    static let address = 0x51480
    static let size = 128

    let bytes: Data

    init(bytes: Data) throws {
        let b = [UInt8](bytes)
        guard b.count == Self.size, b[32] == 1, b[97] == 1, b[98...].allSatisfy({ $0 == 0xFF }) else {
            throw TMD750WiFiError.unfamiliarRecord
        }
        self.bytes = Data(b)
    }

    /// Empty when the radio has no network saved.
    var name: String { String(decoding: bytes.prefix(32).prefix { $0 != 0 }, as: UTF8.self) }

    static func check(name: String, password: String) throws {
        guard (1...32).contains(name.utf8.count), name.utf8.allSatisfy({ $0 >= 32 && $0 != 127 }) else { throw TMD750WiFiError.badName }
        guard (8...63).contains(password.utf8.count), password.utf8.allSatisfy({ (32...126).contains($0) }) else {
            throw TMD750WiFiError.badPassword
        }
    }

    /// The same record with only the name and password changed.
    func replacing(name: String, password: String) throws -> TMD750WiFiRecord {
        try Self.check(name: name, password: password)
        func padded(_ text: String, _ count: Int) -> Data { Data(text.utf8) + Data(count: count - text.utf8.count) }
        return try TMD750WiFiRecord(bytes: padded(name, 32) + bytes.subdata(in: 32..<33) + padded(password, 64) + bytes.suffix(from: 97))
    }
}
