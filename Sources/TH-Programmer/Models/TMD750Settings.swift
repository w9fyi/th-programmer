// TMD750Settings.swift — The TM-D750's menu settings and where they are stored
//
// The radio keeps six sets of settings: PM Off and PM 1 to PM 5. This edits
// the set the radio is using. Addresses in the tables are those of PM Off, and
// each following set sits 0x2000 bytes further on.

import Foundation

/// How a setting is stored, and so how it is edited.
enum TMD750Kind {
    /// On or off. With a mask, one bit of a byte that also holds others.
    case toggle(mask: UInt8 = 0xFF)
    /// One of a list. With a mask, the low bits of a byte that also holds others.
    case choice([SettingOption], mask: UInt8 = 0xFF)
    /// Menu 102: a switch that also turns FM into NFM or back.
    case narrow
    case text(SettingTextRule, length: Int)
    case entry(SettingEntry)
    /// Menu 203: a list of group numbers.
    case groups
}

struct TMD750Field: Identifiable {
    let name: String
    let address: Int
    let kind: TMD750Kind
    var hint = ""
    /// The VFO band whose record holds the setting.
    var vfo: TMD750VFOBand?

    var id: String { "\(address) \(name)" }

    /// Which bits belong to the setting, one byte for each address.
    var mask: [UInt8] {
        switch kind {
        case let .toggle(mask): return [mask]
        case let .choice(_, mask): return [mask]
        case .narrow: return [TMD750VFOBand.narrowBit]
        case let .text(_, length): return Array(repeating: 0xFF, count: length)
        case let .entry(entry): return entry.mask
        case .groups: return Array(repeating: 0xFF, count: GROUP_COUNT)
        }
    }

    /// Whether the bytes are something this app would store itself.
    func accepts(_ bytes: [UInt8]) -> Bool {
        switch kind {
        case let .toggle(mask): return mask != 0xFF || bytes[0] <= 1
        case let .choice(options, _): return options.contains { $0.value == bytes[0] }
        case .narrow: return true
        case .text: return bytes.prefix { $0 != 0 && $0 != 0xFF }.allSatisfy { $0 >= 0x20 }
        case let .entry(entry): return entry.bytes(from: entry.show(bytes)) != nil
        case .groups: return bytes.allSatisfy { $0 == 0xFF || $0 < GROUP_COUNT }
        }
    }
}

struct TMD750Menu: Identifiable {
    /// The menu number shown on the radio, such as "50A".
    let number: String
    let title: String
    let fields: [TMD750Field]

    var id: String { number }

    func matches(_ search: String) -> Bool {
        let words = search.split(separator: " ")
        return words.allSatisfy { word in
            number.localizedCaseInsensitiveContains(word) || title.localizedCaseInsensitiveContains(word)
                || fields.contains { $0.name.localizedCaseInsensitiveContains(word) }
        }
    }
}

struct TMD750MenuSection: Identifiable {
    let title: String
    let menus: [TMD750Menu]
    var id: String { title }
}

// MARK: - Settings typed as text

/// A setting the user types, and the bytes it is stored as.
enum SettingEntry: Equatable {
    case number(ClosedRange<Int>, unit: String)
    /// Two bytes, the low one first. With 2 decimals, the radio stores hundredths.
    case word(ClosedRange<Int>, decimals: Int, unit: String)
    /// Four bytes, the last part of the address first.
    case ipAddress
    /// The lowest and highest megahertz of a VFO band. The radio stores the
    /// first frequency in hertz, and the first one above the range.
    case megahertz(ClosedRange<Int>)
    /// Megahertz between transmit and receive, in steps of 0.05. Stored in hertz.
    case offset
    /// Degrees, minutes and ten-thousandths of a minute, then the directions.
    case position
    /// Meters, in four bytes with a sign.
    case altitude

    var mask: [UInt8] {
        switch self {
        case .number: return [0xFF]
        case .word: return [0xFF, 0xFF]
        case .ipAddress, .altitude, .offset: return Array(repeating: 0xFF, count: 4)
        case .megahertz: return Array(repeating: 0xFF, count: 8)
        case .position: return Array(repeating: 0xFF, count: 8) + [0x0C]
        }
    }

    /// What to type, for the field's hint.
    var need: String {
        switch self {
        case let .number(range, unit): return "Enter \(range.lowerBound) to \(range.upperBound)\(unit.isEmpty ? "" : " \(unit)")"
        case let .word(range, decimals, unit):
            func show(_ value: Int) -> String { decimals == 0 ? "\(value)" : String(format: "%d.%02d", value / 100, value % 100) }
            return "Enter \(show(range.lowerBound)) to \(show(range.upperBound))\(unit.isEmpty ? "" : " \(unit)")"
        case .ipAddress: return "Enter four numbers with periods, such as 192.168.0.1"
        case let .megahertz(range):
            return "Enter the lowest and highest megahertz with a hyphen, within \(range.lowerBound)-\(range.upperBound)"
        case .offset: return "Enter 0.00 to 29.95 megahertz, in steps of 0.05"
        case .position: return "Enter latitude and longitude in degrees with a comma, such as 40.6892, -74.0445"
        case .altitude: return "Enter -500 to 15000 meters"
        }
    }

    func show(_ b: [UInt8]) -> String {
        switch self {
        case .number: return "\(b[0])"
        case let .word(_, decimals, _):
            let value = Int(b[0]) | Int(b[1]) << 8
            return decimals == 0 ? "\(value)" : String(format: "%d.%02d", value / 100, value % 100)
        case .ipAddress: return b.reversed().map(String.init).joined(separator: ".")
        case .offset: return String(format: "%.2f", Double(Self.long(b, 0)) / 1_000_000)
        case .altitude: return "\(Int32(bitPattern: Self.long(b, 0)))"
        case .megahertz:
            return "\(Self.long(b, 0) / 1_000_000)-\(Int(Self.long(b, 4) / 1_000_000) - 1)"
        case .position:
            func degrees(_ i: Int, negative: Bool) -> String {
                let minutes = Double(b[i + 1]) + Double(Int(b[i + 2]) | Int(b[i + 3]) << 8) / 10_000
                let value = Double(b[i]) + minutes / 60
                return (negative ? "-" : "") + String(format: "%.6f", value)
            }
            return degrees(0, negative: b[8] & 0x04 != 0) + ", " + degrees(4, negative: b[8] & 0x08 != 0)
        }
    }

    /// The bytes for what was typed, or nil if the radio does not take it.
    func bytes(from typed: String) -> [UInt8]? {
        let text = typed.trimmingCharacters(in: .whitespaces)
        switch self {
        case let .number(range, _):
            guard let value = Int(text), range.contains(value) else { return nil }
            return [UInt8(value)]
        case let .word(range, decimals, _):
            guard let number = Double(text), number.isFinite, abs(number) < 100_000 else { return nil }
            let scaled = number * (decimals == 0 ? 1 : 100), value = scaled.rounded()
            guard range.contains(Int(value)), decimals > 0 || value == scaled else { return nil }
            return [UInt8(Int(value) & 0xFF), UInt8(Int(value) >> 8)]
        case .ipAddress:
            let parts = text.split(separator: ".", omittingEmptySubsequences: false).map { UInt8($0) }
            guard parts.count == 4, !parts.contains(nil) else { return nil }
            return parts.compactMap { $0 }.reversed()
        case .offset:
            guard let number = Double(text), number.isFinite, (0...29.95).contains(number) else { return nil }
            let steps = (number * 20).rounded()
            guard abs(number * 20 - steps) < 0.001 else { return nil }
            return Self.bytes(UInt32(steps) * 50_000)
        case .altitude:
            guard let value = Int32(text), (-500...15_000).contains(value) else { return nil }
            return Self.bytes(UInt32(bitPattern: value))
        case let .megahertz(range):
            let parts = text.split(separator: "-").map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count == 2, let low = parts[0], let high = parts[1],
                  range.contains(low), range.contains(high), low <= high else { return nil }
            return Self.bytes(UInt32(low) * 1_000_000) + Self.bytes(UInt32(high + 1) * 1_000_000)
        case .position:
            let parts = text.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count == 2, let latitude = parts[0], let longitude = parts[1],
                  abs(latitude) < 90, abs(longitude) < 180 else { return nil }
            func stored(_ value: Double) -> [UInt8] {
                let units = Int((abs(value) * 600_000).rounded())   // ten-thousandths of a minute
                let part = units % 10_000
                return [UInt8(units / 600_000), UInt8(units / 10_000 % 60), UInt8(part & 0xFF), UInt8(part >> 8)]
            }
            let bytes = stored(latitude) + stored(longitude)
            guard bytes[0] < 90, bytes[4] < 180 else { return nil }
            return bytes + [(latitude.sign == .minus ? 0x04 : 0) | (longitude.sign == .minus ? 0x08 : 0)]
        }
    }

    private static func long(_ b: [UInt8], _ i: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(b[i + $1]) << UInt32(8 * $1) }
    }

    private static func bytes(_ value: UInt32) -> [UInt8] {
        (0..<4).map { UInt8(value >> UInt32(8 * $0) & 0xFF) }
    }
}

// MARK: - Settings in an image

/// The settings of one PM set inside a TM-D750 image.
struct TMD750Settings: Equatable {
    static let profileStride = 0x2000
    /// Which set the radio is using: 0 is PM Off.
    static let profilePlace = 0x4F009
    /// The radio keeps 0 here while the settings are stored in the way this
    /// app knows.
    private static let formatPlace = 0x0A

    private(set) var image: Data
    let profile: Int

    /// Nil if the image has no settings, such as a file with channels only.
    init?(image: Data) {
        guard image.count >= TMD750.imageSize, image.uint8(at: Self.formatPlace) == 0 else { return nil }
        let profile = Int(image.uint8(at: Self.profilePlace))
        guard (0...5).contains(profile) else { return nil }
        // A set that was not read is filled with 0xFF. These two are switches.
        let start = profile * Self.profileStride
        guard image.uint8(at: 0x50524 + start) <= 1, image.uint8(at: 0x5052F + start) <= 1 else { return nil }
        self.image = image
        self.profile = profile
    }

    var profileName: String { profile == 0 ? "PM Off" : "PM \(profile)" }

    static func profile(in image: Data) -> Int {
        let stored = Int(image.uint8(at: profilePlace))
        return stored <= 5 ? stored : 0
    }

    // MARK: Pages

    /// Pages all sets share: storage format, DTMF and EchoLink memories,
    /// language, and the set in use.
    private static let sharedPages: [(address: Int, count: Int)] = [
        (0x08, 0x28), (0x38, 0xC8), (0x100, 0xA0), (0x200, 0x100), (0x1000, 0x100), (0x4F000, 0x100),
    ]

    /// The pages holding the settings, in the sizes the radio is known to
    /// answer. Paired Bluetooth devices and Wi-Fi networks are left out.
    static func pages(profiles: Set<Int>) -> [(address: Int, count: Int)] {
        sharedPages + profiles.sorted().flatMap { profile -> [(address: Int, count: Int)] in
            let start = 0x50000 + profile * profileStride
            return [(start + 1, 0xFF)]
                + stride(from: start + 0x100, to: start + 0x1100, by: 0x100).map { ($0, 0x100) }
                + [(start + 0x1400, 0x80), (start + 0x1800, 0x100), (start + 0x1900, 0x100), (start + 0x1D00, 0x100)]
        }
    }

    static func isPage(_ address: Int, _ count: Int) -> Bool {
        pages(profiles: Set(0...5)).contains { $0 == (address, count) }
    }

    // MARK: Values

    func address(of field: TMD750Field) -> Int { Self.address(of: field, profile: profile) }

    private static func address(of field: TMD750Field, profile: Int) -> Int {
        field.address >= 0x50000 ? field.address + profile * profileStride : field.address
    }

    /// The setting's bytes, without bits that belong to other settings.
    func bytes(_ field: TMD750Field) -> [UInt8] { Self.bytes(field, in: image, profile: profile) }

    private static func bytes(_ field: TMD750Field, in image: Data, profile: Int) -> [UInt8] {
        let start = address(of: field, profile: profile)
        return field.mask.enumerated().map { image.uint8(at: start + $0.offset) & $0.element }
    }

    mutating func set(_ field: TMD750Field, _ bytes: [UInt8]) {
        Self.set(field, bytes, in: &image, profile: profile)
    }

    private static func set(_ field: TMD750Field, _ bytes: [UInt8], in image: inout Data, profile: Int) {
        let start = address(of: field, profile: profile)
        let copy = field.vfo?.copy(in: image, profile: profile).map { $0 + field.address - field.vfo!.record }
        for start in [start, copy].compactMap({ $0 }) {
            for (i, mask) in field.mask.enumerated() {
                let old = image.uint8(at: start + i)
                var new = old & ~mask | bytes[i] & mask
                if case .narrow = field.kind { new = TMD750VFOBand.withMatchingMode(new) }
                if new != old { image.setUInt8(new, at: start + i) }
            }
        }
    }

    subscript(byte field: TMD750Field) -> UInt8 {
        get { bytes(field)[0] }
        set { set(field, [newValue]) }
    }

    subscript(isOn field: TMD750Field) -> Bool {
        get { bytes(field)[0] != 0 }
        set {
            guard newValue != self[isOn: field] else { return }
            set(field, [newValue ? (field.mask[0] == 0xFF ? 1 : field.mask[0]) : 0])
        }
    }

    subscript(text field: TMD750Field) -> String {
        get { image.settingText(at: address(of: field), length: field.mask.count) }
        set {
            guard newValue != self[text: field] else { return }
            image.setSettingText(newValue, at: address(of: field), length: field.mask.count)
        }
    }

    func isGroupLinked(_ group: Int, _ field: TMD750Field) -> Bool { bytes(field).contains(UInt8(group)) }

    /// Turning a group on adds it after the others. Turning it off closes the gap.
    mutating func setGroup(_ group: Int, linked: Bool, _ field: TMD750Field) {
        guard linked != isGroupLinked(group, field) else { return }
        var groups = bytes(field).filter { $0 != 0xFF && $0 != UInt8(group) }
        if linked { groups.append(UInt8(group)) }
        set(field, (0..<GROUP_COUNT).map { $0 < groups.count ? groups[$0] : 0xFF })
    }

    func groupName(_ group: Int) -> String {
        let name = image.settingText(at: Self.groupNames + group * NAME_LENGTH, length: NAME_LENGTH)
        return name.isEmpty ? "Group \(group)" : name
    }

    // MARK: Comparing and merging

    /// Put the settings that differ from `original` into another image, and
    /// leave everything else there alone.
    func merge(since original: TMD750Settings, into other: inout Data) {
        for menu in Self.allMenus {
            for field in menu.fields where bytes(field) != original.bytes(field) {
                Self.set(field, bytes(field), in: &other, profile: profile)
            }
        }
    }

    /// These settings' unsaved edits, on top of a newer copy of the same image.
    func moved(from original: TMD750Settings, to new: TMD750Settings) -> TMD750Settings {
        var result = new
        merge(since: original, into: &result.image)
        return result
    }

    /// What an upload has to change on a radio that holds `current`.
    ///
    /// - Parameter baseline: the image last read from this radio. Only settings
    ///   edited since then are sent. Nil sends every setting that differs.
    func changes(on current: Data, baseline: Data?) throws -> TMD750SettingChanges {
        var result = TMD750SettingChanges(image: current), conflicts: [String] = [], refused: [String] = []
        for menu in Self.allMenus {
            for field in menu.fields {
                let new = bytes(field), old = Self.bytes(field, in: current, profile: profile)
                guard new != old else { continue }
                if let baseline {
                    let before = Self.bytes(field, in: baseline, profile: profile)
                    guard new != before else { continue }
                    if before != old { conflicts.append(menu.number); continue }
                }
                if !field.accepts(new) { refused.append(menu.number); continue }
                Self.set(field, new, in: &result.image, profile: profile)
                result.menus.append(menu.number)
            }
        }
        func once(_ menus: [String]) -> [String] { menus.reduce(into: []) { if $0.last != $1 { $0.append($1) } } }
        guard conflicts.isEmpty else { throw TMD750Error.settingsChangedOnRadio(once(conflicts)) }
        guard refused.isEmpty else { throw TMD750Error.settingsNotValid(once(refused)) }
        result.menus = once(result.menus)
        return result
    }
}

struct TMD750SettingChanges {
    /// The radio's memory with the new settings in it.
    var image: Data
    /// The menus that change.
    var menus: [String] = []
}
