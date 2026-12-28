// HotspotView.swift — Read and edit the D-STAR hotspot list, and copy it to a TM-D750

import SwiftUI

struct HotspotView: View {
    @EnvironmentObject var store: RadioStore
    @State private var selection: Int?
    @State private var editing: Editing?
    @State private var removing: Int?
    @State private var confirmingRead = false

    fileprivate struct Editing: Identifiable {
        /// The place in the list, or nil for a new hotspot.
        let index: Int?
        let entry: HotspotEntry
        var id: Int { index ?? -1 }
    }

    private func edit(_ index: Int?) {
        guard let index, store.hotspots.indices.contains(index) else { return }
        editing = Editing(index: index, entry: store.hotspots[index].entry)
    }

    private func change(_ change: (inout HotspotList) throws -> Void) {
        do { try store.updateHotspots(change) } catch { store.errorMessage = error.localizedDescription }
    }

    private func move(_ index: Int?, by step: Int) {
        guard let index, store.hotspots.indices.contains(index), store.hotspots.indices.contains(index + step) else { return }
        change { try $0.move(from: index, to: index + step) }
        selection = index + step
        store.announceAccessibility("\(store.hotspots[index + step].name), now number \(index + step + 1)")
    }

    var body: some View {
        Text("The hotspots used in DR mode, Menu 230. To copy them to a TM-D750, read them, choose the TM-D750 in the Radio menu, then press Add to TM-D750. Hotspots already on it are kept.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

        HStack {
            Button("Read Hotspots") {
                if store.hotspotsChanged { confirmingRead = true } else { Task { await store.readHotspots() } }
            }
            .accessibilityHint("Reads the hotspots from the radio chosen in the Radio menu")
            Button("Add to TM-D750") { Task { await store.addHotspotsToD750() } }
                .disabled(store.hotspots.isEmpty)
                .accessibilityHint("Saves a backup, then adds the hotspots shown to the TM-D750")
        }
        .disabled(store.isBusy || store.portPath.isEmpty)
        .confirmationDialog("Read the hotspots again and lose your changes?", isPresented: $confirmingRead) {
            Button("Read Again", role: .destructive) { Task { await store.readHotspots() } }
            Button("Cancel", role: .cancel) {}
        }

        if let source = store.hotspotSource {
            list(from: source)
        } else {
            Text("No hotspots read yet.").foregroundStyle(.secondary)
            Spacer()
        }
    }

    @ViewBuilder private func list(from source: RadioModel) -> some View {
        let count = store.hotspots.count
        Text(count == 0 ? "The \(source.displayName) has no hotspots."
             : "\(count) hotspot\(count == 1 ? "" : "s") from the \(source.displayName)")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
        HStack {
            Button("Add…") { editing = Editing(index: nil, entry: HotspotEntry()) }
            Button("Edit…") { edit(selection) }.disabled(selection == nil)
            Button("Remove…") { removing = selection }.disabled(selection == nil)
            Button("Move Up") { move(selection, by: -1) }.disabled((selection ?? 0) == 0)
            Button("Move Down") { move(selection, by: 1) }.disabled((selection ?? count) >= count - 1)
            Button(source == .handheld ? "Write to TH-D75" : "Write to \(source.displayName)") { Task { await store.writeHotspots() } }
                .disabled(!store.hotspotsChanged || store.portPath.isEmpty)
                .accessibilityHint("Saves a backup, then writes your changes to the radio and checks them")
            if store.hotspotsChanged { Text("Changes not written yet").foregroundStyle(.secondary) }
        }
        .disabled(store.isBusy)
        .confirmationDialog("Remove \(removing.flatMap { store.hotspots.indices.contains($0) ? store.hotspots[$0].name : nil } ?? "this hotspot")?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            presenting: removing) { index in
            Button("Remove", role: .destructive) {
                change { try $0.remove(at: index) }
                selection = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("If the radio uses this hotspot in DR mode, choose another one there first.")
        }
        List(Array(store.hotspots.enumerated()), id: \.offset, selection: $selection) { index, hotspot in
            row(hotspot, index)
        }
        .onKeyPress(.return) { edit(selection); return .handled }
        .accessibilityLabel("Hotspots")
        .sheet(item: $editing) { HotspotSheet(editing: $0).environmentObject(store) }
    }

    private func row(_ hotspot: Hotspot, _ index: Int) -> some View {
        let name = hotspot.name.isEmpty ? "No name" : hotspot.name
        let megahertz = ListMegahertz.show(hotspot.frequency)
        return ListRow(title: hotspot.subName.isEmpty ? name : "\(name), \(hotspot.subName)",
                       detail: "\(megahertz) MHz, RPT1 \(hotspot.rpt1), RPT2 \(hotspot.rpt2)",
                       label: [name, hotspot.subName, "\(megahertz) megahertz", "RPT1 \(hotspot.rpt1)", "RPT2 \(hotspot.rpt2)"]
                           .filter { !$0.isEmpty }.joined(separator: ", ")) { edit(index) }
            .accessibilityAction(named: "Move Up") { move(index, by: -1) }
            .accessibilityAction(named: "Move Down") { move(index, by: 1) }
    }
}

private struct HotspotSheet: View {
    @EnvironmentObject var store: RadioStore
    let index: Int?
    @State private var entry: HotspotEntry
    @State private var frequency: String

    init(editing: HotspotView.Editing) {
        index = editing.index
        _entry = State(initialValue: editing.entry)
        _frequency = State(initialValue: editing.index == nil ? "" : ListMegahertz.show(editing.entry.frequency))
    }

    var body: some View {
        EditSheet(title: index == nil ? "Add Hotspot" : "Edit Hotspot", save: save) {
            SettingTextField("Name", text: $entry.name, maxLength: 16, label: "Name, up to 16 characters")
            SettingTextField("Sub Name", text: $entry.subName, maxLength: 16, label: "Sub name, such as its place, up to 16 characters")
            SettingTextField("RPT1", text: $entry.rpt1, maxLength: 8, rule: .code(extra: " /"),
                             label: "RPT1, the hotspot’s callsign, with its module, if it has one, as the eighth character")
            SettingTextField("RPT2", text: $entry.rpt2, maxLength: 8, rule: .code(extra: " /"),
                             label: "RPT2, the gateway’s callsign with G as the eighth character")
            TextField("Frequency in megahertz", text: $frequency)
        }
    }

    private func save() throws {
        guard let hertz = ListMegahertz.parse(frequency) else {
            throw HandheldListError.notValid("Enter a frequency from 108 to 524 megahertz.")
        }
        entry.frequency = hertz
        try store.updateHotspots {
            if let index { try $0.update(at: index, to: entry) } else { try $0.add(entry) }
        }
    }
}
