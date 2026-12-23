// HotspotView.swift — Read the D-STAR hotspot list and copy it to a TM-D750

import SwiftUI

struct HotspotView: View {
    @EnvironmentObject var store: RadioStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a radio and read its hotspots. To copy them to a TM-D750, choose the TM-D750, then Add to TM-D750. Hotspots already on it are kept. To edit one, use Menu 230 on the radio.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Picker("Radio", selection: $store.portPath) {
                    ForEach(store.availablePorts, id: \.self) { port in
                        Text(THD75BluetoothLink.displayName(forPortPath: port)).tag(port)
                    }
                }
                .frame(maxWidth: 340)
                Button("Read Hotspots") { Task { await store.readHotspots() } }
                    .accessibilityHint("Reads the hotspot list from the chosen radio")
                Button("Add to TM-D750") { Task { await store.addHotspotsToD750() } }
                    .disabled(store.hotspots.isEmpty)
                    .accessibilityHint("Saves a backup, then adds the hotspots shown to the TM-D750")
            }
            .disabled(store.isBusy || store.portPath.isEmpty)

            if let source = store.hotspotSource {
                Text(store.hotspots.isEmpty
                     ? "The \(source.displayName) has no hotspots."
                     : "\(store.hotspots.count) hotspot\(store.hotspots.count == 1 ? "" : "s") from the \(source.displayName)")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                List(Array(store.hotspots.enumerated()), id: \.offset) { _, hotspot in
                    HotspotRow(hotspot: hotspot)
                }
                .accessibilityLabel("Hotspots")
            } else {
                Text("No hotspots read yet.")
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(20)
    }
}

private struct HotspotRow: View {
    let hotspot: Hotspot

    private var megahertz: String { String(format: "%.4f", Double(hotspot.frequency) / 1_000_000) }
    private var name: String { hotspot.name.isEmpty ? "No name" : hotspot.name }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(hotspot.subName.isEmpty ? name : "\(name), \(hotspot.subName)")
            Text("\(megahertz) MHz, RPT1 \(hotspot.rpt1), RPT2 \(hotspot.rpt2)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, hotspot.subName, "\(megahertz) megahertz",
                             "RPT1 \(hotspot.rpt1)", "RPT2 \(hotspot.rpt2)"]
            .filter { !$0.isEmpty }.joined(separator: ", "))
    }
}
