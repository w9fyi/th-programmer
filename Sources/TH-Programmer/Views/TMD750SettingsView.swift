// TMD750SettingsView.swift — The TM-D750's menus on the Radio, APRS and D-STAR tabs

import SwiftUI

/// Shows the TM-D750's menus while a TM-D750 image is open, and the
/// handhelds' screen otherwise.
struct SettingsForRadio<Handheld: View>: View {
    @EnvironmentObject var store: RadioStore
    let sections: [TMD750MenuSection]
    @ViewBuilder let handheld: Handheld

    var body: some View {
        if let map = store.memoryMap, map.model == .tmd750 {
            if let settings = TMD750Settings(image: map.raw) {
                TMD750SettingsView(sections: sections, map: map, settings: settings)
            } else {
                Text("This image holds channels only. Download from the TM-D750 to edit its settings.")
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(40)
            }
        } else {
            handheld
        }
    }
}

struct TMD750SettingsView: View {
    @EnvironmentObject var store: RadioStore
    let sections: [TMD750MenuSection]
    /// The image being edited. Every tab and window shares it.
    @State private var source: MemoryMap
    @State private var settings: TMD750Settings
    @State private var original: TMD750Settings
    @State private var search = ""
    /// Raised to make every typed field show its stored value again.
    @State private var reloads = 0

    init(sections: [TMD750MenuSection], map: MemoryMap, settings: TMD750Settings) {
        self.sections = sections
        _source = State(initialValue: map)
        _settings = State(initialValue: settings)
        _original = State(initialValue: settings)
    }

    static func found(_ search: String, in sections: [TMD750MenuSection]) -> [TMD750MenuSection] {
        sections.compactMap { section in
            let menus = section.menus.filter { $0.matches(search) }
            return menus.isEmpty ? nil : TMD750MenuSection(title: section.title, menus: menus)
        }
    }

    var body: some View {
        let found = Self.found(search, in: sections)
        VStack(spacing: 0) {
            HStack {
                TextField("Find a menu", text: $search, prompt: Text("Name or number"))
                    .accessibilityLabel("Find a menu by name or number")
                Text(settings.profileName)
                    .accessibilityLabel("Settings of \(settings.profileName), the set the radio was using")
            }
            .padding(12)
            Form {
                ForEach(found) { section in
                    Section(section.title) {
                        ForEach(section.menus) { menu in
                            ForEach(menu.fields) { field in
                                TMD750FieldView(menu: menu, field: field, settings: $settings)
                            }
                            if menu.number == "950" {
                                Button("Set Clock to This Mac’s Time (950)") { Task { await store.setTMD750Clock() } }
                                    .disabled(store.isBusy || store.portPath.isEmpty || store.liveConnected)
                                    .accessibilityLabel("Set the clock to this Mac’s time, menu 950")
                                    .accessibilityHint("Sets the date and time on the radio at once. Save and upload are not needed.")
                                if let field = menu.fields.first, let advice = RadioSettings.timeZoneAdvice(settings[byte: field]) {
                                    Text(advice).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                if found.isEmpty { Text("No menu on this tab matches “\(search)”.") }
            }
            .formStyle(.grouped)
            .id(reloads)
            Divider()
            HStack {
                Button("Revert") {
                    settings = original
                    reloads += 1
                    store.announceAccessibility("Settings reverted.")
                }
                .accessibilityLabel("Revert settings to last saved values")
                Spacer()
                Button("Save") {
                    store.applyTMD750Settings(settings, since: original)
                    original = settings
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Save settings to memory image")
            }
            .disabled(settings == original)
            .padding(12)
        }
        .onReceive(store.$memoryMap) { map in
            guard let map, map.model == .tmd750, let new = TMD750Settings(image: map.raw) else { return }
            if map === source {
                // Something else was edited, such as a channel or another tab.
                // Keep what was typed here and not saved yet.
                guard new != original else { return }
                settings = settings.moved(from: original, to: new)
            } else {
                source = map
                settings = new
                reloads += 1
            }
            original = new
        }
    }
}

// MARK: - One setting

struct TMD750FieldView: View {
    let menu: TMD750Menu
    let field: TMD750Field
    @Binding var settings: TMD750Settings

    private var title: String {
        menu.fields.count == 1 ? "\(menu.title) (\(menu.number))" : "\(field.name) (\(menu.number))"
    }
    /// The name first, so it is heard before the number.
    private var label: String {
        menu.fields.count == 1 ? "\(menu.title), menu \(menu.number)" : "\(field.name), \(menu.title), menu \(menu.number)"
    }

    var body: some View {
        switch field.kind {
        case .toggle, .narrow:
            Toggle(title, isOn: Binding(get: { settings[isOn: field] }, set: { settings[isOn: field] = $0 }))
                .accessibilityLabel(label)
                .accessibilityHint(field.hint)
        case let .choice(options, _):
            SettingPicker(title, selection: Binding(get: { settings[byte: field] }, set: { settings[byte: field] = $0 }),
                          options: options, label: label)
                .accessibilityHint(field.hint)
        case let .text(rule, length):
            SettingTextField(title, text: Binding(get: { settings[text: field] }, set: { settings[text: field] = $0 }),
                             maxLength: length, rule: rule, label: label)
                .accessibilityHint(field.hint.isEmpty ? "Up to \(length) characters" : field.hint)
        case let .entry(entry):
            SettingEntryField(title: title, label: label, hint: field.hint, entry: entry,
                             bytes: Binding(get: { settings.bytes(field) }, set: { settings.set(field, $0) }))
        case .groups:
            ForEach(0..<GROUP_COUNT, id: \.self) { group in
                let name = settings.groupName(group)
                Toggle("Link \(name) (\(menu.number))", isOn: Binding(
                    get: { settings.isGroupLinked(group, field) },
                    set: { settings.setGroup(group, linked: $0, field) }))
                    .accessibilityLabel("Link \(name), group \(group), menu \(menu.number)")
            }
        }
    }
}
