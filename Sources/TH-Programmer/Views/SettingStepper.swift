// SettingStepper.swift — A number setting that VoiceOver reads with its unit

import SwiftUI

struct SettingStepper: View {
    let title: String
    @Binding var value: UInt8
    let range: ClosedRange<UInt8>
    let unit: String
    let label: String

    init(_ title: String, value: Binding<UInt8>, in range: ClosedRange<UInt8>, unit: String, label: String) {
        self.title = title
        _value = value
        self.range = range
        self.unit = unit
        self.label = label
    }

    private var shown: String { "\(value) \(unit)\(value == 1 ? "" : "s")" }

    var body: some View {
        Stepper("\(title): \(shown)", value: $value, in: range)
            .accessibilityLabel(label)
            .accessibilityValue(shown)
    }
}
