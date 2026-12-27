// HandheldListsView.swift — The Lists tab: the repeaters, hotspots and callsigns
// of a TH-D75 or TM-D750, and a TH-D75's FM stations

import SwiftUI

struct HandheldListsView: View {
    enum Kind: String, CaseIterable, Identifiable {
        case repeaters = "Repeaters", hotspots = "Hotspots", callsigns = "Callsigns", stations = "FM Stations"
        var id: Self { self }
    }

    @State private var kind = Kind.repeaters

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("List", selection: $kind) {
                ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 460)

            switch kind {
            case .repeaters: RepeaterListView()
            case .hotspots: HotspotView()
            case .callsigns: CallsignListView()
            case .stations: FMStationsView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(20)
    }
}

// MARK: - Shared pieces

/// Reads a list from the radio and writes it back. Asks before a read would
/// drop edits that were not written yet.
private struct RadioListButtons: View {
    @EnvironmentObject var store: RadioStore
    let what: String
    /// The radio the list came from.
    var source: RadioModel = .handheld
    let hasChanges: Bool
    let read: () async -> Void
    let write: () async -> Void
    @State private var confirming = false

    var body: some View {
        HStack {
            Button("Read \(what)") { if hasChanges { confirming = true } else { Task { await read() } } }
                .accessibilityHint("Reads the list from the radio chosen in the Radio menu")
            Button("Write to \(source == .handheld ? "TH-D75" : source.displayName)") { Task { await write() } }
                .disabled(!hasChanges)
                .accessibilityHint("Saves a backup, then writes your changes to the radio and checks them")
            if hasChanges { Text("Changes not written yet").foregroundStyle(.secondary) }
        }
        .disabled(store.isBusy || store.portPath.isEmpty)
        .confirmationDialog("Read the list again and lose your changes?", isPresented: $confirming) {
            Button("Read Again", role: .destructive) { Task { await read() } }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// One line of a list. Return, a double-click or the VoiceOver action edits it.
struct ListRow: View {
    let title: String
    let detail: String
    let label: String
    let edit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .padding(.vertical, 3)
        .onTapGesture(count: 2, perform: edit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAction(named: "Edit", edit)
    }
}

/// A sheet with fields, Cancel and Save. An entry that can't be saved keeps
/// the sheet open and says why.
struct EditSheet<Fields: View>: View {
    @EnvironmentObject var store: RadioStore
    @Environment(\.dismiss) private var dismiss
    let title: String
    let save: () throws -> Void
    @ViewBuilder let fields: Fields
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Form { fields }.formStyle(.grouped)
            if let problem { Text(problem).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    do {
                        try save()
                        dismiss()
                    } catch {
                        problem = error.localizedDescription
                        store.announceAccessibility(error.localizedDescription)
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
    }
}

// MARK: - Repeaters

private struct RepeaterListView: View {
    @EnvironmentObject var store: RadioStore
    @State private var search = ""
    @State private var selection: Int?
    @State private var editing: ListedRepeater?
    @State private var removing: ListedRepeater?

    private var shown: [ListedRepeater] {
        (store.repeaterList?.repeaters ?? []).filter { search.isEmpty || $0.matches(search) }
    }
    private func repeater(_ slot: Int?) -> ListedRepeater? { store.repeaterList?.repeaters.first { $0.slot == slot } }
    private func edit(_ slot: Int?) { editing = repeater(slot) }

    /// A new repeater starts in the group and area of the selected one.
    private func add() {
        let list = store.repeaterList, near = repeater(selection)
        editing = ListedRepeater(slot: -1, name: "", area: near?.area ?? "", rpt1: "", rpt2: "", frequency: 0, offset: 5_000_000,
                                 isPlus: true, place: near?.place ?? list?.places.first ?? RepeaterPlace(region: 0xFF, country: 0xFF, group: 0xFFFF))
    }

    var body: some View {
        Text("The D-STAR repeaters used in DR mode, Menu 210. To add or remove many at once, import a list from the microSD card with Menu 812 on the radio.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        RadioListButtons(what: "Repeaters", source: store.repeaterSource ?? store.selectedModel ?? .handheld, hasChanges: store.repeatersChanged,
                         read: { await store.readRepeaterList() }, write: { await store.writeRepeaterList() })
        if store.repeaterList != nil {
            HStack {
                TextField("Find", text: $search, prompt: Text("Name, area, callsign or frequency"))
                    .frame(maxWidth: 320)
                    .accessibilityLabel("Find a repeater by name, area, callsign or frequency")
                Text("\(shown.count) shown").foregroundStyle(.secondary)
                Button("Add…", action: add)
                    .accessibilityHint("The new repeater starts in the area of the selected one")
                Button("Edit…") { edit(selection) }.disabled(selection == nil)
                Button("Remove…") { removing = repeater(selection) }.disabled(selection == nil)
            }
            .disabled(store.isBusy)
            List(shown, selection: $selection) { repeater in
                ListRow(title: repeater.area.isEmpty ? repeater.name : "\(repeater.name), \(repeater.area)",
                        detail: "\(ListMegahertz.show(repeater.frequency)) MHz, \(repeater.rpt1)",
                        label: [repeater.name, repeater.area, "\(ListMegahertz.show(repeater.frequency)) megahertz", repeater.rpt1]
                            .filter { !$0.isEmpty }.joined(separator: ", ")) { edit(repeater.slot) }
            }
            .onKeyPress(.return) { edit(selection); return .handled }
            .accessibilityLabel("Repeaters")
            .sheet(item: $editing) { RepeaterSheet(repeater: $0).environmentObject(store) }
            .confirmationDialog("Remove \(removing.map { "\($0.name), \($0.rpt1)" } ?? "") from the repeater list?",
                                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                                presenting: removing) { entry in
                Button("Remove", role: .destructive) {
                    do { try store.updateRepeaterList { try $0.remove(slot: entry.slot) } } catch {
                        store.errorMessage = error.localizedDescription
                    }
                    selection = nil
                }
                Button("Cancel", role: .cancel) {}
            }
        } else {
            Text("No repeaters read yet.").foregroundStyle(.secondary)
            Spacer()
        }
    }
}

private struct RepeaterSheet: View {
    @EnvironmentObject var store: RadioStore
    @State var repeater: ListedRepeater
    @State private var frequency: String
    @State private var offset: String
    @State private var latitude: String
    @State private var longitude: String
    private let shownPosition: [String]
    private var isNew: Bool { repeater.slot < 0 }

    init(repeater: ListedRepeater) {
        _repeater = State(initialValue: repeater)
        _frequency = State(initialValue: repeater.slot < 0 ? "" : ListMegahertz.show(repeater.frequency))
        _offset = State(initialValue: ListMegahertz.show(repeater.offset))
        shownPosition = repeater.position.map { [String(format: "%.5f", $0.latitude), String(format: "%.5f", $0.longitude)] } ?? ["", ""]
        _latitude = State(initialValue: shownPosition[0])
        _longitude = State(initialValue: shownPosition[1])
    }

    var body: some View {
        EditSheet(title: isNew ? "Add Repeater" : "Edit Repeater", save: save) {
            if isNew {
                Picker("Group", selection: $repeater.place) {
                    ForEach(store.repeaterList?.places ?? [], id: \.self) { Text(store.placeName($0)).tag($0) }
                }
                .accessibilityHint("The country and group the radio lists the repeater in")
            }
            SettingTextField("Name", text: $repeater.name, maxLength: 16, label: "Name, up to 16 characters")
            SettingTextField("Area", text: $repeater.area, maxLength: 16, label: "Area, up to 16 characters")
            SettingTextField("RPT1", text: $repeater.rpt1, maxLength: 8, rule: .code(extra: " /"),
                             label: "RPT1, the repeater’s callsign with its module as the eighth character")
            SettingTextField("RPT2", text: $repeater.rpt2, maxLength: 8, rule: .code(extra: " /"),
                             label: "RPT2, the gateway’s callsign with G as the eighth character")
            TextField("Frequency in megahertz", text: $frequency)
            Picker("Offset direction", selection: $repeater.isPlus) {
                Text("Minus").tag(false)
                Text("Plus").tag(true)
            }
            TextField("Offset in megahertz", text: $offset)
            TextField("Latitude in degrees", text: $latitude, prompt: Text("Optional"))
                .accessibilityHint("South is below zero. " + (isNew ? "Leave both empty to use the position of another repeater in the area." : ""))
            TextField("Longitude in degrees", text: $longitude, prompt: Text("Optional"))
                .accessibilityHint("West is below zero")
        }
    }

    private func save() throws {
        guard let hertz = ListMegahertz.parse(frequency), ListedRepeater.frequencies.contains(hertz) else {
            throw HandheldListError.notValid("Enter a frequency from 28 to 1300 megahertz.")
        }
        guard let shift = ListMegahertz.parse(offset), shift <= 100_000_000 else {
            throw HandheldListError.notValid("Enter an offset from 0 to 100 megahertz.")
        }
        repeater.frequency = hertz
        repeater.offset = shift
        let typed = [latitude, longitude].map { $0.trimmingCharacters(in: .whitespaces) }
        if typed != shownPosition {
            let degrees = typed.compactMap { Double($0.replacingOccurrences(of: ",", with: ".")) }.filter(\.isFinite)
            guard degrees.count == 2 || (isNew && typed == ["", ""]) else {
                throw HandheldListError.notValid("Enter the latitude and the longitude in degrees, such as 30.27 and -97.74.")
            }
            repeater.position = degrees.count == 2 ? ListedPosition(latitude: degrees[0], longitude: degrees[1]) : nil
        }
        try store.updateRepeaterList {
            if isNew { try $0.add(repeater) } else { try $0.update(repeater) }
        }
    }
}

// MARK: - Callsigns

private struct CallsignListView: View {
    @EnvironmentObject var store: RadioStore
    @State private var search = ""
    @State private var selection: Int?
    @State private var editing: ListedCallsign?
    @State private var removing: ListedCallsign?

    var body: some View {
        let isTMD750 = store.selectedModel == .tmd750
        Text("Callsigns to call or commands to send, Menu 220. "
             + (isTMD750 ? "Read the list, edit it here, then write it to the radio."
                : "This list is part of the downloaded image: edit it here, then upload."))
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if isTMD750 {
            RadioListButtons(what: "Callsigns", source: .tmd750, hasChanges: store.callsignsChanged,
                             read: { await store.readCallsignList() }, write: { await store.writeCallsignList() })
        }
        if let list = store.callsignList {
            let shown = list.callsigns.filter { search.isEmpty || $0.matches(search) }
            HStack {
                TextField("Find", text: $search, prompt: Text("Name or callsign"))
                    .frame(maxWidth: 320)
                    .accessibilityLabel("Find by name or callsign")
                Text("\(shown.count) shown").foregroundStyle(.secondary)
                Button("Add…") { editing = ListedCallsign(slot: -1, name: "", callsign: "") }
                Button("Edit…") { editing = list.callsigns.first { $0.slot == selection } }.disabled(selection == nil)
                Button("Remove…") { removing = list.callsigns.first { $0.slot == selection } }.disabled(selection == nil)
            }
            .disabled(store.isBusy)
            List(shown, selection: $selection) { entry in
                ListRow(title: entry.name.isEmpty ? "No name" : entry.name, detail: entry.callsign,
                        label: "\(entry.name.isEmpty ? "No name" : entry.name), \(entry.callsign)") { editing = entry }
            }
            .onKeyPress(.return) { editing = list.callsigns.first { $0.slot == selection }; return .handled }
            .accessibilityLabel("Callsigns")
            .sheet(item: $editing) { CallsignSheet(entry: $0).environmentObject(store) }
            .confirmationDialog("Remove \(removing?.name ?? "") from the callsign list?",
                                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                                presenting: removing) { entry in
                Button("Remove", role: .destructive) {
                    do { try store.updateCallsignList { try $0.remove(slot: entry.slot) } } catch {
                        store.errorMessage = error.localizedDescription
                    }
                    selection = nil
                }
                Button("Cancel", role: .cancel) {}
            }
        } else {
            Text(isTMD750 ? "No callsigns read yet." : store.memoryMap == nil ? "Download from the TH-D75, or open a .d75 file."
                 : "The open image has no callsign list this app can edit. It works with TH-D75 images only.")
                .foregroundStyle(.secondary)
            Spacer()
        }
    }
}

private struct CallsignSheet: View {
    @EnvironmentObject var store: RadioStore
    @State var entry: ListedCallsign
    private var isNew: Bool { entry.slot < 0 }

    var body: some View {
        EditSheet(title: isNew ? "Add Callsign" : "Edit Callsign", save: save) {
            SettingTextField("Name", text: $entry.name, maxLength: 16, label: "Name, up to 16 characters")
            SettingTextField("Callsign", text: $entry.callsign, maxLength: 8, rule: .code(extra: " /"),
                             label: "Callsign or command, up to 8 characters. Spaces count.")
        }
    }

    private func save() throws {
        try store.updateCallsignList {
            if isNew { try $0.add(name: entry.name, callsign: entry.callsign) } else { try $0.update(entry) }
        }
    }
}

// MARK: - FM stations

private struct FMStationsView: View {
    @EnvironmentObject var store: RadioStore
    @State private var selection: Int?
    @State private var editing: FMStation?

    private func edit(_ slot: Int?) { editing = store.fmStationList?.stations.first { $0.slot == slot } }

    var body: some View {
        Text("The ten FM broadcast stations of Menu 710. The radio shows that menu only while FM radio mode, Menu 700, is on. A TM-D750 has no such list.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        RadioListButtons(what: "FM Stations", hasChanges: store.fmStationsChanged,
                         read: { await store.readFMStations() }, write: { await store.writeFMStations() })
        if let list = store.fmStationList {
            Button("Edit…") { edit(selection) }.disabled(selection == nil)
            List(list.stations, selection: $selection) { station in
                let frequency = station.frequency.map(ListMegahertz.show)
                ListRow(title: "Channel \(station.slot)\(station.name.isEmpty ? "" : ", \(station.name)")",
                        detail: frequency.map { "\($0) MHz" } ?? "Empty",
                        label: ["Channel \(station.slot)", frequency.map { "\($0) megahertz" } ?? "empty", station.name]
                            .filter { !$0.isEmpty }.joined(separator: ", ")) { edit(station.slot) }
            }
            .onKeyPress(.return) { edit(selection); return .handled }
            .accessibilityLabel("FM stations")
            .sheet(item: $editing) { FMStationSheet(station: $0).environmentObject(store) }
        } else {
            Text("No stations read yet.").foregroundStyle(.secondary)
            Spacer()
        }
    }
}

private struct FMStationSheet: View {
    @EnvironmentObject var store: RadioStore
    @State var station: FMStation
    @State private var frequency: String

    init(station: FMStation) {
        _station = State(initialValue: station)
        _frequency = State(initialValue: station.frequency.map(ListMegahertz.show) ?? "")
    }

    var body: some View {
        EditSheet(title: "FM Channel \(station.slot)", save: save) {
            TextField("Frequency in megahertz", text: $frequency)
                .accessibilityHint("76 to 108. Leave it empty to clear the channel.")
            SettingTextField("Name", text: $station.name, maxLength: 16, label: "Name, up to 16 characters")
        }
    }

    private func save() throws {
        if frequency.trimmingCharacters(in: .whitespaces).isEmpty {
            station.frequency = nil
        } else {
            guard let hertz = ListMegahertz.parse(frequency) else {
                throw HandheldListError.notValid("Enter 76 to 108 megahertz, in steps of 0.05.")
            }
            station.frequency = hertz
        }
        try store.updateFMStation(station)
    }
}
