// SettingFields.swift — Text and number fields for one radio setting

import SwiftUI

/// What a text setting may hold. Typing anything else has no effect.
enum SettingTextRule {
    /// Any plain text.
    case text
    /// Capital letters, digits, and the extra characters.
    case code(extra: String)
    /// Codes separated by commas.
    case codeList(count: Int, length: Int, extra: String)
    case digits

    /// DTMF tones, and a space for a pause.
    case tones

    func clean(_ text: String, maxLength: Int) -> String {
        switch self {
        case .text:
            return String(text.filter { $0.isASCII && !$0.isNewline }.prefix(maxLength))
        case .digits:
            return String(text.filter { $0.isASCII && $0.isNumber }.prefix(maxLength))
        case .tones:
            return String(text.uppercased().filter { "0123456789ABCD*# ".contains($0) }.prefix(maxLength))
        case let .code(extra):
            return String(Self.code(text, extra: extra).prefix(maxLength))
        case let .codeList(count, length, extra):
            let codes = text.split(separator: ",", omittingEmptySubsequences: false).prefix(count)
                .map { String(Self.code(String($0), extra: extra).prefix(length)) }
            return String(codes.joined(separator: ",").prefix(maxLength))
        }
    }

    private static func code(_ text: String, extra: String) -> String {
        text.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || extra.contains($0)) }
    }
}

struct SettingTextField: View {
    let title: String
    @Binding var text: String
    let maxLength: Int
    let rule: SettingTextRule
    let label: String
    @FocusState private var isFocused: Bool

    init(_ title: String, text: Binding<String>, maxLength: Int, rule: SettingTextRule = .text, label: String) {
        self.title = title
        _text = text
        self.maxLength = maxLength
        self.rule = rule
        self.label = label
    }

    var body: some View {
        LabeledContent(title) {
            TextField(title, text: $text, prompt: Text("Empty"))
                .labelsHidden()
                .frame(width: min(CGFloat(maxLength) * 10 + 24, 300))
                .accessibilityLabel(label)
                .focused($isFocused)
                .onChange(of: text) { _, typed in
                    // Only typing is checked. What the radio stored is left as it is.
                    guard isFocused else { return }
                    let allowed = rule.clean(typed, maxLength: maxLength)
                    if allowed != typed { text = allowed }
                }
        }
    }
}

/// A number the user types. The setting changes as soon as the number is one
/// the radio takes. Until then the field says what it needs.
struct SettingNumberField: View {
    let title: String
    @Binding var value: UInt16
    let range: ClosedRange<UInt16>
    /// 0 for whole numbers, 2 when the radio stores hundredths.
    let decimals: Int
    let label: String
    @State private var typed = ""

    init(_ title: String, value: Binding<UInt16>, in range: ClosedRange<UInt16>, decimals: Int = 0, label: String) {
        self.title = title
        _value = value
        self.range = range
        self.decimals = decimals
        self.label = label
    }

    static func show(_ value: UInt16, decimals: Int) -> String {
        decimals == 0 ? "\(value)" : String(format: "%d.%02d", value / 100, value % 100)
    }

    static func parse(_ text: String, in range: ClosedRange<UInt16>, decimals: Int) -> UInt16? {
        let text = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let number = Double(text), number.isFinite, number >= 0, number < 65_535 else { return nil }
        let stored = (number * (decimals == 0 ? 1 : 100)).rounded()
        guard stored <= 65_535, decimals > 0 || stored == number else { return nil }
        return range.contains(UInt16(stored)) ? UInt16(stored) : nil
    }

    private var parsed: UInt16? { Self.parse(typed, in: range, decimals: decimals) }
    private var need: String {
        "Enter \(Self.show(range.lowerBound, decimals: decimals)) to \(Self.show(range.upperBound, decimals: decimals))"
    }

    var body: some View {
        LabeledContent(title) {
            VStack(alignment: .trailing) {
                TextField(title, text: $typed)
                    .labelsHidden()
                    .frame(width: 100)
                    .accessibilityLabel(label)
                    .accessibilityHint(need)
                if parsed == nil {
                    Text("\(need). The setting is still \(Self.show(value, decimals: decimals)).")
                        .font(.caption)
                }
            }
        }
        .onAppear { typed = Self.show(value, decimals: decimals) }
        .onChange(of: typed) { _, _ in if let parsed, parsed != value { value = parsed } }
        .onChange(of: value) { _, new in if parsed != new { typed = Self.show(new, decimals: decimals) } }
    }
}

/// A setting the user types. It changes as soon as the text is something the
/// radio takes. Until then the field says what it needs.
struct SettingEntryField: View {
    let title: String
    let label: String
    let hint: String
    let entry: SettingEntry
    @Binding var bytes: [UInt8]
    @State private var typed: String

    init(title: String, label: String, hint: String, entry: SettingEntry, bytes: Binding<[UInt8]>) {
        self.title = title
        self.label = label
        self.hint = hint
        self.entry = entry
        _bytes = bytes
        _typed = State(initialValue: entry.show(bytes.wrappedValue))
    }

    private var isValid: Bool { typed == entry.show(bytes) || entry.bytes(from: typed) != nil }

    var body: some View {
        LabeledContent(title) {
            VStack(alignment: .trailing) {
                TextField(title, text: $typed)
                    .labelsHidden()
                    .frame(width: entry == .position ? 220 : 140)
                    .accessibilityLabel(label)
                    .accessibilityHint(hint.isEmpty ? entry.need : "\(entry.need). \(hint)")
                if !isValid {
                    Text("\(entry.need). The setting is still \(entry.show(bytes)).").font(.caption)
                }
            }
        }
        .onChange(of: typed) { _, new in
            // Text that shows the stored value is left alone: a position can
            // hold more than the text does.
            guard new != entry.show(bytes), let stored = entry.bytes(from: new) else { return }
            bytes = stored
        }
        .onChange(of: bytes) { _, new in
            // Changed by something other than typing: a download, or Revert.
            if entry.bytes(from: typed) != new { typed = entry.show(new) }
        }
    }
}

/// The character that picks an APRS symbol from its table.
struct SymbolCodeStepper: View {
    var title = "Code"
    @Binding var code: UInt8
    let label: String

    var body: some View {
        Stepper("\(title): \(String(UnicodeScalar(code)))", value: $code, in: 33...126)
            .accessibilityLabel(label)
            .accessibilityValue(String(UnicodeScalar(code)))
    }
}
