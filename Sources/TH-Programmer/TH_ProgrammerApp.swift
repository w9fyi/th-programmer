// TH_ProgrammerApp.swift — @main entry point

import SwiftUI
import AppKit

@main
struct TH_ProgrammerApp: App {

    // ReflectorStore shares RadioStore's BluetoothManager so only one manager
    // handles RFCOMM — prevents two instances fighting over channel 2.
    @StateObject private var store: RadioStore
    @StateObject private var reflectorStore: ReflectorStore
    @StateObject private var reflectorDirectory = ReflectorDirectory()
    @StateObject private var aprsStore = APRSStore()

    init() {
        let radioStore = RadioStore()
        _store = StateObject(wrappedValue: radioStore)
        let reflectorStore = ReflectorStore(bluetooth: radioStore.bluetooth)
        reflectorStore.radioStore = radioStore
        _reflectorStore = StateObject(wrappedValue: reflectorStore)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(reflectorStore)
                .environmentObject(reflectorDirectory)
        }
        .commands {
            CommandGroup(replacing: .newItem) { }   // suppress File > New
            CommandGroup(after: .newItem) {
                Button("Open…") { openPanel() }
                    .keyboardShortcut("o")

                Button("Save As…") { savePanel() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(store.memoryMap == nil)
            }

            CommandMenu("Reflector") {
                Button("Connect to Reflector or Group…") { reflectorStore.showConnect = true }
                    .keyboardShortcut("k")

                Button(reflectorStore.connectedGroup.map { "Leave \($0.name)" } ?? "Disconnect from Reflector") { reflectorStore.disconnect() }
                    .keyboardShortcut("d")
                    .disabled(reflectorStore.connectionState == .disconnected)

                Button("Browse Reflectors…") { reflectorStore.showDirectory = true }
                    .keyboardShortcut("b")

                Menu("Join QuadNet Group") {
                    ForEach(QuadNetGroup.all) { group in
                        Button(group.menuTitle) { reflectorStore.join(group) }
                            .disabled(group == reflectorStore.connectedGroup)
                    }
                }

                Divider()

                Button(reflectorStore.radioReady ? "Disconnect Radio" : reflectorStore.isFindingRadio ? "Stop Looking for a Radio" : "Connect Radio") {
                    if reflectorStore.radioReady || reflectorStore.isFindingRadio {
                        reflectorStore.disconnectRadio()
                    } else {
                        reflectorStore.connectRadio()
                    }
                }
                .keyboardShortcut("k", modifiers: [.command, .option])
                .disabled(reflectorStore.gatewayMode != .terminalMode)

                Divider()

                Button("Add Favorite…") { reflectorStore.showAddFavorite = true }
                    .keyboardShortcut("f")

                ForEach(Array(reflectorStore.favoritesManager.favorites.enumerated()), id: \.element.id) { index, favorite in
                    Button(favorite.menuTitle) { reflectorStore.link(to: favorite.target) }
                        .keyboardShortcut(index < 9 ? KeyboardShortcut(KeyEquivalent(Character("\(index + 1)"))) : nil)
                }
            }

            CommandMenu("Radio") {
                Button(store.selectedRadio.map { "Choose Radio (Now \($0.name), \($0.connection))…" } ?? "Choose Radio…") {
                    store.chooseRadio()
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(store.isBusy || store.liveConnected)

                Divider()

                APRSMessagesCommand()
                TMD750WiFiCommand()

                Divider()

                Button("Download from \(store.radioName)") {
                    Task { await store.downloadFromRadio() }
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(store.portPath.isEmpty || store.isBusy)

                Button("Upload to \(store.radioName)") {
                    Task { await store.uploadToRadio() }
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])
                .disabled(store.portPath.isEmpty || store.memoryMap == nil || store.isBusy)

                Button("Copy Channels from TH-D75 File…") { copyHandheldPanel() }
                    .disabled(store.model != .tmd750 || store.isBusy)

                Button("Show TM-D750 Backups in Finder") {
                    try? FileManager.default.createDirectory(at: ChannelBackups.folder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(ChannelBackups.folder)
                }

                Divider()

                Button("Find Repeaters…") {
                    store.showingRepeaterBook = true
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(store.memoryMap == nil)

                Divider()

                Button("Next Channel") {
                    selectAdjacentChannel(direction: 1)
                }
                .keyboardShortcut(.downArrow, modifiers: .command)
                .disabled(store.memoryMap == nil)

                Button("Previous Channel") {
                    selectAdjacentChannel(direction: -1)
                }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(store.memoryMap == nil)
            }

            CommandGroup(after: .help) { ReportProblemCommand() }
        }

        Window("APRS Messages", id: APRSMessagesCommand.windowID) {
            APRSMessagesView(portPath: store.portPath, radioInUse: store.isBusy || store.liveConnected)
                .environmentObject(aprsStore)
                .frame(minWidth: 620, minHeight: 480)
        }
        .defaultSize(width: 760, height: 600)

        Window("TM-D750 Wi-Fi", id: TMD750WiFiCommand.windowID) {
            TMD750WiFiView()
                .environmentObject(store)
                .environmentObject(aprsStore)
                .frame(minWidth: 460, minHeight: 400)
        }
        .defaultSize(width: 500, height: 440)

        Window("Report a Problem", id: ReportProblemCommand.windowID) {
            ReportProblemView()
                .environmentObject(store)
                .environmentObject(reflectorStore)
        }
        .defaultSize(width: 600, height: 680)

        Settings {
            AppSettingsView()
                .environmentObject(store)
                .environmentObject(reflectorStore)
        }
    }

    // MARK: - Open / Save panels

    private func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = []
        panel.allowsOtherFileTypes = true
        panel.message = "Open a TH-D74, TH-D75 or TM-D750 memory file"
        panel.prompt = "Open"
        if panel.runModal() == .OK, let url = panel.url {
            store.loadFile(url: url)
        }
    }

    private func copyHandheldPanel() {
        let panel = NSOpenPanel()
        panel.allowsOtherFileTypes = true
        panel.message = "Choose a TH-D74 or TH-D75 file to copy channels from"
        panel.prompt = "Copy Channels"
        if panel.runModal() == .OK, let url = panel.url {
            store.copyHandheldChannels(from: url)
        }
    }

    private func savePanel() {
        let panel = MemorySavePanel.make(for: store.memoryMap)
        if panel.runModal() == .OK, let url = panel.url {
            store.saveFile(url: url)
        }
    }

    private func selectAdjacentChannel(direction: Int) {
        let channels = store.channels.filter { !$0.empty }
        guard !channels.isEmpty else { return }
        if let current = store.selectedNumber,
           let idx = channels.firstIndex(where: { $0.number == current }) {
            let newIdx = (idx + direction + channels.count) % channels.count
            store.selectedNumber = channels[newIdx].number
        } else {
            store.selectedNumber = direction > 0 ? channels.first?.number : channels.last?.number
        }
    }
}
