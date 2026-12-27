// AppSettingsView.swift — Cmd+, settings window: 5 tabs

import SwiftUI
import Combine

struct AppSettingsView: View {
    var body: some View {
        TabView {
            StationSettingsView()
                .tabItem { Label("My Station", systemImage: "person.crop.circle") }

            CommunicationSettingsView()
                .tabItem { Label("Communication", systemImage: "cable.connector") }

            SettingsForRadio(sections: TMD750Settings.radioSections) {
                HandheldOnly(feature: "Radio settings", thd75Only: true) { RadioSettingsTabContent() }
            }
                .tabItem { Label("Radio", systemImage: "radio") }

            SettingsForRadio(sections: TMD750Settings.aprsSections) {
                HandheldOnly(feature: "APRS settings") { APRSSettingsView() }
            }
                .tabItem { Label("APRS", systemImage: "location.circle") }

            SettingsForRadio(sections: TMD750Settings.dstarSections) {
                HandheldOnly(feature: "D-STAR settings", thd75Only: true) { DSTARSettingsView() }
            }
                .tabItem { Label("D-STAR", systemImage: "dot.radiowaves.left.and.right") }
        }
        .frame(minWidth: 600, minHeight: 480)
    }
}

// MARK: - Radio tab wrapper (manages its own state, save button at bottom)

private struct RadioSettingsTabContent: View {
    @EnvironmentObject var store: RadioStore
    @State private var settings: RadioSettings = RadioSettings(from: Data())
    @State private var original: RadioSettings = RadioSettings(from: Data())

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                RadioSettingsForm(settings: $settings)
                    .padding(.bottom, 8)
            }
            Divider()
            HStack {
                Button("Revert") {
                    settings = original
                    store.announceAccessibility("Radio settings reverted.")
                }
                .disabled(settings == original)
                .accessibilityLabel("Revert radio settings to last saved values")
                Spacer()
                Button("Save") {
                    store.applyRadioSettings(settings)
                    original = settings
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.memoryMap == nil || settings == original)
                .accessibilityLabel("Save radio settings to memory image")
            }
            .padding(12)
        }
        .onAppear { loadSettings(from: store.memoryMap) }
        .onReceive(store.$memoryMap) { loadSettings(from: $0) }
    }

    /// Takes the image as an argument: the store publishes a new image just
    /// before it replaces the old one, so reading the store would show the old.
    private func loadSettings(from map: MemoryMap?) {
        guard let map else { return }
        let s = map.radioSettings()
        settings = s
        original = s
    }
}
