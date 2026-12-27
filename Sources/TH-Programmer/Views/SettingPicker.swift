// SettingPicker.swift — Menu of the choices for one radio setting

import SwiftUI

struct SettingPicker: View {
    let title: String
    @Binding var selection: UInt8
    let options: [SettingOption]
    let label: String

    init(_ title: String, selection: Binding<UInt8>, options: [SettingOption], label: String) {
        self.title = title
        _selection = selection
        self.options = options
        self.label = label
    }

    init(_ title: String, selection: Binding<UInt8>, options: [String], label: String) {
        self.init(title, selection: selection, options: SettingOption.list(options), label: label)
    }

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(SettingOption.including(selection, in: options), id: \.value) { option in
                Text(option.name).tag(option.value)
            }
        }
        .pickerStyle(.menu)
        .accessibilityLabel(label)
    }
}
