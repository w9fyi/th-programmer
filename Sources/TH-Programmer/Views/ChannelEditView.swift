// ChannelEditView.swift — Form for editing a single channel memory

import SwiftUI
import AppKit

struct ChannelEditView: View {
    @Binding var channel: ChannelMemory
    var model: RadioModel = .handheld

    // What is typed in the frequency and offset fields. A valid value goes into
    // the channel at once, so Done saves it with the cursor still in the field.
    @State private var freqText: String = ""
    @State private var offsetText: String = ""
    // The values to go back to when the text is not a number.
    @State private var lastFreq: UInt32 = 0
    @State private var lastOffset: UInt32 = 0
    @FocusState private var freqFocused: Bool
    @FocusState private var offsetFocused: Bool
    @State private var showClearConfirm = false

    var body: some View {
        Form {
            if channel.empty {
                emptyChannelSection
            } else {
                basicSection
                if !channel.immutable.contains("tone") { toneSection }
                if channel.mode.isDigital {
                    dvSection
                }
                if !channel.immutable.contains("group") {
                    advancedSection
                } else if !channel.immutable.contains("empty") {
                    Section { clearButton }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(channelTitle)
        .onAppear { syncFromChannel() }
        .onChange(of: channel.number) { _, _ in syncFromChannel() }
        .onChange(of: channel.toneMode) { _, mode in
            switch mode {
            case .none:  announceToVoiceOver("Tone squelch off")
            case .tone:  announceToVoiceOver("Transmit CTCSS tone picker available")
            case .tsql:  announceToVoiceOver("Receive CTCSS tone picker available")
            case .dtcs:  announceToVoiceOver("DTCS code picker available")
            case .cross: announceToVoiceOver("Cross tone pickers available")
            }
        }
        .onChange(of: channel.duplex) { _, duplex in
            if duplex == .simplex {
                announceToVoiceOver("Simplex, offset field removed")
            } else {
                announceToVoiceOver("Offset field available")
            }
        }
        .confirmationDialog(
            "Clear \(spokenName)?",
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear", role: .destructive) {
                channel.empty = true
                announceToVoiceOver("\(channel.extdNumber ?? "Channel \(channel.number)") cleared")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All data in this channel will be erased.")
        }
    }

    // MARK: - Sections

    private var emptyChannelSection: some View {
        Section {
            Text("This channel is empty.")
                .foregroundStyle(.secondary)
            Button("Create Channel") {
                channel.empty = false
                channel.name = ""
                channel.freq = 146_000_000
                channel.offset = 600_000
                channel.mode = .fm
                channel.duplex = .simplex
                syncFromChannel()
            }
            .accessibilityLabel("Create \(spokenName)")
        } header: {
            Text(channel.extdNumber ?? "Channel \(channel.number)")
        }
    }

    private var spokenName: String { channel.extdNumber ?? "channel \(channel.number)" }

    private var basicSection: some View {
        Section("Basic") {
            // Name
            if !channel.immutable.contains("name") {
                LabeledContent("Name") {
                    TextField("Up to 16 characters", text: $channel.name)
                        .onChange(of: channel.name) { _, newValue in channel.name = String(newValue.prefix(NAME_LENGTH)) }
                        .accessibilityLabel("Channel name, up to 16 characters")
                }
            }

            // Frequency
            if channel.immutable.contains("freq") {
                LabeledContent("Frequency (MHz)", value: freqText)
            } else {
                LabeledContent("Frequency (MHz)") {
                    TextField("e.g. 146.520", text: $freqText)
                        .focused($freqFocused)
                        .onChange(of: freqText) { _, text in channel.freq = Self.hertz(fromMegahertz: text) ?? lastFreq }
                        .onSubmit { commitFreq() }
                        .onChange(of: freqFocused) { _, focused in if !focused { commitFreq() } }
                        .accessibilityLabel("Frequency in megahertz")
                }
            }

            // Mode
            if !channel.immutable.contains("mode") {
                Picker("Mode", selection: $channel.mode) {
                    ForEach(model.modes) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .accessibilityLabel("Modulation mode")
            }

            // Duplex
            if !channel.immutable.contains("duplex") {
                Picker("Duplex", selection: $channel.duplex) {
                    ForEach(DuplexMode.allCases) { d in
                        Text(d.label.isEmpty ? "Simplex" : d.label).tag(d)
                    }
                }
                .accessibilityLabel("Duplex direction")
            }

            // Offset
            if channel.duplex != .simplex, !channel.immutable.contains("duplex") {
                LabeledContent("Offset (kHz)") {
                    TextField("e.g. 600", text: $offsetText)
                        .focused($offsetFocused)
                        .onChange(of: offsetText) { _, text in channel.offset = Self.hertz(fromKilohertz: text) ?? lastOffset }
                        .onSubmit { commitOffset() }
                        .onChange(of: offsetFocused) { _, focused in if !focused { commitOffset() } }
                        .accessibilityLabel("Offset in kilohertz")
                }
            }

            // Tuning step
            if !channel.immutable.contains("freq") {
                Picker("Tuning Step", selection: $channel.tuningStep) {
                    ForEach(model.tuningSteps, id: \.self) { step in
                        Text(stepLabel(step)).tag(step)
                    }
                }
                .accessibilityLabel("Tuning step")
            }

            // Narrow (the TM-D750 uses the NFM mode for this instead, and the
            // weather channels are preset)
            if model == .handheld, !channel.isWX {
                Toggle("Narrow", isOn: $channel.narrow)
                    .accessibilityLabel("Narrow bandwidth")
            }
        }
    }

    private var toneSection: some View {
        Section("Tone / Squelch") {
            // Tone mode
            Picker("Tone Mode", selection: $channel.toneMode) {
                ForEach(ToneMode.allCases) { m in
                    Text(m.label).tag(m)
                }
            }
            .accessibilityLabel("Tone mode")

            if channel.toneMode == .tone || channel.toneMode == .cross {
                Picker("Transmit Tone (CTCSS)", selection: $channel.rtone) {
                    ForEach(CTCSS_TONES, id: \.self) { t in
                        Text(toneLabel(t)).tag(t)
                    }
                }
                .accessibilityLabel("Transmit CTCSS tone")
            }

            if channel.toneMode == .tsql || channel.toneMode == .cross {
                Picker("Receive Tone (CTCSS)", selection: $channel.ctone) {
                    ForEach(CTCSS_TONES, id: \.self) { t in
                        Text(toneLabel(t)).tag(t)
                    }
                }
                .accessibilityLabel("Receive CTCSS tone")
            }

            if channel.toneMode == .dtcs || channel.toneMode == .cross {
                Picker("DTCS Code", selection: $channel.dtcs) {
                    ForEach(DTCS_CODES, id: \.self) { c in
                        Text(String(format: "%03d", c)).tag(c)
                    }
                }
                .accessibilityLabel("DTCS code")
            }

            if channel.toneMode == .cross {
                Picker("Cross Mode", selection: $channel.crossMode) {
                    ForEach(CrossMode.allCases) { m in
                        Text(m.label).tag(m)
                    }
                }
                .accessibilityLabel("Cross tone mode")
            }
        }
    }

    private var dvSection: some View {
        Section("D-STAR") {
            LabeledContent("UR Call") {
                TextField("CQCQCQ  ", text: $channel.dvURCall)
                    .onChange(of: channel.dvURCall) { _, newValue in channel.dvURCall = String(newValue.prefix(8)) }
                    .accessibilityLabel("D-STAR UR call, up to 8 characters")
            }
            LabeledContent("RPT1 Call") {
                TextField("        ", text: $channel.dvRPT1Call)
                    .onChange(of: channel.dvRPT1Call) { _, newValue in channel.dvRPT1Call = String(newValue.prefix(8)) }
                    .accessibilityLabel("D-STAR repeater 1 call, up to 8 characters")
            }
            LabeledContent("RPT2 Call") {
                TextField("        ", text: $channel.dvRPT2Call)
                    .onChange(of: channel.dvRPT2Call) { _, newValue in channel.dvRPT2Call = String(newValue.prefix(8)) }
                    .accessibilityLabel("D-STAR repeater 2 call, up to 8 characters")
            }
            Picker("Digital Squelch", selection: $channel.digSquelch) {
                Text("None").tag(0)
                Text("Code").tag(1)
                Text("Callsign").tag(2)
            }
            .accessibilityLabel("Digital squelch mode")
        }
    }

    private var advancedSection: some View {
        Section("Advanced") {
            Toggle("Skip (lockout)", isOn: $channel.skip)
                .accessibilityLabel("Skip channel during scan")

            Picker("Group", selection: $channel.group) {
                ForEach(0..<GROUP_COUNT, id: \.self) { i in
                    Text("Group \(i)").tag(i)
                }
            }
            .accessibilityLabel("Channel group")

            clearButton
        }
    }

    private var clearButton: some View {
        Button("Clear Channel", role: .destructive) {
            showClearConfirm = true
        }
        .accessibilityLabel("Clear \(spokenName), removing all data")
    }

    // MARK: - Helpers

    private var channelTitle: String {
        let num = channel.extdNumber ?? String(format: "Channel %03d", channel.number)
        if channel.empty { return "\(num) (empty)" }
        let name = channel.name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? num : "\(num) — \(name)"
    }

    static func hertz(fromMegahertz text: String) -> UInt32? {
        guard let mhz = Double(text.trimmingCharacters(in: .whitespaces)), mhz > 0, mhz < 4_000 else { return nil }
        return UInt32((mhz * 1_000_000).rounded())
    }

    static func hertz(fromKilohertz text: String) -> UInt32? {
        guard let khz = Double(text.trimmingCharacters(in: .whitespaces)), khz >= 0, khz < 4_000_000 else { return nil }
        return UInt32((khz * 1_000).rounded())
    }

    static func megahertz(_ hertz: UInt32) -> String { String(format: "%.10g", Double(hertz) / 1_000_000) }
    static func kilohertz(_ hertz: UInt32) -> String { String(format: "%.10g", Double(hertz) / 1_000) }

    private func syncFromChannel() {
        lastFreq = channel.freq
        lastOffset = channel.offset
        freqText = Self.megahertz(channel.freq)
        offsetText = Self.kilohertz(channel.offset)
    }

    private func commitFreq() {
        if let hertz = Self.hertz(fromMegahertz: freqText) {
            channel.freq = hertz
            lastFreq = hertz
            announceToVoiceOver("Frequency set to \(freqText) megahertz")
        } else {
            freqText = Self.megahertz(lastFreq)
            announceToVoiceOver("Invalid frequency. Restored to \(freqText) megahertz")
        }
    }

    private func commitOffset() {
        if let hertz = Self.hertz(fromKilohertz: offsetText) {
            channel.offset = hertz
            lastOffset = hertz
            announceToVoiceOver("Offset set to \(offsetText) kilohertz")
        } else {
            offsetText = Self.kilohertz(lastOffset)
            announceToVoiceOver("Invalid offset. Restored to \(offsetText) kilohertz")
        }
    }

    private func stepLabel(_ step: Double) -> String {
        step == Double(Int(step)) ? "\(Int(step)) kHz" : "\(step) kHz"
    }

    private func toneLabel(_ hz: Double) -> String {
        String(format: "%.1f Hz", hz)
    }

    private func announceToVoiceOver(_ message: String) {
        guard let app = NSApp, let window = app.keyWindow ?? app.mainWindow else { return }
        NSAccessibility.post(
            element: window,
            notification: .announcementRequested,
            userInfo: [
                NSAccessibility.NotificationUserInfoKey.announcement: message,
                NSAccessibility.NotificationUserInfoKey.priority: NSAccessibilityPriorityLevel.high
            ]
        )
    }
}
