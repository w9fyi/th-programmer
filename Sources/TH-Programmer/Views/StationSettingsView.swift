// StationSettingsView.swift — The callsign, entered once

import SwiftUI

struct StationSettingsView: View {
    @EnvironmentObject var reflectorStore: ReflectorStore

    var body: some View {
        Form {
            Section("My Station") {
                TextField("Callsign", text: $reflectorStore.myCallsign)
                    .accessibilityHint("Used to connect to D-STAR reflectors. It is saved as you type.")
                Text("Used for every reflector connection, with any radio. Reflectors only accept a callsign that is registered for D-STAR.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
