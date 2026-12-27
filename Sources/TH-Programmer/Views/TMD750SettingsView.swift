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
        case .toggle:
            Toggle(title, isOn: Binding(get: { settings[isOn: field] }, set: { settings[isOn: field] = $0 }))
                .accessibilityLabel(label)
                .accessibilityHint(field.hint)
        case let .choice(options):
            SettingPicker(title, selection: Binding(get: { settings[byte: field] }, set: { settings[byte: field] = $0 }),
                          options: options, label: label)
                .accessibilityHint(field.hint)
        case let .text(rule, length):
            SettingTextField(title, text: Binding(get: { settings[text: field] }, set: { settings[text: field] = $0 }),
                             maxLength: length, rule: rule, label: label)
                .accessibilityHint(field.hint.isEmpty ? "Up to \(length) characters" : field.hint)
        case let .entry(entry):
            TMD750EntryField(title: title, label: label, hint: field.hint, entry: entry,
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

/// A setting the user types. It changes as soon as the text is something the
/// radio takes. Until then the field says what it needs.
private struct TMD750EntryField: View {
    let title: String
    let label: String
    let hint: String
    let entry: TMD750Entry
    @Binding var bytes: [UInt8]
    @State private var typed: String

    init(title: String, label: String, hint: String, entry: TMD750Entry, bytes: Binding<[UInt8]>) {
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
    }
}
