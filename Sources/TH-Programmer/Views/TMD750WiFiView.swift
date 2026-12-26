// TMD750WiFiView.swift — Set the TM-D750's Wi-Fi network from the Mac

import SwiftUI

struct TMD750WiFiView: View {
    @EnvironmentObject var store: RadioStore
    @EnvironmentObject var aprs: APRSStore

    private var radioInUse: Bool { store.liveConnected || aprs.phase != .off }

    private var status: String {
        if store.isBusy { return store.progress?.message ?? "Working…" }
        if radioInUse { return "The radio is in use. Stop Live Control or APRS receiving first." }
        return store.wifiStatus
    }

    var body: some View {
        TMD750WiFiForm(portPath: $store.portPath, ports: store.availablePorts, savedName: store.wifiName,
                       status: status, ready: !store.portPath.isEmpty && !store.isBusy && !radioInUse,
                       read: { await store.readWiFi() },
                       write: { await store.writeWiFi(name: $0, password: $1) })
            .onAppear { if !store.isBusy { store.refreshPorts() } }
            .alert("Wi-Fi", isPresented: Binding(get: { store.wifiError != nil }, set: { if !$0 { store.wifiError = nil } })) {
                Button("OK", role: .cancel) { store.wifiError = nil }
            } message: {
                Text(store.wifiError ?? "")
            }
    }
}

struct TMD750WiFiForm: View {
    @Binding var portPath: String
    let ports: [String]
    let savedName: String?
    let status: String
    let ready: Bool
    let read: () async -> Void
    /// Returns true once the radio has stored the network.
    let write: (String, String) async -> Bool

    @State var name = ""
    @State var password = ""

    private var canWrite: Bool { ready && !name.isEmpty && !password.isEmpty }

    var body: some View {
        Form {
            Section {
                Picker("Radio", selection: $portPath) {
                    if !ports.contains(portPath) { Text("Choose a radio").tag(portPath) }
                    ForEach(ports, id: \.self) { port in
                        Text(THD75BluetoothLink.displayName(forPortPath: port)).tag(port)
                    }
                }
                LabeledContent("Network on the radio", value: savedName ?? "Not read yet")
                Button("Read from Radio") { Task { await read() } }
                    .disabled(!ready)
                    .accessibilityHint("Shows which network the TM-D750 has saved. The radio restarts afterward.")
            }
            Section("New Network") {
                TextField("Network name", text: $name)
                    .autocorrectionDisabled()
                    .accessibilityHint("Capital letters must match the network exactly")
                SecureField("Password", text: $password)
                    .onSubmit(submit)
                Button("Write to Radio", action: submit)
                    .disabled(!canWrite)
                    .accessibilityHint("Replaces the network saved on the TM-D750. The radio restarts, then tries to join.")
            }
            Text(status)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .formStyle(.grouped)
    }

    private func submit() {
        guard canWrite else { return }
        Task { if await write(name, password) { password = "" } }
    }
}

struct TMD750WiFiCommand: View {
    static let windowID = "d750-wifi"
    @Environment(\.openWindow) private var openWindow

    var body: some View { Button("TM-D750 Wi-Fi") { openWindow(id: Self.windowID) } }
}
