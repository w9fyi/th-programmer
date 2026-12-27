// ContentView.swift — Root window: tab navigation + global toolbar

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: RadioStore

    enum Tab: Int, CaseIterable {
        case memories, callChannels, scanEdges, weather, drRepeaters, hotspots, reflector

        var title: String {
            switch self {
            case .memories:     return "Memories"
            case .callChannels: return "Call Channels"
            case .scanEdges:    return "Scan Edges"
            case .weather:      return "Weather"
            case .drRepeaters:  return "DR Repeaters"
            case .hotspots:     return "Hotspots"
            case .reflector:    return "Reflector"
            }
        }

        var icon: String {
            switch self {
            case .memories:     return "memorychip"
            case .callChannels: return "phone.fill"
            case .scanEdges:    return "waveform.path.ecg"
            case .weather:      return "cloud.rain.fill"
            case .drRepeaters:  return "dot.radiowaves.up.forward"
            case .hotspots:     return "wifi"
            case .reflector:    return "antenna.radiowaves.left.and.right"
            }
        }
    }

    @EnvironmentObject var reflectorStore: ReflectorStore
    @EnvironmentObject var reflectorDirectory: ReflectorDirectory
    @State private var selectedTab: Tab = .memories

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                TabView(selection: $selectedTab) {
                    ChannelListView()
                        .tabItem { Label("Memories", systemImage: Tab.memories.icon) }
                        .tag(Tab.memories)

                    HandheldOnly(feature: "Call channels") { CallChannelView() }
                        .tabItem { Label("Call Channels", systemImage: Tab.callChannels.icon) }
                        .tag(Tab.callChannels)

                    HandheldOnly(feature: "Scan edges") { ScanEdgeView() }
                        .tabItem { Label("Scan Edges", systemImage: Tab.scanEdges.icon) }
                        .tag(Tab.scanEdges)

                    HandheldOnly(feature: "Weather channels") { WeatherChannelView() }
                        .tabItem { Label("Weather", systemImage: Tab.weather.icon) }
                        .tag(Tab.weather)

                    DRRepeaterView()
                        .tabItem { Label("DR Repeaters", systemImage: Tab.drRepeaters.icon) }
                        .tag(Tab.drRepeaters)

                    HotspotView()
                        .tabItem { Label("Hotspots", systemImage: Tab.hotspots.icon) }
                        .tag(Tab.hotspots)

                    ReflectorView()
                        .tabItem { Label("Reflector", systemImage: Tab.reflector.icon) }
                        .tag(Tab.reflector)
                }
                .navigationTitle("\(store.memoryMap?.radioName ?? "TH-D75") — \(selectedTab.title)")
                .toolbar { globalToolbar }
            }

            if let detected = store.detectedRadio {
                Divider()
                detectionBanner(detected)
            }

            Divider()
            statusBar
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .alert("Error", isPresented: errorPresented, actions: {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        }, message: {
            Text(store.errorMessage ?? "")
        })
        .confirmationDialog(
            store.fileHasTMD750Settings ? "Replace the TM-D750’s channels and settings with this file?"
                : "Replace the TM-D750’s channels with this file?",
            isPresented: $store.confirmingFileUpload,
            titleVisibility: .visible
        ) {
            if store.fileHasTMD750Settings {
                Button("Replace Channels and Settings", role: .destructive) {
                    Task { await store.uploadToRadio(confirmed: true) }
                }
            }
            Button(store.fileHasTMD750Settings ? "Replace Channels Only" : "Replace Channels", role: .destructive) {
                Task { await store.uploadToRadio(confirmed: true, includeSettings: false) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Channels that are on the radio but not in the file will be cleared. A backup is saved first.")
        }
        .sheet(isPresented: $store.showingRepeaterBook) {
            RepeaterBookView()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.showingLiveControl) {
            LiveControlSheet()
                .environmentObject(store)
        }
        // Here rather than on the Reflector tab, so the menu works from any tab.
        .sheet(isPresented: $reflectorStore.showConnect) {
            ConnectReflectorSheet().environmentObject(reflectorStore)
        }
        .sheet(isPresented: Binding(get: { reflectorStore.radioChoices != nil },
                                    set: { if !$0 { reflectorStore.chooseRadio(nil) } })) {
            ChooseRadioSheet(choices: reflectorStore.radioChoices, note: "The radio must be in Terminal Mode.",
                             announce: reflectorStore.announceAccessibility, choose: reflectorStore.chooseRadio)
        }
        .sheet(isPresented: Binding(get: { store.radioChoices != nil },
                                    set: { if !$0, store.radioChoices != nil { store.choose(nil) } })) {
            ChooseRadioSheet(choices: store.radioChoices, note: "Used for memories, live control and Terminal Mode.",
                             announce: store.announceAccessibility) { radio in
                if let radio { reflectorStore.radioChosen(radio) }
                store.choose(radio)
            }
        }
        .sheet(isPresented: $reflectorStore.showAddFavorite) {
            AddFavoriteSheet().environmentObject(reflectorStore)
        }
        .sheet(isPresented: $reflectorStore.showDirectory) {
            ReflectorDirectorySheet(directory: reflectorDirectory).environmentObject(reflectorStore)
        }
        .frame(minWidth: 700, minHeight: 500)
    }

    // MARK: - Global toolbar

    @ToolbarContentBuilder
    private var globalToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                store.showingRepeaterBook = true
            } label: {
                Label("Find Repeaters", systemImage: "magnifyingglass.circle")
            }
            .disabled(store.memoryMap == nil || store.isBusy)
            .accessibilityLabel("Find repeaters via RepeaterBook")
            .accessibilityHint("Search and import repeaters into empty channels")
            .help("Search RepeaterBook and import repeaters")

            Divider()

            Button {
                Task { await store.downloadFromRadio() }
            } label: {
                Label("Download", systemImage: "arrow.down.circle")
            }
            .disabled(store.portPath.isEmpty || store.isBusy)
            .accessibilityLabel("Download memory from \(store.radioName)")
            .accessibilityHint("Reads all channels from the radio chosen in the Radio menu")
            .help("Download from radio")

            Button {
                Task { await store.uploadToRadio() }
            } label: {
                Label("Upload", systemImage: "arrow.up.circle")
            }
            .disabled(store.portPath.isEmpty || store.memoryMap == nil || store.isBusy)
            .accessibilityLabel("Upload memory to \(store.radioName)")
            .accessibilityHint(store.model == .tmd750
                ? "Backs up the TM-D750, then writes the channels you changed"
                : "Writes all channels to the TH-D75 via USB or Bluetooth")
            .help("Upload to radio")

            Divider()

            liveToolbarItem
        }
    }

    @ViewBuilder
    private var liveToolbarItem: some View {
        if store.liveConnected {
            Button {
                store.showingLiveControl = true
            } label: {
                Label(store.liveState?.frequencyMHz ?? "Live", systemImage: "dot.radiowaves.left.and.right")
            }
            .accessibilityLabel("Live control connected. Frequency: \(store.liveState?.frequencyMHz ?? "unknown") megahertz. Activate to open live control panel.")
            .help("Open live control panel")
        } else {
            Button {
                Task { await store.connectLive() }
            } label: {
                Label("Live", systemImage: "dot.radiowaves.left.and.right")
            }
            .disabled(store.portPath.isEmpty || store.isBusy)
            .accessibilityLabel("Connect live radio control")
            .accessibilityHint("Opens real-time CAT command session")
            .help("Connect live CAT control")
        }
    }

    // MARK: - Detection banner

    private func detectionBanner(_ detected: RadioStore.RadioDetection) -> some View {
        HStack(spacing: 10) {
            Image(systemName: detected.via == .usb ? "cable.connector" : "dot.radiowaves.left.and.right")
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("\(detected.model) detected")
                    .font(.callout.weight(.medium))
                Text(THD75BluetoothLink.displayName(forPortPath: detected.port))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Select Port") { store.selectDetectedRadio() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityLabel("Select \(detected.model) on \(THD75BluetoothLink.displayName(forPortPath: detected.port))")

            Button {
                store.dismissDetectedRadio()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Dismiss radio detection banner")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.08))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(detected.model) detected via \(detected.via == .usb ? "USB" : "Bluetooth"), port \(THD75BluetoothLink.displayName(forPortPath: detected.port))")
    }

    // MARK: - Status bar

    @ViewBuilder
    private var statusBar: some View {
        if store.isBusy, let p = store.progress {
            HStack(spacing: 8) {
                ProgressView(value: p.fraction)
                    .frame(width: 140)
                    .accessibilityLabel(p.message)
                    .accessibilityValue("\(p.current) of \(p.total) blocks")
                Text("\(p.message) — \(Int(p.fraction * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else {
            Text(store.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Status: \(store.statusMessage)")
        }
    }

    // MARK: - Helpers

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )
    }
}
