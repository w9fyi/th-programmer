// SettingPlace.swift — Where each radio setting sits in the memory image

import Foundation

/// One setting and its place in the memory image.
///
/// Writing changes a place only when its value differs from what the image
/// already holds, so saving one setting leaves every other byte alone.
enum SettingPlace<Settings> {
    case byte(WritableKeyPath<Settings, UInt8>, Int)
    case flag(WritableKeyPath<Settings, Bool>, Int)
    /// Two bytes, the low one first.
    case word(WritableKeyPath<Settings, UInt16>, Int)
    /// Part of a byte that also holds other settings. The mask starts at bit 0.
    case lowBits(WritableKeyPath<Settings, UInt8>, Int, mask: UInt8)
    /// One bit of a byte that also holds other settings.
    case bit(WritableKeyPath<Settings, Bool>, Int, mask: UInt8)
    /// Text filled up with zero bytes.
    case text(WritableKeyPath<Settings, String>, Int, length: Int)
    /// A callsign field. Spaces after the callsign are not part of it.
    case callsign(WritableKeyPath<Settings, String>, Int, length: Int)
    /// Bytes for a setting the user types as a SettingEntry. Bits outside the
    /// mask read as 0 and are never changed.
    case bytes(WritableKeyPath<Settings, [UInt8]>, Int, mask: [UInt8])

    func read(from image: Data, into settings: inout Settings) {
        switch self {
        case let .byte(key, offset):
            settings[keyPath: key] = image.uint8(at: offset)
        case let .flag(key, offset):
            settings[keyPath: key] = image.uint8(at: offset) != 0
        case let .word(key, offset):
            settings[keyPath: key] = UInt16(image.uint8(at: offset)) | UInt16(image.uint8(at: offset + 1)) << 8
        case let .lowBits(key, offset, mask):
            settings[keyPath: key] = image.uint8(at: offset) & mask
        case let .bit(key, offset, mask):
            settings[keyPath: key] = image.uint8(at: offset) & mask != 0
        case let .text(key, offset, length):
            settings[keyPath: key] = image.settingText(at: offset, length: length)
        case let .callsign(key, offset, length):
            settings[keyPath: key] = image.settingText(at: offset, length: length)
                .trimmingCharacters(in: .whitespaces)
        case let .bytes(key, offset, mask):
            settings[keyPath: key] = mask.enumerated().map { image.uint8(at: offset + $0) & $1 }
        }
    }

    func write(_ settings: Settings, replacing current: Settings, to image: inout Data) {
        switch self {
        case let .byte(key, offset):
            guard settings[keyPath: key] != current[keyPath: key] else { return }
            image.setUInt8(settings[keyPath: key], at: offset)
        case let .flag(key, offset):
            guard settings[keyPath: key] != current[keyPath: key] else { return }
            image.setUInt8(settings[keyPath: key] ? 1 : 0, at: offset)
        case let .word(key, offset):
            guard settings[keyPath: key] != current[keyPath: key] else { return }
            image.setUInt8(UInt8(settings[keyPath: key] & 0xFF), at: offset)
            image.setUInt8(UInt8(settings[keyPath: key] >> 8), at: offset + 1)
        case let .lowBits(key, offset, mask):
            guard settings[keyPath: key] != current[keyPath: key] else { return }
            image.setUInt8(image.uint8(at: offset) & ~mask | settings[keyPath: key] & mask, at: offset)
        case let .bit(key, offset, mask):
            guard settings[keyPath: key] != current[keyPath: key] else { return }
            let others = image.uint8(at: offset) & ~mask
            image.setUInt8(settings[keyPath: key] ? others | mask : others, at: offset)
        case let .text(key, offset, length), let .callsign(key, offset, length):
            guard settings[keyPath: key] != current[keyPath: key] else { return }
            image.setSettingText(settings[keyPath: key], at: offset, length: length)
        case let .bytes(key, offset, mask):
            let new = settings[keyPath: key]
            guard new != current[keyPath: key], new.count == mask.count else { return }
            for (i, mask) in mask.enumerated() {
                image.setUInt8(image.uint8(at: offset + i) & ~mask | new[i] & mask, at: offset + i)
            }
        }
    }
}

/// A group of settings kept in the memory image.
protocol ImageSettings: Equatable {
    init()
    init(from image: Data)
    static var places: [SettingPlace<Self>] { get }
}

extension ImageSettings {
    init(from image: Data) {
        self.init()
        readPlaces(from: image)
    }

    func write(to image: inout Data) {
        writePlaces(to: &image)
    }

    mutating func readPlaces(from image: Data) {
        for place in Self.places { place.read(from: image, into: &self) }
    }

    func writePlaces(to image: inout Data) {
        let current = Self(from: image)
        for place in Self.places { place.write(self, replacing: current, to: &image) }
    }
}

extension Data {
    /// ASCII text up to the first zero or 0xFF byte.
    func settingText(at offset: Int, length: Int) -> String {
        let bytes = (offset..<Swift.min(offset + length, Swift.max(offset, count)))
            .map { uint8(at: $0) }
            .prefix { $0 != 0x00 && $0 != 0xFF }
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }

    /// Writes ASCII text and fills the rest of the field with zero bytes.
    mutating func setSettingText(_ text: String, at offset: Int, length: Int) {
        let bytes = Array(text.utf8.filter { (0x20...0x7E).contains($0) }.prefix(length))
        for i in 0..<length { setUInt8(i < bytes.count ? bytes[i] : 0x00, at: offset + i) }
    }
}

// MARK: - Choices

/// One choice of a setting: the value stored in the image, and its name.
struct SettingOption: Hashable {
    let value: UInt8
    let name: String

    /// Choices stored as 0, 1, 2 and so on.
    static func list(_ names: [String]) -> [SettingOption] {
        names.enumerated().map { SettingOption(value: UInt8($0.offset), name: $0.element) }
    }

    /// The choices, plus the current value when it is not one of them, so a
    /// picker never shows an empty or wrong choice.
    static func including(_ value: UInt8, in options: [SettingOption]) -> [SettingOption] {
        options.contains { $0.value == value } ? options
            : options + [SettingOption(value: value, name: "Unknown (\(value))")]
    }
}
