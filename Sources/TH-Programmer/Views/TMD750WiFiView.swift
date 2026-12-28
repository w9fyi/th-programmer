// TMD750WiFiView.swift — The TM-D750's saved Wi-Fi networks, set from the Mac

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
        TMD750WiFiForm(portPath: $store.portPath, ports: store.availablePorts, networks: store.wifiNetworks,
                       status: status, ready: !store.portPath.isEmpty && !store.isBusy && !radioInUse,
                       read: { await store.readWiFi() },
                       write: { await store.writeWiFi(name: $0, password: $1, security: $2, reconnects: $3) },
                       remove: { await store.removeWiFi(name: $0) })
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
    /// Nil until they were read.
    let networks: [TMD750WiFiNetwork]?
    let status: String
    let ready: Bool
    let read: () async -> Void
    /// Returns true once the radio has stored the network.
    let write: (String, String?, TMD750WiFiSecurity, Bool) async -> Bool
    let remove: (String) async -> Void

    @State var name = ""
    @State var password = ""
    @State private var security = TMD750WiFiSecurity.wpa2or3
    @State private var reconnects = true
    @State private var removing: String?

    private var isSaved: Bool { networks?.contains { $0.name == name } == true }
    private var canWrite: Bool { ready && !name.isEmpty && (!password.isEmpty || isSaved || security == .open) }

    var body: some View {
        Form {
            Section {
                Picker("Radio", selection: $portPath) {
                    if !ports.contains(portPath) { Text("Choose a radio").tag(portPath) }
                    ForEach(ports, id: \.self) { port in
                        Text(THD75BluetoothLink.displayName(forPortPath: port)).tag(port)
                    }
                }
                Button("Read from Radio") { Task { await read() } }
                    .disabled(!ready)
                    .accessibilityHint("Shows which networks the TM-D750 has saved. The radio restarts afterward.")
            }
            Section("Saved Networks") {
                if let networks {
                    if networks.isEmpty { Text("None") }
                    ForEach(networks) { network in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(network.name)
                                Text(detail(network)).font(.caption).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                            Spacer()
                            Button("Edit") {
                                name = network.name; password = ""
                                security = network.security; reconnects = network.reconnects
                            }
                            .accessibilityLabel("Edit \(network.name)")
                            .accessibilityHint("Fills in the fields below")
                            Button("Remove…") { removing = network.name }
                                .disabled(!ready)
                                .accessibilityLabel("Remove \(network.name)")
                        }
                    }
                } else {
                    Text("Not read yet")
                }
            }
            Section("Add or Change a Network") {
                TextField("Network name", text: $name)
                    .autocorrectionDisabled()
                    .accessibilityHint("Capital letters must match the network exactly")
                Picker("Security", selection: $security) {
                    ForEach(TMD750WiFiSecurity.allCases) { Text($0.name).tag($0) }
                }
                if security != .open {
                    SecureField("Password", text: $password)
                        .onSubmit(submit)
                        .accessibilityHint(isSaved ? "Leave it empty to keep the saved one" : "")
                }
                Toggle("Reconnect automatically", isOn: $reconnects)
                Button("Write to Radio", action: submit)
                    .disabled(!canWrite)
                    .accessibilityHint("Saves the network next to the others. One with the same name is replaced. The radio restarts, then tries to join.")
            }
            Text(status)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .formStyle(.grouped)
        .confirmationDialog("Remove \(removing ?? "") from the TM-D750?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { name in
            Button("Remove", role: .destructive) { Task { await remove(name) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Its password is removed too. The radio restarts afterward.") }
    }

    private func detail(_ network: TMD750WiFiNetwork) -> String {
        "Security \(network.security.name), reconnect \(network.reconnects ? "on" : "off")"
    }

    private func submit() {
        guard canWrite else { return }
        Task { if await write(name, password.isEmpty ? nil : password, security, reconnects) { password = "" } }
    }
}

struct TMD750WiFiCommand: View {
    static let windowID = "d750-wifi"
    @Environment(\.openWindow) private var openWindow

    var body: some View { Button("TM-D750 Wi-Fi") { openWindow(id: Self.windowID) } }
}
