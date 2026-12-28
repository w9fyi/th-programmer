// RadioStore.swift — Main ViewModel; drives all views

import Foundation
import SwiftUI
import AppKit

@MainActor
final class RadioStore: ObservableObject {

    // MARK: - Published State

    @Published var memoryMap: MemoryMap?
    @Published var selectedNumber: Int?
    /// The radio everything uses: memories, live control, hotspots and Terminal Mode.
    @Published var portPath: String = "" {
        didSet {
            guard portPath != oldValue, portPath != automaticPort else { return }
            automaticPort = nil
            rememberChoice()
        }
    }
    @Published var availablePorts: [String] = []
    /// The Kenwood radios plugged in or paired.
    @Published private(set) var radios: [TerminalRadioCandidate] = []
    /// Set while the user is being asked which radio to use.
    @Published private(set) var radioChoices: RadioChoices?

    @Published private(set) var isBusy = false
    @Published private(set) var progress: CloneProgress?
    @Published var errorMessage: String? {
        didSet { if let errorMessage { lastError = errorMessage } }
    }
    /// Kept for a problem report after the alert is closed.
    private(set) var lastError: String?
    @Published var statusMessage: String = "No image loaded."

    // Dirty-tracking: set is numbers of channels modified since last upload
    @Published private(set) var modifiedChannels: Set<Int> = []

    /// The image as last read from or written to a TM-D750. Uploads compare
    /// against it so only edited channels are written.
    private var d750Baseline: Data?

    /// Set when an upload would replace a TM-D750's channels with a file's.
    @Published var confirmingFileUpload = false
    /// Whether the open TM-D750 image holds menu settings as well as channels.
    var fileHasTMD750Settings: Bool { memoryMap.flatMap { $0.model == .tmd750 ? TMD750Settings(image: $0.raw) : nil } != nil }

    @Published var showingRadioSettings = false
    @Published var showingRepeaterBook  = false

    // MARK: - Radio auto-detection

    struct RadioDetection: Equatable {
        let port: String
        let model: String       // "TH-D74" or "TH-D75"
        let via: Via
        enum Via { case usb, bluetooth }
    }
    @Published var detectedRadio: RadioDetection?

    // MARK: - Live CAT state
    @Published private(set) var liveConnected = false

    /// The hotspot list last read, and the kind of radio it came from.
    @Published private(set) var hotspotList: HotspotList?
    private var storedHotspotList: HotspotList?
    var hotspots: [Hotspot] { hotspotList?.hotspots ?? [] }
    var hotspotsChanged: Bool { hotspotList != storedHotspotList }
    @Published private(set) var hotspotSource: RadioModel?

    /// Lists that lie outside the image: as last read, and as edited here.
    @Published private(set) var repeaterList: RepeaterList?
    @Published private(set) var repeaterPlaceNames: RepeaterPlaceNames?
    @Published private(set) var fmStationList: FMStationList?
    /// The radio the repeaters were read from.
    @Published private(set) var repeaterSource: RadioModel?
    /// A TM-D750's callsigns. A TH-D75 has them in its image.
    @Published private(set) var tmd750CallsignList: CallsignList?
    private var storedCallsignList: CallsignList?
    var callsignsChanged: Bool { tmd750CallsignList != storedCallsignList }
    private var storedRepeaterList: RepeaterList?
    private var storedFMStationList: FMStationList?
    var repeatersChanged: Bool { repeaterList != storedRepeaterList }
    var fmStationsChanged: Bool { fmStationList != storedFMStationList }

    /// The TM-D750's saved Wi-Fi network, once read or written.
    /// Nil until they were read.
    @Published private(set) var wifiNetworks: [TMD750WiFiNetwork]?
    @Published private(set) var wifiStatus = "Nothing read or written yet."
    @Published var wifiError: String?
    @Published private(set) var liveState: LiveRadioState?
    @Published var showingLiveControl = false

    // Live-settable radio settings (fetched once on connect, updated on user change)
    @Published private(set) var afGain: UInt8 = 69
    @Published private(set) var backlight: UInt8 = 2       // LC: 0=manual,1=on,2=auto,3=DC-in
    @Published private(set) var barAntenna: UInt8 = 1      // BS: 0=external,1=internal
    @Published private(set) var powerSave: UInt8 = 0       // PS: read-only via CAT
    @Published private(set) var voxOn: Bool = false
    @Published private(set) var voxGain: UInt8 = 4         // VG: 0–9
    @Published private(set) var voxDelay: UInt8 = 1        // VD: 0–6
    @Published private(set) var dualBand: Bool = true      // DL: true=dual, false=single
    @Published private(set) var attenuatorA: Bool = false   // RA 0
    @Published private(set) var attenuatorB: Bool = false   // RA 1
    @Published private(set) var sMeterA: UInt8 = 0          // SM 0 (polled)
    @Published private(set) var sMeterB: UInt8 = 0          // SM 1 (polled)
    @Published private(set) var tuningStepA: UInt8 = 0      // SF 0 (polled)
    @Published private(set) var tuningStepB: UInt8 = 0      // SF 1 (polled)
    @Published private(set) var vfoMemModeA: UInt8 = 0      // VM 0: 0=VFO,1=MR,2=Call,3=DV
    @Published private(set) var vfoMemModeB: UInt8 = 0      // VM 1
    @Published private(set) var memoryChannelA: UInt16? = nil // MR 0 (nil if not in MR mode)
    @Published private(set) var tncMode: UInt8 = 0           // TN: 0=off, 1=APRS
    @Published private(set) var tncBand: UInt8 = 0           // TN band
    @Published private(set) var beaconMode: UInt8 = 0        // PT: 0=manual,1=PTT,2=auto,3=smart
    @Published private(set) var positionSource: UInt8 = 0    // MS: 0=GPS,1-5=stored

    // TX power per band (0=High, 1=Medium, 2=Low, 3=EL)
    @Published private(set) var txPowerA: UInt8 = 0
    @Published private(set) var txPowerB: UInt8 = 0

    // D-STAR reflector status
    @Published private(set) var reflectorStatus: String = ""

    // Display-only radio info (serial, firmware, callsign, clock, GPS)
    @Published private(set) var radioInfo: RadioInfoState?

    private var liveConnection: THD75LiveConnection?
    private var pollTask: Task<Void, Never>?

    private let usbDetector = USBRadioDetector()

    /// The port this app chose by itself. While it is still selected, the
    /// choice is made again as radios come and go; a port the user picked is
    /// left alone.
    private var automaticPort: String?

    /// The user's last choice, kept between launches. The model is kept too,
    /// since a radio can come back on another port.
    private static let chosenPortKey = "ChosenRadioPort", chosenModelKey = "ChosenRadioIsTMD750"
    private var chosenModel: RadioModel? {
        (UserDefaults.standard.object(forKey: Self.chosenModelKey) as? Bool).map { $0 ? .tmd750 : .handheld }
    }

    /// A TM-D750 leaves USB for a few seconds after every download or upload.
    /// Its port is kept in the list meanwhile, so the selection doesn't jump
    /// to another radio.
    private var restartingPort: String?
    private var restartTask: Task<Void, Never>?
    private static let restartTime: TimeInterval = 30

    let bluetooth: BluetoothManager

    // Progress milestone tracking — reset at start of each operation
    private var progressMilestone = -1

    // MARK: - Init

    /// - Parameter findsRadios: False in tests of the screens, which must not
    ///   depend on the radios near the Mac.
    init(findsRadios: Bool = true) {
        bluetooth = BluetoothManager(includesTMD750: true, usesBluetooth: findsRadios)
        guard findsRadios else { return }
        // refreshPorts() (not a bare availablePorts scan) so paired Bluetooth
        // radios contribute their rfcomm:// pseudo-ports to the initial pick.
        refreshPorts()
        if let saved = UserDefaults.standard.string(forKey: Self.chosenPortKey), availablePorts.contains(saved) {
            automaticPort = nil
            portPath = saved
        }
        startDetection()
    }

    nonisolated deinit {}

    // MARK: - Computed

    var model: RadioModel { memoryMap?.model ?? .handheld }

    var channels: [ChannelMemory] {
        guard let map = memoryMap else { return [] }
        return (0..<CHANNEL_COUNT).map { map.channel(number: $0) }
    }

    var extendedChannels: [ChannelMemory] {
        guard let map = memoryMap else { return [] }
        return (1000..<TOTAL_CHANNEL_SLOTS).compactMap { i in
            let ch = map.channel(number: i)
            return ch.extdNumber != nil ? ch : nil
        }
    }

    var groups: [ChannelGroup] {
        memoryMap?.allGroups() ?? []
    }

    var selectedChannel: Binding<ChannelMemory?> {
        Binding(
            get: { [weak self] in
                guard let self, let n = self.selectedNumber, let map = self.memoryMap else { return nil }
                return map.channel(number: n)
            },
            set: { [weak self] newValue in
                guard let self, let ch = newValue else { return }
                self.memoryMap?.setChannel(ch)
                self.modifiedChannels.insert(ch.number)
            }
        )
    }

    // MARK: - Auto-detection

    private func startDetection() {
        usbDetector.onDetected = { [weak self] radio in
            guard let self else { return }
            // Don't re-announce if we already show this port
            guard self.detectedRadio?.port != radio.port else { return }
            self.refreshPorts()
            if self.portPath == radio.port {
                self.announceAccessibility("\(radio.model) connected via USB.")
                return
            }
            self.detectedRadio = RadioDetection(port: radio.port, model: radio.model, via: .usb)
            self.announceAccessibility("\(radio.model) detected via USB. Activate the banner to select it.")
        }
        usbDetector.onAdded = { [weak self] in self?.refreshPorts() }
        usbDetector.onRemoved = { [weak self] in
            guard let self else { return }
            self.refreshPorts()
            if let detected = self.detectedRadio,
               !self.availablePorts.contains(detected.port) {
                self.detectedRadio = nil
            }
        }
        usbDetector.start()

        bluetooth.onRadioConnected = { [weak self] radio in
            guard let self, let port = radio.portPath else { return }
            guard self.detectedRadio?.port != port else { return }
            self.refreshPorts()
            if self.portPath == port {
                self.announceAccessibility("\(radio.name) connected via Bluetooth.")
                return
            }
            // USB comes first: don't suggest Bluetooth while a USB radio is in use,
            // or every restart after programming would bring the banner back.
            guard self.portPath != self.restartingPort,
                  !USBRadioDetector.connectedRadioPorts().contains(self.portPath) else { return }
            self.detectedRadio = RadioDetection(port: port, model: radio.name, via: .bluetooth)
            self.announceAccessibility("\(radio.name) detected via Bluetooth. Activate the banner to select it.")
        }
        bluetooth.startMonitoringConnections()
    }

    // MARK: - Choosing the radio

    /// The radio in use, or nil if the port is not a known radio's.
    var selectedRadio: TerminalRadioCandidate? { radios.first { $0.path == portPath } }

    /// The radio the user chose, or nil if the app picked one by itself.
    var chosenRadio: TerminalRadioCandidate? { portPath == automaticPort ? nil : selectedRadio }

    /// The kind of radio in use, or nil if it is not known.
    var selectedModel: RadioModel? { selectedRadio?.model }

    /// For "Download from …".
    var radioName: String { selectedRadio?.name ?? "Radio" }

    /// What the window title names: the radio the open memory belongs to, else
    /// the chosen radio, else the app. A radio that hasn't named itself yet is
    /// called "the radio on …", which doesn't work as a title.
    nonisolated static func titleName(memory: String?, radio: String?) -> String {
        if let memory { return memory }
        guard let radio, !radio.hasPrefix("the ") else { return "TH-Programmer" }
        return radio
    }

    /// Ask which radio to use.
    func chooseRadio() {
        guard !isBusy, !liveConnected else { return }
        refreshPorts()
        radioChoices = RadioChoices(radios, selected: portPath)
        if radioChoices == nil {
            statusMessage = "No radio found. Pair one with this Mac by Bluetooth, or connect it by USB."
            announceAccessibility(statusMessage)
        }
    }

    /// The answer to `radioChoices`; nil if the user cancels.
    func choose(_ radio: TerminalRadioCandidate?) {
        radioChoices = nil
        guard let radio else { return }
        use(radio)
        statusMessage = "\(radio.name) selected, \(radio.connection)."
        announceAccessibility(statusMessage)
    }

    /// Make this the user's choice, even if the app had already picked it.
    func use(_ radio: TerminalRadioCandidate) {
        automaticPort = nil
        portPath = radio.path
        rememberChoice()
        if detectedRadio?.port == radio.path { detectedRadio = nil }
    }

    private func rememberChoice() {
        guard let radio = selectedRadio, let model = radio.model else { return }
        UserDefaults.standard.set(radio.path, forKey: Self.chosenPortKey)
        UserDefaults.standard.set(model == .tmd750, forKey: Self.chosenModelKey)
    }

    /// Which kind of radio is on a port, if known.
    private func model(on port: String) -> RadioModel? {
        if port == restartingPort { return .tmd750 }
        return radios.first { $0.path == port }?.model ?? RadioModel(bluetoothName: port)
    }

    /// Select the detected port and dismiss the banner.
    func selectDetectedRadio() {
        guard let detected = detectedRadio else { return }
        portPath = detected.port
        detectedRadio = nil
        statusMessage = "\(detected.model) selected on \(THD75BluetoothLink.displayName(forPortPath: detected.port))."
        announceAccessibility("\(detected.model) selected.")
    }

    /// Dismiss the detection banner without selecting the port.
    func dismissDetectedRadio() {
        detectedRadio = nil
    }

    // MARK: - Refresh port list

    func refreshPorts() {
        bluetooth.refreshPaired()
        // The TM-D750 is offered over the direct link below. Its own serial
        // port entry stops answering after the first use.
        var ports = SerialPort.availablePorts().filter { !$0.lowercased().contains("cu.tm-d750") }
        // Unified Bluetooth stack: paired radios are reachable directly over
        // the shared RFCOMM link via an rfcomm:// pseudo-port. The link opens
        // the connection on demand, so the port is offered even before the
        // radio's ACL connection is up.
        // Connected radios come first, so they win the automatic choice.
        for radio in bluetooth.radios.filter(\.isConnected) + bluetooth.radios.filter({ !$0.isConnected })
        where !radio.addressString.isEmpty && radio.addressString != "detected-from-dev" {
            let pseudo = THD75BluetoothLink.pseudoPath(for: radio.addressString)
            if !ports.contains(pseudo) {
                ports.append(pseudo)
            }
        }
        if let restartingPort, !ports.contains(restartingPort) { ports.append(restartingPort) }
        availablePorts = ports
        radios = USBRadioDetector.connectedRadios().map { TerminalRadioCandidate(name: $0.model, path: $0.port) }
            + bluetooth.radios.compactMap { radio in
                let known = !radio.addressString.isEmpty && radio.addressString != "detected-from-dev"
                return (known ? THD75BluetoothLink.pseudoPath(for: radio.addressString) : radio.portPath)
                    .map { TerminalRadioCandidate(name: radio.name, path: $0) }
            }
        if !availablePorts.contains(portPath) || portPath == automaticPort {
            let onUSB = USBRadioDetector.connectedRadioPorts() + [restartingPort].compactMap { $0 }
            // A Bluetooth choice stays put until a radio is plugged in: radios
            // drop the link when idle, and the choice must not follow that.
            if !availablePorts.contains(portPath) || !onUSB.isEmpty {
                // The kind of radio the user chose last comes first.
                let same = availablePorts.filter { chosenModel != nil && model(on: $0) == chosenModel }
                let port = Self.preferredPort(from: same.isEmpty ? availablePorts : same, usbRadios: onUSB)
                automaticPort = port
                portPath = port
            }
        }
        // The Bluetooth virtual serial port (/dev/cu.TH-D75) conflicts with
        // the shared RFCOMM link — both want the radio's only RFCOMM channel.
        // When the direct link is available, upgrade the selection to it.
        if let direct = Self.directPort(for: portPath, among: radios) {
            if portPath == automaticPort { automaticPort = direct }
            portPath = direct
        }
    }

    /// The direct link to the same radio as a Bluetooth serial port. Never
    /// another radio's: with two paired, that would swap one for the other.
    static func directPort(for port: String, among radios: [TerminalRadioCandidate]) -> String? {
        guard SerialPort.isBluetoothPort(port), !THD75BluetoothLink.isPseudoPath(port) else { return nil }
        let name = port.lowercased()
        return (radios.first { $0.isBluetooth && name.contains($0.name.lowercased()) }
            ?? radios.first { $0.isBluetooth && $0.model == RadioModel(bluetoothName: port) })?.path
    }

    /// Pick the best default port. Prefer a radio plugged in by USB: a paired
    /// TH-D75 is always listed over Bluetooth, even when it is switched off.
    /// After that prefer the direct Bluetooth link, then a
    /// port explicitly named for the radio (the legacy Bluetooth virtual port
    /// enumerates as /dev/cu.TH-D75), since other USB CDC gadgets (audio
    /// interfaces, TNCs, hotspots) also enumerate as "usbmodem" and must not
    /// be auto-selected over the actual radio.
    static func preferredPort(from ports: [String], usbRadios: [String] = []) -> String {
        if let usb = ports.first(where: usbRadios.contains) { return usb }
        if let direct = ports.first(where: { THD75BluetoothLink.isPseudoPath($0) }) {
            return direct
        }
        if let named = ports.first(where: {
            let n = $0.lowercased()
            return n.contains("th-d75") || n.contains("th-d74") || n.contains("th-d7")
        }) {
            return named
        }
        return ports.first { $0.contains("usbmodem") } ?? ports.first ?? ""
    }

    // MARK: - TM-D750 restarts

    private func identifyRadio(on port: String) async throws -> RadioModel {
        guard port == restartingPort else { return try await RadioIdentity.detect(portPath: port) }
        progress = CloneProgress(message: "Waiting for the TM-D750 to restart…", current: 0, total: 1)
        announceAccessibility("Waiting for the TM-D750 to restart.")
        return try await RadioIdentity.detect(portPath: port, patience: Self.restartTime)
    }

    /// Run a TM-D750 session. The radio restarts afterwards, even on failure.
    private func withRestart<T>(of port: String, _ session: () async throws -> T) async throws -> T {
        restartTask?.cancel()
        restartingPort = port
        defer {
            restartTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.restartTime))
                guard !Task.isCancelled, let self else { return }
                self.restartingPort = nil
                self.refreshPorts()
            }
        }
        return try await session()
    }

    // MARK: - Bluetooth connect

    /// Connect to a paired TH-D75 over Bluetooth, wait for the virtual serial
    /// port to appear, then select it automatically.
    func connectBluetooth(_ radio: BluetoothRadio) async {
        isBusy = true
        statusMessage = "Connecting to \(radio.name) via Bluetooth…"
        errorMessage = nil

        if let path = await bluetooth.connect(radio) {
            refreshPorts()
            portPath = path
            statusMessage = "Bluetooth connected — \(THD75BluetoothLink.displayName(forPortPath: path))"
            announceAccessibility("Bluetooth connected.")
        } else {
            errorMessage = "Could not find serial port for \(radio.name). " +
                           "Make sure Bluetooth is on (Menu 930) and the radio is paired."
            statusMessage = "Bluetooth connection failed."
        }
        isBusy = false
    }

    // MARK: - Download from radio

    /// Names the radio that did not answer, so a wrong choice is easy to notice.
    private func explain(_ error: Error) -> String {
        guard case RadioIdentityError.noIdentity("") = error, let radio = selectedRadio else { return error.localizedDescription }
        return "\(radio.name) did not answer, so nothing was read or written. Check that it is on and not in Terminal Mode "
            + "or Direct Mode, or choose another radio with Shift-Command-K."
    }

    func downloadFromRadio() async {
        guard !portPath.isEmpty else {
            errorMessage = "No serial port selected."
            return
        }
        isBusy = true
        progressMilestone = -1
        progress = CloneProgress(message: "Connecting to \(radioName)…", current: 0, total: 1)
        announceAccessibility("Downloading from \(radioName).")
        errorMessage = nil
        do {
            let port = portPath   // the selection may change while this runs
            let model = try await identifyRadio(on: port)
            let onProgress: @Sendable (CloneProgress) -> Void = { [weak self] p in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.progress = p
                    let milestone = Int(p.fraction * 4)  // 0–3 → 0%, 25%, 50%, 75%
                    if milestone > self.progressMilestone && milestone > 0 {
                        self.progressMilestone = milestone
                        self.announceAccessibility("Downloading: \(milestone * 25) percent complete")
                    }
                }
            }
            let map: MemoryMap
            switch model {
            case .handheld:
                map = try await THD75Connection.asyncDownload(portPath: port, onProgress: onProgress)
            case .tmd750:
                map = try await withRestart(of: port) {
                    try await TMD750Connection.asyncDownload(portPath: port, onProgress: onProgress)
                }
            }
            memoryMap = map
            d750Baseline = model == .tmd750 ? map.raw : nil
            modifiedChannels = []
            statusMessage = "Downloaded from \(model.displayName)."
            progress = nil
            announceAccessibility(model == .tmd750
                ? "Download complete. The TM-D750 is restarting."
                : "Download complete.")
        } catch {
            errorMessage = explain(error)
            statusMessage = "Download failed."
            progress = nil
        }
        isBusy = false
    }

    // MARK: - Hotspots

    func readHotspots() async {
        await runHotspotSession("Reading hotspots failed.") { port, model, onProgress in
            let list: HotspotList
            switch model {
            case .handheld: list = try await THD75Connection.asyncReadHotspots(portPath: port, onProgress: onProgress)
            case .tmd750:
                list = try await self.withRestart(of: port) {
                    try await TMD750Connection.asyncReadHotspots(portPath: port, onProgress: onProgress)
                }
            }
            self.hotspotList = list
            self.storedHotspotList = list
            self.hotspotSource = model
            let count = list.hotspots.count
            return "\(count == 0 ? "No" : String(count)) hotspot\(count == 1 ? "" : "s") found on the \(model.displayName)."
                + (model == .tmd750 ? " The radio is restarting." : "")
        }
    }

    func updateHotspots(_ change: (inout HotspotList) throws -> Void) throws {
        guard var list = hotspotList else { return }
        try change(&list)
        hotspotList = list
    }

    /// Write the edited list back to the kind of radio it was read from.
    func writeHotspots() async {
        guard let list = hotspotList, let stored = storedHotspotList, let source = hotspotSource else { return }
        guard source != .handheld || HandheldModel(radioName: radioName) == .d75 else {
            errorMessage = "Choose the TH-D75 in the Radio menu first. The app does not write hotspots to a TH-D74."
            return
        }
        await runHotspotSession("Writing the hotspots failed.") { port, model, onProgress in
            guard model == source else { throw RadioIdentityError.wrongRadio(connected: model, expected: source) }
            switch model {
            case .handheld:
                let changed = stored.changed(in: list)
                try await THD75Connection.asyncUpdatePages(
                    portPath: port, at: HotspotList.addresses.lowerBound, from: stored.pages, to: list.pages,
                    checking: (DRModeRecord.page.lowerBound, { page in
                        if let used = changed.first(where: { DRModeRecord.uses($0, page: page) }) {
                            throw HandheldListError.hotspotInUse(used.name)
                        }
                    }),
                    backup: { _ = try ChannelBackups.save(listPages: $0, named: "hotspots") }, onProgress: onProgress)
            case .tmd750:
                try await self.withRestart(of: port) {
                    try await TMD750Connection.asyncUpdateHotspots(
                        portPath: port, from: stored, to: list,
                        backup: { _ = try ChannelBackups.save(hotspotPages: $0) }, onProgress: onProgress)
                }
            }
            self.storedHotspotList = list
            self.objectWillChange.send()
            return "The hotspots were written to the \(model == .handheld ? "TH-D75" : model.displayName) and checked."
                + (model == .tmd750 ? " The radio is restarting." : "")
        }
    }

    func addHotspotsToD750() async {
        let hotspots = hotspots
        await runHotspotSession("Adding hotspots failed.") { port, model, onProgress in
            guard model == .tmd750 else { throw RadioIdentityError.wrongRadio(connected: model, expected: .tmd750) }
            let added = try await self.withRestart(of: port) {
                try await TMD750Connection.asyncAddHotspots(
                    portPath: port, hotspots: hotspots,
                    backup: { _ = try ChannelBackups.save(hotspotPages: $0) }, onProgress: onProgress)
            }
            return (added.isEmpty
                ? "The TM-D750 already had these hotspots. Nothing was written."
                : "\(added.count) hotspot\(added.count == 1 ? "" : "s") added to the TM-D750 and checked.")
                + " The radio is restarting."
        }
    }

    // MARK: - TM-D750 Wi-Fi

    func readWiFi() async {
        await runWiFiSession { port in
            let networks = try await TMD750Connection.asyncReadWiFi(portPath: port).networks
            self.wifiNetworks = networks
            let count = networks.count
            return "The TM-D750 has \(count == 0 ? "no" : String(count)) network\(count == 1 ? "" : "s") saved. The radio is restarting."
        }
    }

    /// Returns true once the radio has stored the network.
    func writeWiFi(name: String, password: String?, security: TMD750WiFiSecurity, reconnects: Bool) async -> Bool {
        do {
            try TMD750WiFiRecord.check(name: name, password: password, security: security)
        } catch {
            wifiError = error.localizedDescription
            return false
        }
        return await runWiFiSession { port in
            self.wifiNetworks = nil   // unknown until the write is confirmed
            self.wifiNetworks = try await TMD750Connection.asyncChangeWiFi(portPath: port) {
                try $0.save(name: name, password: password, security: security, reconnects: reconnects)
            }.networks
            return "\(name) was written to the TM-D750 and checked. The radio is restarting"
                + (reconnects ? " and should join in about 30 seconds if the name and password are right." : ".")
        }
    }

    func removeWiFi(name: String) async {
        await runWiFiSession { port in
            self.wifiNetworks = nil
            self.wifiNetworks = try await TMD750Connection.asyncChangeWiFi(portPath: port) { try $0.remove(name: name) }.networks
            return "\(name) was removed from the TM-D750. The radio is restarting."
        }
    }

    // MARK: - TM-D750 clock

    /// Set the clock to this Mac's date and time (Menu 950).
    func setTMD750Clock() async {
        await runHotspotSession("Setting the clock failed.") { port, model, _ in
            guard model == .tmd750 else { throw RadioIdentityError.wrongRadio(connected: model, expected: .tmd750) }
            let (before, after) = try await TMD750Connection.asyncSetClock(portPath: port)
            return "The TM-D750’s clock was set to \(Self.clock(after)). Before, it showed \(Self.clock(before))."
        }
    }

    /// "2026-12-27 13:05" from 261227130500.
    static func clock(_ text: String) -> String {
        let parts = stride(from: 0, to: 10, by: 2).map { String(text.dropFirst($0).prefix(2)) }
        guard text.count == 12, text.allSatisfy(\.isNumber) else { return "no time" }
        return "20\(parts[0])-\(parts[1])-\(parts[2]) \(parts[3]):\(parts[4])"
    }

    @discardableResult
    private func runWiFiSession(_ body: (String) async throws -> String) async -> Bool {
        guard !portPath.isEmpty, !isBusy else { return false }
        isBusy = true
        progress = CloneProgress(message: "Talking to the TM-D750…", current: 0, total: 1)
        defer {
            progress = nil
            isBusy = false
        }
        do {
            let port = portPath
            let model = try await identifyRadio(on: port)
            guard model == .tmd750 else { throw RadioIdentityError.wrongRadio(connected: model, expected: .tmd750) }
            wifiStatus = try await withRestart(of: port) { try await body(port) }
            announceAccessibility(wifiStatus)
            return true
        } catch {
            wifiStatus = "That did not work."
            wifiError = error.localizedDescription
            return false
        }
    }

    // MARK: - TH-D75 lists

    func readRepeaterList() async {
        await runListSession("Reading the repeater list failed.") { port, model, onProgress in
            // The names of the groups lie a little beyond the repeaters.
            var pages: Data, names: Data
            switch model {
            case .handheld:
                let all = RepeaterList.addresses.lowerBound..<RepeaterPlaceNames.addresses.upperBound
                pages = try await THD75Connection.asyncReadPages(
                    portPath: port, addresses: all, message: "Reading repeaters", onProgress: onProgress)
                names = Data(pages.suffix(RepeaterPlaceNames.addresses.count))
            case .tmd750:
                pages = try await self.withRestart(of: port) {
                    try await TMD750Connection.asyncReadList(
                        portPath: port, at: [RepeaterList.addresses, RepeaterPlaceNames.addresses],
                        message: "Reading repeaters", onProgress: onProgress)
                }
                names = Data(pages.suffix(RepeaterPlaceNames.addresses.count))
            }
            pages = Data(pages.prefix(RepeaterList.addresses.count))
            let list = try RepeaterList(pages: pages)
            self.repeaterPlaceNames = RepeaterPlaceNames(pages: names)
            self.repeaterList = list
            self.storedRepeaterList = list
            self.repeaterSource = model
            return "\(list.repeaters.count) repeaters read from the \(Self.listRadio(model)).\(Self.restartNote(model))"
        }
    }

    func writeRepeaterList() async {
        guard let list = repeaterList, let stored = storedRepeaterList, let source = repeaterSource else { return }
        await runListSession("Writing the repeater list failed.") { port, model, onProgress in
            guard model == source else { throw RadioIdentityError.wrongRadio(connected: model, expected: source) }
            switch model {
            case .handheld:
                let removed = stored.removed(in: list)
                try await THD75Connection.asyncUpdatePages(
                    portPath: port, at: RepeaterList.addresses.lowerBound, from: stored.pages, to: list.pages,
                    checking: removed.isEmpty ? nil : (DRModeRecord.page.lowerBound, { page in
                        if let used = removed.first(where: {
                            DRModeRecord.uses(frequency: $0.frequency, rpt1: $0.rpt1, rpt2: $0.rpt2, page: page)
                        }) { throw HandheldListError.repeaterInUse(used.name) }
                    }),
                    backup: { _ = try ChannelBackups.save(listPages: $0, named: "repeaters") }, onProgress: onProgress)
            case .tmd750:
                try await self.withRestart(of: port) {
                    try await TMD750Connection.asyncUpdateList(
                        portPath: port, at: [RepeaterList.addresses], from: stored.pages, to: list.pages,
                        backup: { _ = try ChannelBackups.save(listPages: $0, named: "repeaters", from: "TM-D750") }, onProgress: onProgress)
                }
            }
            self.storedRepeaterList = list
            self.objectWillChange.send()
            return "The repeater list was written to the \(Self.listRadio(model)) and checked.\(Self.restartNote(model))"
        }
    }

    /// Read a TM-D750's callsign list. A TH-D75's comes with the download.
    func readCallsignList() async {
        await runTMD750ListSession("Reading the callsign list failed.") { port, onProgress in
            let pages = try await TMD750Connection.asyncReadList(
                portPath: port, at: CallsignList.tmd750Addresses, message: "Reading callsigns", onProgress: onProgress)
            let list = try CallsignList(tmd750Pages: pages)
            self.tmd750CallsignList = list
            self.storedCallsignList = list
            let count = list.callsigns.count
            return "\(count == 0 ? "No" : String(count)) callsign\(count == 1 ? "" : "s") found on the TM-D750."
        }
    }

    func writeCallsignList() async {
        guard let list = tmd750CallsignList, let stored = storedCallsignList else { return }
        await runTMD750ListSession("Writing the callsign list failed.") { port, onProgress in
            try await TMD750Connection.asyncUpdateList(
                portPath: port, at: CallsignList.tmd750Addresses, from: stored.pages, to: list.pages,
                backup: { _ = try ChannelBackups.save(listPages: $0, named: "callsigns", from: "TM-D750") }, onProgress: onProgress)
            self.storedCallsignList = list
            self.objectWillChange.send()
            return "The callsign list was written to the TM-D750 and checked."
        }
    }

    private static func listRadio(_ model: RadioModel) -> String { model == .handheld ? "TH-D75" : model.displayName }
    private static func restartNote(_ model: RadioModel) -> String { model == .tmd750 ? " The radio is restarting." : "" }

    func readFMStations() async {
        await runTHD75Session("Reading the FM stations failed.") { port, onProgress in
            let pages = try await THD75Connection.asyncReadPages(
                portPath: port, addresses: FMStationList.addresses, message: "Reading FM stations", onProgress: onProgress)
            let list = try FMStationList(pages: pages)
            self.fmStationList = list
            self.storedFMStationList = list
            let count = list.stations.filter { $0.frequency != nil }.count
            return "\(count == 0 ? "No" : String(count)) FM station\(count == 1 ? "" : "s") found on the TH-D75."
        }
    }

    func writeFMStations() async {
        guard let list = fmStationList, let stored = storedFMStationList else { return }
        await runTHD75Session("Writing the FM stations failed.") { port, onProgress in
            try await THD75Connection.asyncUpdatePages(
                portPath: port, at: FMStationList.addresses.lowerBound, from: stored.pages, to: list.pages,
                backup: { _ = try ChannelBackups.save(listPages: $0, named: "FM stations") }, onProgress: onProgress)
            self.storedFMStationList = list
            self.objectWillChange.send()
            return "The FM stations were written to the TH-D75 and checked."
        }
    }

    func updateRepeaterList(_ change: (inout RepeaterList) throws -> Void) throws {
        guard var list = repeaterList else { return }
        try change(&list)
        repeaterList = list
    }

    /// "USA, W5", or an area in it when the radio's names are not known.
    func placeName(_ place: RepeaterPlace) -> String {
        if let name = repeaterPlaceNames?.name(of: place) { return name }
        let member = repeaterList?.repeaters.first { $0.place == place }
        return "Same group as \(member.map { $0.area.isEmpty ? $0.name : $0.area } ?? "the first")"
    }
    func updateFMStation(_ station: FMStation) throws { try fmStationList?.update(station) }

    /// The callsign list shown: the one read from a TM-D750 while that radio is
    /// chosen, else that of the open image.
    var callsignList: CallsignList? {
        if selectedModel == .tmd750 { return tmd750CallsignList }
        guard let map = memoryMap, map.model == .handheld, map.handheld != .d74 else { return nil }
        return try? CallsignList(image: map.raw)
    }

    func updateCallsignList(_ change: (inout CallsignList) throws -> Void) throws {
        if selectedModel == .tmd750 {
            guard var list = tmd750CallsignList else { return }
            try change(&list)
            tmd750CallsignList = list
            return
        }
        guard let map = memoryMap, map.model == .handheld else { return }
        var list = try CallsignList(image: map.raw)
        try change(&list)
        var raw = map.raw
        list.write(to: &raw)
        map.raw = raw
        memoryMap = map
        statusMessage = "Callsign list saved to the image. Upload to send it to the TH-D75."
        announceAccessibility(statusMessage)
    }

    private func runTHD75Session(
        _ failure: String,
        _ body: (String, @escaping @Sendable (CloneProgress) -> Void) async throws -> String
    ) async {
        guard HandheldModel(radioName: radioName) == .d75 else {
            errorMessage = "Choose the TH-D75 in the Radio menu first. This list is for that radio only."
            return
        }
        await runHotspotSession(failure) { port, model, onProgress in
            guard model == .handheld else { throw RadioIdentityError.wrongRadio(connected: model, expected: .handheld) }
            return try await body(port, onProgress)
        }
    }

    private func runTMD750ListSession(
        _ failure: String,
        _ body: @escaping (String, @escaping @Sendable (CloneProgress) -> Void) async throws -> String
    ) async {
        await runHotspotSession(failure) { port, model, onProgress in
            guard model == .tmd750 else { throw RadioIdentityError.wrongRadio(connected: model, expected: .tmd750) }
            return try await self.withRestart(of: port) { try await body(port, onProgress) } + Self.restartNote(model)
        }
    }

    /// For a list both the TH-D75 and the TM-D750 have.
    private func runListSession(
        _ failure: String,
        _ body: (String, RadioModel, @escaping @Sendable (CloneProgress) -> Void) async throws -> String
    ) async {
        guard selectedModel == .tmd750 || HandheldModel(radioName: radioName) == .d75 else {
            errorMessage = "Choose the TH-D75 or the TM-D750 in the Radio menu first."
            return
        }
        await runHotspotSession(failure, body)
    }

    private func runHotspotSession(
        _ failure: String,
        _ body: (String, RadioModel, @escaping @Sendable (CloneProgress) -> Void) async throws -> String
    ) async {
        guard !portPath.isEmpty, !isBusy else { return }
        isBusy = true
        progress = CloneProgress(message: "Connecting…", current: 0, total: 1)
        errorMessage = nil
        do {
            let port = portPath   // the selection may change while this runs
            let summary = try await body(port, try await identifyRadio(on: port)) { [weak self] p in
                Task { @MainActor [weak self] in
                    if self?.isBusy == true { self?.progress = p }
                }
            }
            statusMessage = summary
            announceAccessibility(summary)
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = failure
        }
        progress = nil
        isBusy = false
    }

    // MARK: - Protocol diagnostic

    func diagnoseRadio() async {
        guard !portPath.isEmpty else {
            errorMessage = "No serial port selected."
            return
        }
        isBusy = true
        progress = CloneProgress(message: "Running diagnostic…", current: 0, total: 1)
        errorMessage = nil
        statusMessage = "Diagnostic running — see /tmp/thd75_swift.log"
        do {
            try await THD75Connection.asyncDiagnose(portPath: portPath)
            statusMessage = "Diagnostic complete — open /tmp/thd75_swift.log"
            announceAccessibility("Protocol diagnostic complete. Check log file at /tmp/thd75_swift.log")
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "Diagnostic failed: \(error.localizedDescription)"
        }
        progress = nil
        isBusy = false
    }

    // MARK: - Upload to radio

    /// - Parameter confirmed: true once the user has agreed to replace a
    ///   TM-D750's channels with those from a file.
    /// - Parameter includeSettings: false sends a TM-D750 its channels only.
    func uploadToRadio(confirmed: Bool = false, includeSettings: Bool = true) async {
        guard !portPath.isEmpty else {
            errorMessage = "No serial port selected."
            return
        }
        guard let map = memoryMap else {
            errorMessage = "No memory image loaded."
            return
        }
        isBusy = true
        progressMilestone = -1
        progress = CloneProgress(message: "Connecting to \(radioName)…", current: 0, total: 1)
        errorMessage = nil
        do {
            let port = portPath   // the selection may change while this runs
            if map.model == .tmd750, SerialPort.isBluetoothPort(port),
               THD75BluetoothLink.model(forPseudoPath: port) != .tmd750 {
                throw RadioIdentityError.otherRadioSelected
            }
            let connected = try await identifyRadio(on: port)
            guard connected == map.model else {
                throw RadioIdentityError.wrongRadio(connected: connected, expected: map.model)
            }
            if map.model == .tmd750, d750Baseline == nil, !confirmed {
                progress = nil
                isBusy = false
                confirmingFileUpload = true
                return
            }
            let onProgress: @Sendable (CloneProgress) -> Void = { [weak self] p in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if p.message == THD75Connection.reconnectingMessage, self.progress?.message != p.message {
                        self.announceAccessibility("The Bluetooth connection dropped. Reconnecting. Leave the radio on.")
                    }
                    self.progress = p
                    let milestone = Int(p.fraction * 4)
                    if milestone > self.progressMilestone && milestone > 0 {
                        self.progressMilestone = milestone
                        self.announceAccessibility("Uploading: \(milestone * 25) percent complete")
                    }
                }
            }
            var summary = "Upload complete."
            switch map.model {
            case .handheld:
                try await THD75Connection.asyncUpload(portPath: port, map: map, onProgress: onProgress)
            case .tmd750:
                let sent = map.raw   // edits made during the upload stay pending
                let written = try await withRestart(of: port) {
                    try await TMD750Connection.asyncUpload(
                        portPath: port, map: map, baseline: d750Baseline, includeSettings: includeSettings,
                        backup: { _ = try ChannelBackups.save($0) }, onProgress: onProgress)
                }
                // Channels only leaves the settings as they were: nothing here
                // says what the radio holds, so ask again before replacing them.
                d750Baseline = includeSettings || TMD750Settings(image: sent) == nil ? sent : nil
                summary = Self.summary(of: written)
                summary += " The radio is restarting."
            }
            modifiedChannels = []
            statusMessage = summary
            progress = nil
            announceAccessibility(summary)
        } catch {
            errorMessage = explain(error)
            statusMessage = "Upload failed."
            progress = nil
        }
        isBusy = false
    }

    static func summary(of upload: TMD750UploadResult) -> String {
        func count(_ number: Int, _ thing: String) -> String { "\(number) \(thing)\(number == 1 ? "" : "s")" }
        var parts: [String] = []
        if !upload.channels.isEmpty { parts.append(count(upload.channels.count, "channel")) }
        if !upload.menus.isEmpty { parts.append(count(upload.menus.count, "menu")) }
        return parts.isEmpty ? "The TM-D750 already had all of this. Nothing was written."
            : parts.joined(separator: " and ") + " written to the TM-D750 and checked."
    }

    // MARK: - File I/O

    func loadFile(url: URL) {
        do {
            let map = try MemoryMap.load(from: url)
            memoryMap = map
            d750Baseline = nil
            modifiedChannels = []
            statusMessage = "Loaded \(url.lastPathComponent)."
            announceAccessibility("File loaded.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveFile(url: URL) {
        guard let map = memoryMap else {
            errorMessage = "No memory image to save."
            return
        }
        do {
            try map.save(to: url)
            modifiedChannels = []
            statusMessage = "Saved to \(url.lastPathComponent)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Copy TH-D74/D75 channels into a TM-D750 image

    func copyHandheldChannels(from url: URL) {
        guard let map = memoryMap, map.model == .tmd750 else { return }
        do {
            let source = try MemoryMap.load(from: url)
            guard source.model == .handheld else {
                errorMessage = "\(url.lastPathComponent) is a TM-D750 file. Choose a TH-D74 or TH-D75 file."
                return
            }
            let result = map.copyChannels(fromHandheld: source)
            memoryMap = map
            modifiedChannels.formUnion(result.copied)
            var parts = ["\(result.copied.count) channel\(result.copied.count == 1 ? "" : "s") copied."]
            if result.alreadyThere > 0 { parts.append("\(result.alreadyThere) already there.") }
            if !result.slotInUse.isEmpty { parts.append("\(result.slotInUse.count) skipped because the slot is in use.") }
            if !result.unsupportedMode.isEmpty {
                parts.append("\(result.unsupportedMode.count) skipped because the TM-D750 has no sideband or CW.")
            }
            if !result.copied.isEmpty { parts.append("Upload to send them to the radio.") }
            statusMessage = parts.joined(separator: " ")
            announceAccessibility(statusMessage)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Radio Settings

    /// Commit an edited channel draft back to the memory map and mark it modified.
    func commitChannelEdit(_ channel: ChannelMemory) {
        memoryMap?.setChannel(channel)
        modifiedChannels.insert(channel.number)
        let name = channel.extdNumber ?? "Channel \(channel.number)"
        statusMessage = "\(name) updated."
        announceAccessibility("\(name) saved.")

        if liveConnected, model == .handheld, !channel.empty, !channel.isExtended {
            Task { await liveWriteChannel(channel) }
        }
    }

    func liveWriteChannel(_ channel: ChannelMemory) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncWriteLiveChannel(channel)
            statusMessage = "Channel \(channel.number) written to radio live."
            announceAccessibility("Channel \(channel.number) sent to radio.")
        } catch {
            errorMessage = "Live write failed: \(error.localizedDescription)"
        }
    }

    func applyRadioSettings(_ settings: RadioSettings) {
        guard memoryMap?.model == .handheld else { return }
        memoryMap?.setRadioSettings(settings)
        statusMessage = "Radio settings updated."
        announceAccessibility("Radio settings saved to image.")
    }

    /// Put the edited TM-D750 settings into the open image.
    func applyTMD750Settings(_ settings: TMD750Settings, since original: TMD750Settings) {
        guard let map = memoryMap, map.model == .tmd750 else { return }
        var raw = map.raw
        settings.merge(since: original, into: &raw)
        map.raw = raw
        memoryMap = map
        statusMessage = "Settings saved to the image. Upload to send them to the TM-D750."
        announceAccessibility(statusMessage)
    }

    func applyAPRSSettings(_ settings: APRSSettings) {
        guard memoryMap?.model == .handheld else { return }
        memoryMap?.setAPRSSettings(settings)
        statusMessage = "APRS settings updated."
        announceAccessibility("APRS settings saved to image.")
    }

    func applyDSTARSettings(_ settings: DSTARSettings) {
        guard memoryMap?.model == .handheld else { return }
        memoryMap?.setDSTARSettings(settings)
        statusMessage = "D-STAR settings updated."
        announceAccessibility("D-STAR settings saved to image.")
    }

    // MARK: - RepeaterBook

    func searchRepeaterBook(state: String, county: String? = nil, band: String? = nil) async throws -> [RepeaterEntry] {
        var components = URLComponents(string: "https://www.repeaterbook.com/api/export.php")!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "country", value: "United States"),
            URLQueryItem(name: "state",   value: state),
            URLQueryItem(name: "format",  value: "json"),
        ]
        if let county, !county.isEmpty { items.append(URLQueryItem(name: "county", value: county)) }
        if let band,   !band.isEmpty   { items.append(URLQueryItem(name: "band",   value: band))   }
        components.queryItems = items

        let (data, _) = try await URLSession.shared.data(from: components.url!)
        let decoded   = try JSONDecoder().decode(RepeaterBookResponse.self, from: data)
        return decoded.results ?? []
    }

    func importRepeaters(_ entries: [RepeaterEntry]) {
        guard let map = memoryMap else { return }
        var imported = 0
        for entry in entries {
            guard let slot = (0..<CHANNEL_COUNT).first(where: { map.channel(number: $0).empty }) else { break }
            var ch = ChannelMemory(number: slot)
            ch.name      = String(entry.callsign.prefix(8))
            ch.freq      = entry.rxFreqHz
            ch.offset    = entry.offsetHz
            ch.duplex    = entry.duplexMode
            ch.toneMode  = entry.channelToneMode
            ch.rtone     = entry.ctcssHz > 0 ? entry.ctcssHz : 88.5
            ch.empty     = false
            map.setChannel(ch)
            modifiedChannels.insert(slot)
            imported += 1
        }
        memoryMap = map
        statusMessage  = "Imported \(imported) repeater\(imported == 1 ? "" : "s")."
        announceAccessibility("Imported \(imported) repeaters.")
    }

    // MARK: - Live CAT

    func connectLive() async {
        guard !portPath.isEmpty else {
            errorMessage = "No serial port selected."
            return
        }
        guard !liveConnected else { return }
        statusMessage = "Connecting live…"
        errorMessage = nil
        do {
            let conn = try await THD75LiveConnection.asyncConnect(portPath: portPath)
            liveConnection = conn
            liveConnected = true
            // Forward NMEA sentences to the position parser on the main thread
            conn.nmeaHandler = { [weak self] sentence in
                guard let self else { return }
                if let pos = THD75LiveConnection.parseNMEAPosition(sentence) {
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if self.radioInfo == nil { self.radioInfo = RadioInfoState() }
                        self.radioInfo?.position = pos
                    }
                }
            }
            statusMessage = "Live connected."
            announceAccessibility("Live control connected.")
            startPolling()
            // Fetch static info and current settings in the background
            Task { await fetchRadioInfo() }
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "Live connect failed."
        }
    }

    func disconnectLive() {
        isReconnecting = false  // cancel any in-progress reconnect
        stopPolling()
        let connectionToClose = liveConnection
        liveConnection = nil
        liveConnected = false
        liveState = nil
        radioInfo = nil
        if let connectionToClose {
            Task.detached(priority: .userInitiated) {
                connectionToClose.disconnect()
            }
        }
        txPowerA = 0
        txPowerB = 0
        reflectorStatus = ""
        statusMessage = "Live disconnected."
    }

    // MARK: - Radio info + settings fetch

    func fetchRadioInfo() async {
        guard let conn = liveConnection else { return }
        do {
            async let info     = conn.asyncGetRadioInfo()
            async let settings = conn.asyncGetLiveSettings()
            let (i, s) = try await (info, settings)
            afGain      = s.afGain
            backlight   = s.backlight
            barAntenna  = s.barAntenna
            powerSave   = s.powerSave
            voxOn       = s.voxOn
            voxGain     = s.voxGain
            voxDelay    = s.voxDelay
            dualBand    = s.dualBand
            attenuatorA = s.attA
            attenuatorB = s.attB
            radioInfo = i
            // Fetch TX power for both bands
            if let pa = try? await conn.asyncGetTxPower(band: 0) { txPowerA = pa }
            if let pb = try? await conn.asyncGetTxPower(band: 1) { txPowerB = pb }
            // Fetch APRS/TNC state
            if let tn = try? await withCheckedThrowingContinuation({ (c: CheckedContinuation<(mode: UInt8, band: UInt8), Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    do { c.resume(returning: try conn.getTNCMode()) }
                    catch { c.resume(throwing: error) }
                }
            }) { tncMode = tn.mode; tncBand = tn.band }
            if let pt = try? await withCheckedThrowingContinuation({ (c: CheckedContinuation<UInt8, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    do { c.resume(returning: try conn.getBeaconMode()) }
                    catch { c.resume(throwing: error) }
                }
            }) { beaconMode = pt }
            if let ms = try? await withCheckedThrowingContinuation({ (c: CheckedContinuation<UInt8, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    do { c.resume(returning: try conn.getPositionSource()) }
                    catch { c.resume(throwing: error) }
                }
            }) { positionSource = ms }
        } catch {
            // Non-fatal — radio info is display-only
        }
    }

    // MARK: - Live setting setters

    func setLiveAFGain(_ gain: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetAFGain(gain)
            afGain = gain
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveBacklight(_ mode: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetBacklight(mode)
            backlight = mode
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveBarAntenna(_ value: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetBarAntenna(value)
            barAntenna = value
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveVOX(_ on: Bool) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetVOX(on)
            voxOn = on
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveVOXGain(_ gain: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetVOXGain(gain)
            voxGain = gain
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveVOXDelay(_ delay: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetVOXDelay(delay)
            voxDelay = delay
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveDualBand(_ dual: Bool) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetDualBand(dual)
            dualBand = dual
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveAttenuator(band: UInt8, on: Bool) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetAttenuator(band: band, on: on)
            if band == 0 { attenuatorA = on } else { attenuatorB = on }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveFilterWidth(mode: UInt8, width: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetFilterWidth(mode: mode, width: width)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveTuningStep(band: UInt8, step: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetTuningStep(band: band, step: step)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveVFOMemMode(band: UInt8, mode: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetVFOMemMode(band: band, mode: mode)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveTNCMode(mode: UInt8, band: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetTNCMode(mode: mode, band: band)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveBeaconMode(_ mode: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetBeaconMode(mode)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLivePositionSource(_ source: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetPositionSource(source)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveCallsign(_ call: String) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetCallsign(call)
            if var info = radioInfo { info.callsign = call.uppercased().prefix(8).description; radioInfo = info }
            statusMessage = "Callsign updated."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - TX Power

    func setLiveTxPower(band: UInt8, level: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetTxPower(band: band, level: level)
            if band == 0 { txPowerA = level } else { txPowerB = level }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - APRS Beacon

    func triggerAPRSBeacon() async {
        guard let conn = liveConnection else { return }
        do {
            let ok = try await conn.asyncTriggerAPRSBeacon()
            if ok {
                statusMessage = "APRS beacon sent."
                announceAccessibility("APRS beacon sent.")
            } else {
                errorMessage = "APRS beacon failed — TNC may be off."
                announceAccessibility("APRS beacon failed. TNC may be off.")
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - D-STAR Reflector

    /// Send a D-STAR UR call command via slot 6, then restore UR to CQCQCQ
    /// and the previously active slot. All three reflector operations share
    /// this pattern: write UR → select slot 6 → key up → release → restore.
    private func sendReflectorCommand(_ urCall: String, conn: THD75LiveConnection) async throws {
        // Remember the user's active slot so we can restore it afterward.
        let previousSlot = try await conn.asyncGetActiveDStarSlot()
        // Write the command UR call into scratch slot 6 and select it.
        try await conn.asyncSetDStarSlot(6, callsign: urCall)
        try await conn.asyncSetActiveDStarSlot(6)
        // Brief key-up to transmit the D-STAR header with the UR call.
        try await conn.asyncPTT(on: true)
        try await Task.sleep(nanoseconds: 500_000_000)
        try await conn.asyncPTT(on: false)
        // Restore slot 6 to CQCQCQ so normal voice traffic flows through
        // the reflector instead of re-sending the link/unlink command.
        try await conn.asyncSetDStarSlot(6, callsign: "CQCQCQ  ")
        // Restore the user's previously active slot.
        try await conn.asyncSetActiveDStarSlot(previousSlot)
    }

    /// Connect to a D-STAR reflector by writing the UR call into slot 6,
    /// selecting slot 6, briefly keying up, then restoring UR to CQCQCQ.
    func connectReflector(_ target: ReflectorTarget) async {
        guard let conn = liveConnection else { return }
        guard target.isValid else {
            errorMessage = "Invalid reflector: number must be 1–999, module A–Z."
            return
        }
        do {
            reflectorStatus = "Linking to \(target.urCallString)…"
            announceAccessibility("Linking to \(target.type.rawValue) \(target.number), module \(target.module).")
            try await sendReflectorCommand(target.urCallString, conn: conn)
            reflectorStatus = "Link request sent: \(target.urCallString)"
            announceAccessibility("Link request sent to \(target.type.rawValue) \(target.number), module \(target.module).")
        } catch {
            reflectorStatus = "Link failed."
            errorMessage = error.localizedDescription
        }
    }

    /// Disconnect from the current D-STAR reflector.
    func disconnectReflector() async {
        guard let conn = liveConnection else { return }
        do {
            reflectorStatus = "Unlinking…"
            announceAccessibility("Unlinking from reflector.")
            try await sendReflectorCommand(ReflectorTarget.unlinkCall, conn: conn)
            reflectorStatus = "Unlinked."
            announceAccessibility("Unlinked from reflector.")
        } catch {
            reflectorStatus = "Unlink failed."
            errorMessage = error.localizedDescription
        }
    }

    /// Query reflector info.
    func queryReflectorInfo() async {
        guard let conn = liveConnection else { return }
        do {
            reflectorStatus = "Querying reflector info…"
            announceAccessibility("Querying reflector info.")
            try await sendReflectorCommand(ReflectorTarget.infoCall, conn: conn)
            reflectorStatus = "Info request sent — listen for audio response."
            announceAccessibility("Reflector info request sent. Listen for the audio response.")
        } catch {
            reflectorStatus = "Info query failed."
            errorMessage = error.localizedDescription
        }
    }

    func setLiveFrequency(_ hz: Int) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSetFrequency(hz)
            liveState = try await conn.asyncGetVFOState()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func stepLiveFrequency(up: Bool) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncStepFrequency(up: up)
            liveState = try await conn.asyncGetVFOState()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setLiveMode(_ mode: UInt8) async {
        guard let conn = liveConnection else { return }
        let vfo = liveState?.vfo ?? 0
        do {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    do    { try conn.setMode(mode, vfo: vfo); cont.resume(returning: ()) }
                    catch { cont.resume(throwing: error) }
                }
            }
            liveState = try await conn.asyncGetVFOState()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func selectLiveVFO(_ vfo: UInt8) async {
        guard let conn = liveConnection else { return }
        do {
            try await conn.asyncSelectVFO(vfo)
            liveState = try await conn.asyncGetVFOState(vfo: vfo)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Live polling

    /// Consecutive poll failures before we declare the connection dead.
    private static let maxPollFailures = 3

    /// Whether a live reconnect attempt is in progress.
    private var isReconnecting = false

    private func startPolling() {
        pollTask = Task { [weak self] in
            var consecutiveFailures = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)   // 0.5 s
                guard let self, let conn = self.liveConnection else { break }

                // Non-blocking health check — catches dead BT fd immediately
                // without waiting for a blocking read to timeout.
                let healthy = await withCheckedContinuation { cont in
                    DispatchQueue.global(qos: .userInitiated).async {
                        cont.resume(returning: conn.isHealthy())
                    }
                }
                if !healthy {
                    self.handleLiveDisconnect(reason: "Serial port disconnected")
                    break
                }

                do {
                    let state = try await conn.asyncGetVFOState()
                    let smA = try await conn.asyncGetSMeter(band: 0)
                    let smB = try await conn.asyncGetSMeter(band: 1)
                    // Fetch tuning step and VFO/mem mode (lightweight reads)
                    let sfA = try? await withCheckedThrowingContinuation { (c: CheckedContinuation<UInt8, Error>) in
                        DispatchQueue.global(qos: .userInitiated).async {
                            do { c.resume(returning: try conn.getTuningStep(band: 0)) }
                            catch { c.resume(throwing: error) }
                        }
                    }
                    let vmA = try? await withCheckedThrowingContinuation { (c: CheckedContinuation<UInt8, Error>) in
                        DispatchQueue.global(qos: .userInitiated).async {
                            do { c.resume(returning: try conn.getVFOMemMode(band: 0)) }
                            catch { c.resume(throwing: error) }
                        }
                    }
                    consecutiveFailures = 0  // reset on success
                    await MainActor.run {
                        self.liveState = state
                        self.sMeterA = smA
                        self.sMeterB = smB
                        if let sf = sfA { self.tuningStepA = sf }
                        if let vm = vmA { self.vfoMemModeA = vm }
                    }
                } catch {
                    consecutiveFailures += 1
                    if consecutiveFailures >= Self.maxPollFailures {
                        self.handleLiveDisconnect(reason: error.localizedDescription)
                        break
                    }
                    // Transient failure — wait a bit longer and retry
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
        }
    }

    /// Handle a live CAT disconnect — clean up state and attempt reconnect for BT.
    private func handleLiveDisconnect(reason: String) {
        let wasBluetooth = liveConnection?.isBluetooth ?? false
        let savedPortPath = portPath

        let connectionToClose = liveConnection
        liveConnection = nil
        liveConnected = false
        liveState = nil
        if let connectionToClose {
            Task.detached(priority: .userInitiated) {
                connectionToClose.closeAfterLinkLoss()
            }
        }

        if wasBluetooth && !isReconnecting {
            statusMessage = "Bluetooth disconnected — reconnecting…"
            announceAccessibility("Bluetooth disconnected. Attempting to reconnect.")
            attemptLiveReconnect(portPath: savedPortPath, attempt: 1)
        } else {
            statusMessage = "Live connection lost: \(reason)"
            announceAccessibility("Live control disconnected.")
        }
    }

    /// Attempt to reconnect a dropped live CAT session (BT only).
    /// Exponential backoff: 2s, 4s, 8s, 16s — max 5 attempts.
    private func attemptLiveReconnect(portPath: String, attempt: Int) {
        guard attempt <= 5 else {
            isReconnecting = false
            statusMessage = "Reconnect failed after 5 attempts."
            announceAccessibility("Could not reconnect to radio.")
            return
        }
        isReconnecting = true
        let delay = min(Double(1 << attempt), 16.0)  // 2, 4, 8, 16, 16
        statusMessage = "Reconnecting (\(attempt)/5) in \(Int(delay))s…"

        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, self.isReconnecting else { return }  // user may have manually reconnected

            // Direct Bluetooth uses an rfcomm:// pseudo-port, not a /dev node.
            let portExists = THD75BluetoothLink.isPseudoPath(portPath)
                || FileManager.default.fileExists(atPath: portPath)
            guard portExists else {
                statusMessage = "Waiting for radio… (\(attempt)/5)"
                announceAccessibility("Waiting for radio to reconnect.")
                attemptLiveReconnect(portPath: portPath, attempt: attempt + 1)
                return
            }

            do {
                let conn = try await THD75LiveConnection.asyncConnect(portPath: portPath)
                liveConnection = conn
                liveConnected = true
                isReconnecting = false
                conn.nmeaHandler = { [weak self] sentence in
                    guard let self else { return }
                    if let pos = THD75LiveConnection.parseNMEAPosition(sentence) {
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            if self.radioInfo == nil { self.radioInfo = RadioInfoState() }
                            self.radioInfo?.position = pos
                        }
                    }
                }
                statusMessage = "Reconnected to radio."
                announceAccessibility("Live control reconnected.")
                startPolling()
                Task { await fetchRadioInfo() }
            } catch {
                attemptLiveReconnect(portPath: portPath, attempt: attempt + 1)
            }
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: - Helpers

    func announceAccessibility(_ message: String) { Self.announce(message) }

    /// Does nothing until the app has a window. A radio that is already
    /// connected is reported while the app is still starting, before NSApp
    /// exists.
    static func announce(_ message: String) {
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
