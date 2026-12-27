// ReflectorView.swift — D-STAR reflector gateway tab

import SwiftUI
import CoreAudio

struct ReflectorView: View {
    @EnvironmentObject var reflectorStore: ReflectorStore

    @State private var reflectorType: ReflectorTarget.ReflectorType = .ref
    @State private var reflectorNumber: String = "001"
    @State private var reflectorModule: String = "A"

    private let modules = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map { String($0) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                modeSection
                Divider()
                if reflectorStore.gatewayMode == .terminalMode {
                    radioSection
                    Divider()
                }
                connectionSection
                Divider()
                favoritesSection
                Divider()
                groupsSection
                Divider()
                if reflectorStore.gatewayMode == .software {
                    audioSection
                    Divider()
                }
                pttSection
                Divider()
                slowDataSection
                Divider()
                heardStationsSection
            }
            .padding()
        }
    }

    // MARK: - Mode Section

    private var modeSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Gateway Mode", selection: $reflectorStore.gatewayMode) {
                    ForEach(GatewayMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Gateway mode")
                .accessibilityHint("Terminal Mode uses a radio. Mac Audio needs none.")
                .disabled(reflectorStore.connectionState != .disconnected || reflectorStore.isFindingRadio)

                Text(reflectorStore.gatewayMode.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } label: {
            Label("Mode", systemImage: "switch.2")
                .font(.headline)
        }
    }

    // MARK: - Radio Section (Terminal Mode)

    private var radioSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Text(reflectorStore.radioStatus)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Radio status: \(reflectorStore.radioStatus)")
                    .accessibilityAddTraits(.updatesFrequently)

                if reflectorStore.radioReady || reflectorStore.isFindingRadio {
                    Button(reflectorStore.isFindingRadio ? "Stop Looking" : "Disconnect Radio") {
                        reflectorStore.disconnectRadio()
                    }
                } else {
                    Button("Connect Radio") { reflectorStore.connectRadio() }
                        .buttonStyle(.borderedProminent)
                }

                Text("Put the radio in Terminal Mode first, in Menu 650. A radio that is paired or connected by USB is found by itself. If there are several, you choose which one to use.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("Radio", systemImage: "antenna.radiowaves.left.and.right")
                .font(.headline)
        }
    }

    // MARK: - Favorites Section

    private var favoritesSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(reflectorStore.favoritesManager.favorites.enumerated()), id: \.element.id) { index, favorite in
                    HStack {
                        Button(favorite.menuTitle) { reflectorStore.link(to: favorite.target) }
                            .accessibilityLabel("Connect to \(favorite.menuTitle)")
                            .accessibilityHint(index < 9 ? "Command-\(index + 1)" : "")
                        Spacer()
                        Button("Remove") { reflectorStore.removeFavorite(id: favorite.id) }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.red)
                            .accessibilityLabel("Remove \(favorite.menuTitle) from favorites")
                    }
                }
                Button("Add Favorite…") { reflectorStore.showAddFavorite = true }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("Favorites", systemImage: "star.fill")
                .font(.headline)
        }
    }

    // MARK: - QuadNet Groups Section

    private var groupsSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Text("Join a group, then transmit with TO set to CQCQCQ, as for a reflector. Joining shows your callsign and internet address on QuadNet, and everyone in the group hears you.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(QuadNetGroup.all) { group in
                    if group == reflectorStore.connectedGroup {
                        Button("Leave \(group.menuTitle)") { reflectorStore.disconnect() }
                    } else {
                        Button("Join \(group.menuTitle)") { reflectorStore.join(group) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("QuadNet Groups", systemImage: "person.3")
                .font(.headline)
        }
    }

    // MARK: - Connection Section

    private var connectionSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(reflectorStore.myCallsign.isEmpty ? "No callsign yet" : "Callsign: \(reflectorStore.myCallsign)")
                    SettingsLink { Text(reflectorStore.myCallsign.isEmpty ? "Enter Callsign in Settings…" : "Change in Settings…") }
                        .buttonStyle(.link)
                        .accessibilityLabel(reflectorStore.myCallsign.isEmpty ? "Enter callsign in Settings" : "Change callsign in Settings")
                }

                // Reflector type picker
                LabeledContent("Reflector Type") {
                    Picker("Reflector Type", selection: $reflectorType) {
                        ForEach(ReflectorTarget.ReflectorType.allCases) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 240)
                    .accessibilityLabel("Reflector type")
                }

                HStack(spacing: 16) {
                    // Reflector number
                    LabeledContent("Number") {
                        TextField("001", text: $reflectorNumber)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 60)
                            .font(.body.monospaced())
                            .accessibilityLabel("Reflector number")
                            .accessibilityHint("Enter a 1 to 3 digit reflector number")
                    }

                    // Module picker
                    LabeledContent("Module") {
                        Picker("Module", selection: $reflectorModule) {
                            ForEach(modules, id: \.self) { mod in
                                Text(mod).tag(mod)
                            }
                        }
                        .frame(width: 60)
                        .accessibilityLabel("Reflector module")
                        .accessibilityHint("Select the module letter A through Z")
                    }
                }

                HStack(spacing: 12) {
                    Button("Connect") { connectToReflector() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel("Connect to reflector")
                        .accessibilityHint("Links to \(reflectorType.rawValue) \(reflectorNumber) module \(reflectorModule)")

                    Button("Disconnect") { reflectorStore.disconnect() }
                        .buttonStyle(.bordered)
                        .tint(.red)
                        .disabled(reflectorStore.connectionState == .disconnected)
                        .accessibilityLabel("Disconnect from reflector")

                    Button("Browse Reflectors…") { reflectorStore.showDirectory = true }
                        .buttonStyle(.bordered)
                        .accessibilityHint("Opens a searchable list of D-STAR reflectors")
                }

                // Status
                Text(reflectorStore.statusMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Reflector status: \(reflectorStore.statusMessage)")
                    .accessibilityAddTraits(.updatesFrequently)

                // Connection log (diagnostic)
                if !reflectorStore.connectionLog.isEmpty {
                    DisclosureGroup("Connection Log") {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(reflectorStore.connectionLog.enumerated()), id: \.offset) { _, entry in
                                Text(entry)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Connection log: \(reflectorStore.connectionLog.joined(separator: ". "))")
                    }
                }
            }
        } label: {
            Label("Reflector", systemImage: "network")
                .font(.headline)
        }
    }

    // MARK: - Audio Section (Software mode only)

    private var audioSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                // Input device picker (microphone for TX)
                LabeledContent("Microphone") {
                    Picker("Microphone", selection: inputDeviceBinding) {
                        Text("System Default").tag(AudioDeviceID(0))
                        ForEach(reflectorStore.availableInputDevices) { device in
                            Text(device.name).tag(device.id)
                        }
                    }
                    .frame(minWidth: 240)
                    .accessibilityLabel("Microphone")
                    .accessibilityHint("Select the microphone for transmitting. Bluetooth headsets and USB mics appear here once paired in System Settings.")
                }

                // Output device picker (speaker for RX)
                LabeledContent("Speaker") {
                    Picker("Speaker", selection: outputDeviceBinding) {
                        Text("System Default").tag(AudioDeviceID(0))
                        ForEach(reflectorStore.availableOutputDevices) { device in
                            Text(device.name).tag(device.id)
                        }
                    }
                    .frame(minWidth: 240)
                    .accessibilityLabel("Speaker")
                    .accessibilityHint("Select the speaker or headphones for receiving audio. Bluetooth headphones appear here once paired in System Settings.")
                }

                // Bluetooth / external device guidance
                Text("Bluetooth headphones, USB headsets, and other audio devices appear in the pickers above once paired through macOS System Settings \u{2192} Bluetooth.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Bluetooth headphones, USB headsets, and other audio devices appear in the pickers above once paired through macOS System Settings, Bluetooth.")

                // RX Level
                LabeledContent("RX Level") {
                    ProgressView(value: Double(reflectorStore.rxLevel))
                        .frame(width: 200)
                        .accessibilityLabel("Receive audio level")
                        .accessibilityValue("\(Int(reflectorStore.rxLevel * 100)) percent")
                }

                // TX Level
                LabeledContent("TX Level") {
                    ProgressView(value: Double(reflectorStore.txLevel))
                        .frame(width: 200)
                        .accessibilityLabel("Transmit audio level")
                        .accessibilityValue("\(Int(reflectorStore.txLevel * 100)) percent")
                }
            }
        } label: {
            Label("Audio", systemImage: "speaker.wave.2")
                .font(.headline)
        }
    }

    // MARK: - PTT Section

    private var pttSection: some View {
        GroupBox {
            VStack(spacing: 12) {
                if reflectorStore.gatewayMode == .terminalMode {
                    Text("PTT is controlled by the radio in Terminal Mode.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 8)
                        .accessibilityLabel("PTT is controlled by the radio in Terminal Mode")
                } else {
                    Button(action: {
                        reflectorStore.togglePTT()
                    }) {
                        Text(reflectorStore.isPTT ? "Release PTT" : "Push to Talk")
                            .font(.title2.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(reflectorStore.isPTT ? .red : .accentColor)
                    .disabled(reflectorStore.connectionState != .connected)
                    .accessibilityLabel(reflectorStore.isPTT ? "Release push to talk" : "Push to talk")
                    .accessibilityHint(reflectorStore.isPTT
                        ? "Press to stop transmitting"
                        : "Press to start transmitting. You can also press the space bar.")
                    .keyboardShortcut(.space, modifiers: [])

                    if reflectorStore.isPTT, reflectorStore.txTimeRemaining > 0 {
                        let minutes = reflectorStore.txTimeRemaining / 60
                        let seconds = reflectorStore.txTimeRemaining % 60
                        Text("Time remaining: \(String(format: "%d:%02d", minutes, seconds))")
                            .font(.callout.monospaced())
                            .foregroundStyle(reflectorStore.txTimeRemaining <= 30 ? .red : .secondary)
                            .accessibilityLabel("Transmit time remaining")
                            .accessibilityValue("\(reflectorStore.txTimeRemaining) seconds")
                            .accessibilityAddTraits(.updatesFrequently)
                    }

                    Text("Press Space bar to toggle PTT")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } label: {
            Label("Transmit", systemImage: "mic.fill")
                .font(.headline)
        }
    }

    // MARK: - Slow Data Section

    private var slowDataSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                if reflectorStore.rxSlowDataText.isEmpty && reflectorStore.rxGPSPosition.isEmpty {
                    Text("No slow data received")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 8)
                        .accessibilityLabel("No slow data received")
                } else {
                    if !reflectorStore.rxSlowDataText.isEmpty {
                        LabeledContent("Message") {
                            Text(reflectorStore.rxSlowDataText)
                                .font(.body.monospaced())
                        }
                        .accessibilityLabel("Slow data message: \(reflectorStore.rxSlowDataText)")
                        .accessibilityAddTraits(.updatesFrequently)
                    }
                    if !reflectorStore.rxGPSPosition.isEmpty {
                        LabeledContent("GPS") {
                            Text(reflectorStore.rxGPSPosition)
                                .font(.body.monospaced())
                        }
                        .accessibilityLabel("GPS position: \(reflectorStore.rxGPSPosition)")
                        .accessibilityAddTraits(.updatesFrequently)
                    }
                }
            }
        } label: {
            Label("Slow Data", systemImage: "text.bubble")
                .font(.headline)
        }
    }

    // MARK: - Heard Stations Section

    private var heardStationsSection: some View {
        GroupBox {
            if reflectorStore.heardStations.isEmpty {
                Text("No stations heard yet")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
                    .accessibilityLabel("No stations heard yet")
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    // Header row
                    HStack {
                        Text("Callsign")
                            .font(.caption.bold())
                            .frame(width: 100, alignment: .leading)
                        Text("Time")
                            .font(.caption.bold())
                            .frame(width: 80, alignment: .leading)
                        Text("Message")
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityHidden(true)

                    Divider()

                    ForEach(reflectorStore.heardStations) { station in
                        HStack {
                            Text(station.callsign)
                                .font(.body.monospaced())
                                .frame(width: 100, alignment: .leading)
                            Text(station.timeString)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 80, alignment: .leading)
                            Text(station.message)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(station.callsign) at \(station.timeString)")
                    }
                }
            }
        } label: {
            Label("Heard Stations (\(reflectorStore.heardStations.count))", systemImage: "person.2.wave.2")
                .font(.headline)
        }
    }

    // MARK: - Helpers

    private func connectToReflector() {
        guard let target = ReflectorTarget(reflectorType.rawValue + reflectorNumber + reflectorModule) else {
            reflectorStore.announceAccessibility("The reflector number must be 1 to 999.")
            return
        }
        reflectorStore.link(to: target)
    }

    private var inputDeviceBinding: Binding<AudioDeviceID> {
        Binding<AudioDeviceID>(
            get: { self.reflectorStore.selectedInputDeviceID ?? 0 },
            set: { self.reflectorStore.setInputDevice($0) }
        )
    }

    private var outputDeviceBinding: Binding<AudioDeviceID> {
        Binding<AudioDeviceID>(
            get: { self.reflectorStore.selectedOutputDeviceID ?? 0 },
            set: { self.reflectorStore.setOutputDevice($0) }
        )
    }
}
