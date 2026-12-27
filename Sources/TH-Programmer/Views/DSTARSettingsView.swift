// DSTARSettingsView.swift — D-STAR callsign, repeater, and options settings tab

import SwiftUI
import Combine

struct DSTARSettingsView: View {
    @EnvironmentObject var store: RadioStore
    @State private var settings: DSTARSettings = DSTARSettings(from: Data())
    @State private var original: DSTARSettings = DSTARSettings(from: Data())

    var body: some View {
        VStack(spacing: 0) {
            if store.memoryMap == nil {
                noImagePlaceholder
            } else {
                ScrollView {
                    Form {
                        myStationSection
                        aBandRepeaterSection
                        bBandRepeaterSection
                        dvOptionsSection
                        dvMenuOptionsSection
                    }
                    .formStyle(.grouped)
                    .padding(.bottom, 8)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button("Revert") {
                    settings = original
                }
                .disabled(settings == original || store.memoryMap == nil)
                Button("Save") {
                    store.applyDSTARSettings(settings)
                    original = settings
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.memoryMap == nil || settings == original)
                .accessibilityLabel("Save D-STAR settings to memory image")
            }
            .padding(12)
        }
        .onAppear { loadSettings(from: store.memoryMap) }
        .onReceive(store.$memoryMap) { loadSettings(from: $0) }
    }

    // MARK: - Sections

    private var myStationSection: some View {
        Section("My Station") {
            CallField(title: "MY Callsign (8 chars)", text: $settings.myCallsign, maxLen: 8,
                      label: "My D-STAR callsign, up to 8 characters")

            CallField(title: "Callsign Suffix (4 chars)", text: $settings.myCallsignSuffix, maxLen: 4,
                      label: "Up to 4 characters sent after my callsign, such as D75")
        }
    }

    private var aBandRepeaterSection: some View {
        BandRepeaterSection(band: "A", source: settings.aBandCallSource,
                            rpt1: $settings.aBandRPT1, rpt2: $settings.aBandRPT2)
    }

    private var bBandRepeaterSection: some View {
        BandRepeaterSection(band: "B", source: settings.bBandCallSource,
                            rpt1: $settings.bBandRPT1, rpt2: $settings.bBandRPT2)
    }

    private var dvOptionsSection: some View {
        Section("DV Options") {
            SettingPicker("Auto Reply", selection: $settings.autoReply,
                          options: DSTARSettings.autoReplyOptions,
                          label: "D-STAR auto reply mode, off, on, or on with voice message")

            Toggle("Direct Reply", isOn: $settings.directReply)
                .accessibilityLabel("D-STAR direct reply, replies without going through a repeater")

            SettingPicker("Auto Reply Timing", selection: $settings.autoReplyTiming,
                          options: DSTARSettings.autoReplyTimingOptions,
                          label: "Auto reply timing, delay before sending the automatic reply")

            SettingPicker("Data TX End Timing", selection: $settings.dataTxEndTiming,
                          options: DSTARSettings.dataTxEndTimingOptions,
                          label: "Data transmit end timing, delay after last data packet before TX ends")

            Toggle("RX AFC", isOn: $settings.rxAFC)
                .accessibilityLabel("RX automatic frequency control, corrects for slight frequency offset")

            Toggle("FM Auto Detect on DV", isOn: $settings.fmAutoDetOnDV)
                .accessibilityLabel("FM auto detect on DV channel, automatically switches to FM if DV is absent")
            // Break Call (Menu 619) is a transient runtime flag — cleared on power off, not stored in file.
        }
    }

    private var dvMenuOptionsSection: some View {
        Section("Digital Squelch & Data") {
            Stepper("EMR Volume: \(settings.emrVolume)",
                    value: $settings.emrVolume, in: 1...50)
                .accessibilityLabel("EMR emergency volume level \(settings.emrVolume) of 50")
                .accessibilityValue("\(settings.emrVolume)")

            SettingPicker("Data Frame Output", selection: $settings.dataFrameOutput,
                          options: DSTARSettings.dataFrameOutputOptions,
                          label: "Data frame output filter, all frames, related to DSQ, or DATA mode only")

            SettingPicker("Digital Squelch", selection: $settings.digitalSquelchType,
                          options: DSTARSettings.digitalSquelchOptions,
                          label: "Digital squelch type, off, code squelch, or callsign squelch")

            SettingPicker("Digital Code", selection: $settings.digitalCode,
                          options: DSTARSettings.digitalCodeOptions,
                          label: "Digital squelch code, 00 to 99")
        }
    }

    // MARK: - Helpers

    @ViewBuilder

    private var noImagePlaceholder: some View {
        VStack(spacing: 10) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No memory image loaded.")
                .foregroundStyle(.secondary)
            Text("Download from radio or open a file to edit D-STAR settings.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    /// Takes the image as an argument: the store publishes a new image just
    /// before it replaces the old one, so reading the store would show the old.
    private func loadSettings(from map: MemoryMap?) {
        guard let map else { return }
        let s = map.dstarSettings()
        settings = s
        original = s
    }
}

/// RPT1 and RPT2 of one band. When the radio takes them from elsewhere, they
/// are shown but can't be edited.
struct BandRepeaterSection: View {
    let band: String
    let source: RepeaterCallSource
    @Binding var rpt1: String
    @Binding var rpt2: String

    var body: some View {
        Section("\(band) Band Repeater") {
            if let note = source.note(band: band) {
                fixedCall("RPT1", rpt1)
                fixedCall("RPT2", rpt2)
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                CallField(title: "RPT1 (8 chars)", text: $rpt1, maxLen: 8,
                          label: "\(band) band repeater 1 callsign, the access repeater")
                CallField(title: "RPT2 (8 chars)", text: $rpt2, maxLen: 8,
                          label: "\(band) band repeater 2 callsign, the gateway or linked repeater")
            }
        }
    }

    private func fixedCall(_ title: String, _ callsign: String) -> some View {
        let value = callsign.isEmpty ? "Not set" : callsign
        return LabeledContent(title, value: value)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(band) band \(title)")
            .accessibilityValue(value)
    }
}

private struct CallField: View {
    let title: String
    @Binding var text: String
    let maxLen: Int
    let label: String

    var body: some View {
        LabeledContent(title) {
            TextField(String(repeating: " ", count: maxLen), text: $text)
                .font(.system(.body, design: .monospaced))
                .frame(width: CGFloat(maxLen) * 12 + 16)
                .onChange(of: text) { _, v in
                    if v.count > maxLen { text = String(v.prefix(maxLen)) }
                }
        }
        .accessibilityLabel(label)
    }
}
