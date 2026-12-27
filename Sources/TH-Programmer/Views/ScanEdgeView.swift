// ScanEdgeView.swift — 50 scan edge pairs (Lower00–Lower49 / Upper00–Upper49)
// Each pair defines a frequency range for Program Scan.

import SwiftUI

struct ScanEdgeView: View {
    @EnvironmentObject var store: RadioStore
    @State private var editTarget: Int? = nil   // individual channel number being edited

    var body: some View {
        Group {
            if store.memoryMap == nil {
                noImagePlaceholder
            } else if let map = store.memoryMap, map.model == .tmd750, !TMD750.hasSpecialChannels(map.raw) {
                Text("This image was saved without the scan channels. Download from the TM-D750 again to edit them.")
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(40)
            } else {
                List {
                    Section("Priority Channel") { singleRow(1100, name: "Priority channel") }
                    if store.model == .tmd750 {
                        Section("APRS Channel") { singleRow(TMD750.aprsChannel, name: "APRS channel") }
                    }
                    Section("Program Scan Ranges") {
                        ForEach(0..<50, id: \.self) { pair in
                            ScanEdgePairRow(
                                pairIndex: pair,
                                lower: store.memoryMap!.channel(number: 1000 + pair * 2),
                                upper: store.memoryMap!.channel(number: 1001 + pair * 2),
                                isModified: store.modifiedChannels.contains(1000 + pair * 2)
                                         || store.modifiedChannels.contains(1001 + pair * 2),
                                onEditLower: { editTarget = 1000 + pair * 2 },
                                onEditUpper: { editTarget = 1001 + pair * 2 }
                            )
                        }
                    }
                }
                .listStyle(.inset)
                .accessibilityLabel("Scan channels")
            }
        }
        .sheet(item: Binding(
            get: { editTarget.map { IdentifiableInt(id: $0) } },
            set: { editTarget = $0?.id }
        )) { target in
            ChannelEditSheet(channelNumber: target.id)
                .environmentObject(store)
        }
    }

    private func singleRow(_ number: Int, name: String) -> some View {
        let channel = store.memoryMap!.channel(number: number)
        let frequency = channel.empty ? "empty" : String(format: "%.4f megahertz", Double(channel.freq) / 1_000_000.0)
        let isModified = store.modifiedChannels.contains(number)
        return Button { editTarget = number } label: {
            HStack {
                Text(channel.empty ? "Empty" : String(format: "%.4f MHz", Double(channel.freq) / 1_000_000.0))
                    .font(.body.monospacedDigit())
                if !channel.empty, !channel.name.isEmpty { Text(channel.name).foregroundStyle(.secondary) }
                if isModified { Image(systemName: "pencil.circle.fill").foregroundStyle(.orange) }
            }
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("\(name), \(frequency)\(channel.name.isEmpty || channel.empty ? "" : ", \(channel.name)")\(isModified ? ", modified" : "")")
        .accessibilityHint("Opens the channel for editing")
    }

    // MARK: - Empty state

    private var noImagePlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No memory image loaded")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("Download from your radio or open a .d74, .d75 or .d750ch file.")
                .font(.callout)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

// MARK: - Pair row

private struct ScanEdgePairRow: View {
    let pairIndex: Int
    let lower: ChannelMemory
    let upper: ChannelMemory
    let isModified: Bool
    let onEditLower: () -> Void
    let onEditUpper: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Pair label
            Text(String(format: "%02d", pairIndex))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .trailing)
                .accessibilityHidden(true)

            // Lower frequency
            edgeCell(channel: lower, label: "Lower", onEdit: onEditLower)

            Image(systemName: "arrow.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)

            // Upper frequency
            edgeCell(channel: upper, label: "Upper", onEdit: onEditUpper)

            if isReversed {
                Text("The lower limit must be below the upper limit.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if isModified {
                Image(systemName: "pencil.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Range \(pairIndex)\(isModified ? ", modified" : "")")
    }

    /// The radio needs the lower limit to be the lower frequency.
    private var isReversed: Bool { !lower.empty && !upper.empty && lower.freq >= upper.freq }

    @ViewBuilder
    private func edgeCell(channel: ChannelMemory, label: String, onEdit: @escaping () -> Void) -> some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if channel.empty {
                    Text("—")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tertiary)
                } else {
                    Text(freqLabel(channel))
                        .font(.caption.monospacedDigit())
                }
            }
        }
        .buttonStyle(.borderless)
        .frame(minWidth: 90, alignment: .leading)
        .accessibilityLabel("Range \(pairIndex), \(label.lowercased()) limit, "
            + (channel.empty ? "empty" : String(format: "%.4f megahertz", Double(channel.freq) / 1_000_000.0)))
        .accessibilityHint("Opens the limit for editing")
    }

    private func freqLabel(_ ch: ChannelMemory) -> String {
        String(format: "%.4f MHz", Double(ch.freq) / 1_000_000.0)
    }
}

// MARK: - Helpers

private struct IdentifiableInt: Identifiable { let id: Int }
