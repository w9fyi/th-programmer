// TMD750WiFi.swift — The TM-D750's saved Wi-Fi networks (Menu 711)
//
// Seven records of 128 bytes from 0x51480 on:
//   0–31 network name, zero padded     32 security: 0 WPA2, 1 WPA2 or WPA3, 2 WPA3, 3 none
//   33–96 password, zero padded        97 Auto Reconnect, 1 on and 0 off
//   98–127 no known meaning: kept as they are, 0xFF in a new record
// A free record has no name. The first record was checked on firmware 1.03
// (2026-12-25); docs/MenuMap.md credits the rest.

import Foundation

enum TMD750WiFiError: Error, LocalizedError, Equatable {
    case badName, badPassword, unfamiliarRecord(String), restored, notRestored, full, notSaved(String)

    var errorDescription: String? {
        switch self {
        case .badName: return "The network name must be 1 to 32 characters. Accented letters and symbols count as more than one."
        case .badPassword: return "The password must be 8 to 63 characters, using plain letters, numbers and symbols."
        case .unfamiliarRecord(let what):
            return "The Wi-Fi settings on this TM-D750 are not laid out as expected (\(what)). Nothing was written. Set Wi-Fi up on the radio, in Menu 711."
        case .restored: return "The TM-D750 did not store the networks correctly, so its earlier Wi-Fi settings were put back."
        case .notRestored:
            return "The TM-D750 did not store the networks correctly, and its earlier settings could not be put back. "
                + "Check Wi-Fi on the radio, in Menu 711."
        case .full: return "The TM-D750 has seven networks saved, which is all it has room for. Remove one first. Nothing was written."
        case .notSaved(let name): return "The TM-D750 no longer has \(name) saved. Read the networks again. Nothing was written."
        }
    }
}

enum TMD750WiFiSecurity: UInt8, CaseIterable, Identifiable, Sendable {
    case wpa2, wpa2or3, wpa3, open
    var id: Self { self }
    var name: String { ["WPA2", "WPA2 or WPA3", "WPA3", "None"][Int(rawValue)] }
}

/// A saved network without its password.
struct TMD750WiFiNetwork: Identifiable, Equatable, Sendable {
    let name: String
    let security: TMD750WiFiSecurity
    let reconnects: Bool
    var id: String { name }
}

/// Holds a password, so never print or log one.
struct TMD750WiFiRecord: Equatable, Sendable {
    static let size = 128
    static let free = try! TMD750WiFiRecord(bytes: Data(count: 32) + [1] + Data(count: 64) + [1] + Data(repeating: 0xFF, count: 30))

    let bytes: Data

    init(bytes: Data) throws {
        let b = [UInt8](bytes)
        // Say what is wrong without showing any of a name or password.
        func check(_ isFine: Bool, _ what: String) throws { if !isFine { throw TMD750WiFiError.unfamiliarRecord(what) } }
        try check(b.count == Self.size, "\(b.count) bytes")
        self.bytes = Data(b)
        guard !isFree else { return }
        try check(b[..<32].prefix { $0 != 0 }.allSatisfy { $0 >= 32 && $0 != 127 }, "the name")
        try check(b[32] <= 3, "security \(b[32])")
        try check(b[33..<97].prefix { $0 != 0 }.allSatisfy { (32...126).contains($0) }, "the password")
        try check(b[97] <= 1, "reconnect \(b[97])")
    }

    /// No name, or never written.
    var isFree: Bool { bytes[0] == 0 || bytes.allSatisfy { $0 == 0xFF } }

    /// Empty for a free record.
    var name: String { isFree ? "" : String(decoding: bytes.prefix(32).prefix { $0 != 0 }, as: UTF8.self) }
    private var hasPassword: Bool { !isFree && bytes[33] != 0 }

    var network: TMD750WiFiNetwork? {
        name.isEmpty ? nil : TMD750WiFiNetwork(name: name, security: TMD750WiFiSecurity(rawValue: bytes[32]) ?? .open, reconnects: bytes[97] == 1)
    }

    static func check(name: String, password: String?, security: TMD750WiFiSecurity) throws {
        guard (1...32).contains(name.utf8.count), name.utf8.allSatisfy({ $0 >= 32 && $0 != 127 }) else { throw TMD750WiFiError.badName }
        guard security != .open, let password else { return }
        guard (8...63).contains(password.utf8.count), password.utf8.allSatisfy({ (32...126).contains($0) }) else {
            throw TMD750WiFiError.badPassword
        }
    }

    /// - Parameter password: nil keeps the one that is saved.
    func replacing(name: String, password: String?, security: TMD750WiFiSecurity, reconnects: Bool) throws -> TMD750WiFiRecord {
        guard password != nil || hasPassword || security == .open else { throw TMD750WiFiError.badPassword }
        try Self.check(name: name, password: password, security: security)
        func padded(_ text: String, _ count: Int) -> Data { Data(text.utf8) + Data(count: count - text.utf8.count) }
        let secret = security == .open ? Data(count: 64) : password.map { padded($0, 64) } ?? bytes.subdata(in: 33..<97)
        return try TMD750WiFiRecord(bytes: padded(name, 32) + [security.rawValue] + secret + [reconnects ? 1 : 0] + bytes.suffix(from: 98))
    }
}

struct TMD750WiFiList: Equatable, Sendable {
    static let addresses = (0..<7).map { 0x51480 + $0 * TMD750WiFiRecord.size }

    private(set) var records: [TMD750WiFiRecord]
    var networks: [TMD750WiFiNetwork] { records.compactMap(\.network) }

    init(records: [TMD750WiFiRecord]) { self.records = records }

    /// The seven records as the radio holds them.
    init(stored: [Data]) throws {
        records = try stored.enumerated().map { place, bytes in
            do { return try TMD750WiFiRecord(bytes: bytes) } catch TMD750WiFiError.unfamiliarRecord(let what) {
                throw TMD750WiFiError.unfamiliarRecord("network \(place + 1): \(what)")
            }
        }
    }

    /// Changes the network with this name, or adds it in the first free place.
    mutating func save(name: String, password: String?, security: TMD750WiFiSecurity, reconnects: Bool) throws {
        guard let place = records.firstIndex(where: { $0.name == name }) ?? records.firstIndex(where: \.isFree) else {
            throw TMD750WiFiError.full
        }
        records[place] = try records[place].replacing(name: name, password: password, security: security, reconnects: reconnects)
    }

    /// Later networks move up, so that no free place is left among them.
    mutating func remove(name: String) throws {
        guard let place = records.firstIndex(where: { $0.name == name }), !name.isEmpty else { throw TMD750WiFiError.notSaved(name) }
        let free = records.last { $0.isFree } ?? .free   // as this radio writes one
        records.remove(at: place)
        records.append(free)
    }
}
