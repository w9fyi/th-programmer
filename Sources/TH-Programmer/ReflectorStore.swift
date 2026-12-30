// ReflectorStore.swift — ViewModel for the D-STAR reflector gateway

import SwiftUI
import AppKit
import CoreAudio
import IOBluetooth

/// Manages the D-STAR reflector internet gateway — supports two modes:
/// 1. Software Codec: mbelib-neo on Mac, AVAudioEngine for audio I/O
/// 2. Terminal Mode: any radio in Terminal Mode handles codec + audio, app bridges radio ↔ network
@MainActor
final class ReflectorStore: ObservableObject {

    nonisolated deinit {}

    // MARK: - Published State

    @Published var connectionState: ReflectorConnectionState = .disconnected
    @Published var connectedReflector: ReflectorTarget?
    /// The QuadNet group joined, instead of a reflector.
    @Published private(set) var connectedGroup: QuadNetGroup?
    @Published var heardStations: [HeardStation] = []
    @Published var isPTT: Bool = false
    /// Entered once, in Settings.
    @Published var myCallsign: String = UserDefaults.standard.string(forKey: "MyCallsign") ?? "" {
        didSet {
            let clean = String(myCallsign.uppercased().filter { !$0.isWhitespace }.prefix(8))
            if clean != myCallsign { myCallsign = clean }
            UserDefaults.standard.set(clean, forKey: "MyCallsign")
        }
    }
    @Published var statusMessage: String = "Not connected"
    @Published var connectionLog: [String] = []
    @Published var rxLevel: Float = 0.0
    @Published var txLevel: Float = 0.0
    @Published var rxSlowDataText: String = ""
    @Published var rxGPSPosition: String = ""

    // TX timeout
    @Published var txTimeoutSeconds: Int = 180
    @Published var txTimeRemaining: Int = 0

    // Audio devices (software mode)
    @Published var availableInputDevices: [AudioDevice] = []
    @Published var availableOutputDevices: [AudioDevice] = []
    @Published var selectedInputDeviceID: AudioDeviceID?
    @Published var selectedOutputDeviceID: AudioDeviceID?

    // Audio source routing
    @Published var audioSourceMode: AudioSourceMode = .macDefault
    @Published var radioUSBAvailable: Bool = false
    @Published var radioBluetoothAvailable: Bool = false

    // Bluetooth — shared with RadioStore to avoid two managers fighting
    // over the same RFCOMM channel. Injected via init(bluetooth:).
    @Published var bluetoothManager: BluetoothManager
    @Published var isBluetoothScanning: Bool = false

    // Favorites
    @Published var favoritesManager = FavoritesManager()

    // UI state (sheets)
    @Published var showDirectory: Bool = false
    @Published var showAddFavorite: Bool = false
    @Published var showConnect: Bool = false

    // Gateway mode
    @Published var gatewayMode = GatewayMode(rawValue: UserDefaults.standard.string(forKey: "GatewayMode") ?? "") ?? .terminalMode {
        didSet { UserDefaults.standard.set(gatewayMode.rawValue, forKey: "GatewayMode") }
    }

    // Terminal Mode: the radio
    @Published private(set) var mmdvmState: MMDVMBridge.BridgeState = .idle
    @Published private(set) var isFindingRadio = false
    /// The radio in use, once it has answered.
    @Published private(set) var radioName: String?
    @Published private(set) var radioStatus = "No radio connected."

    /// Set while the user is being asked which radio to use.
    @Published private(set) var radioChoices: RadioChoices?
    private var radioChoice: CheckedContinuation<TerminalRadioCandidate?, Never>?

    /// The reflector used most recently, offered again when typing one.
    @Published private(set) var lastTarget: ReflectorTarget?

    /// What is connected or being connected, such as "REF030 C" or "DSTAR1".
    var linkName: String? { connectedGroup?.name ?? connectedReflector?.name }

    /// The app's one choice of radio lives here.
    weak var radioStore: RadioStore?
    /// The radio in use for Terminal Mode, once it has answered.
    private var radioInUse: TerminalRadioCandidate?

    var radioReady: Bool { mmdvmState == .ready || mmdvmState == .bridging }

    // MARK: - Internal Components

    /// App Nap prevention token — keeps the process at full priority during
    /// active gateway operation so 20ms voice frame pacing isn't disrupted.
    private var appNapActivity: NSObjectProtocol?

    private var reflectorClient: ReflectorClientProtocol?
    private let codec = AMBECodec()
    private let voiceReceiver = VoiceReceiver()
    private let slowDataDecoder = SlowDataDecoder()
    private let audioEngine = AudioEngine()
    private let deviceManager = AudioDeviceManager()
    private let hostLookup = ReflectorHostLookup.shared
    private let codecQueue = DispatchQueue(label: "com.th-programmer.reflector-codec", qos: .userInteractive)

    // MMDVM components
    private var mmdvmTransport: (any MMDVMTransport)?
    private var mmdvmBridge: MMDVMBridge?

    private var findTask: Task<Bool, Never>?
    private var linkTask: Task<Void, Never>?
    private var attempt: RadioAttempt?

    /// Why the last connection ended, if it was not the user's choice.
    private var linkProblem: String?

    private var lastHeaderTime = Date.distantPast

    // TX timeout timer
    private var txTimeoutTimer: Timer?

    /// Current stream ID for TX (nil when not transmitting).
    /// Accessed from codecQueue — not @MainActor isolated.
    private nonisolated(unsafe) var txStreamID: UInt16?
    private nonisolated(unsafe) var txFrameCounter: UInt8 = 0

    /// Mutable state accessed exclusively from codecQueue.
    /// Wrapped in a non-actor class to avoid @MainActor property hops.
    private final class CodecTxState: @unchecked Sendable {
        var frameCounter: UInt8 = 0
    }
    private let codecTxState = CodecTxState()

    /// Track the current RX stream to detect new transmissions.
    private var currentRXStreamID: UInt16?

    /// Maximum heard stations to keep in the list.
    private let maxHeardStations = 50

    // MARK: - Init

    /// Initialize with a shared BluetoothManager (from RadioStore) to avoid
    /// two managers competing for the same RFCOMM channel on the radio.
    /// `loadsHosts` is false in tests of the screens, which use no network.
    init(bluetooth: BluetoothManager? = nil, loadsHosts: Bool = true) {
        self.bluetoothManager = bluetooth ?? BluetoothManager()

        setupAudioEngine()
        refreshDevices()

        // Load cached reflector hosts from disk, then fetch fresh from network
        if loadsHosts {
            hostLookup.loadFromDisk()
            hostLookup.ensureLoaded()
        }

        deviceManager.onDevicesChanged = { [weak self] in
            Task { @MainActor in
                self?.refreshDevices()
            }
        }

        // Only start monitoring if we own the manager (no shared one provided).
        // When shared, RadioStore already handles discovery and monitoring.
        if bluetooth == nil {
            bluetoothManager.startMonitoringConnections()
            bluetoothManager.refreshPaired()
        }

        bluetoothManager.onHandheldConnected = { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.refreshDevices()
                if self.audioSourceMode == .radioBluetooth, self.radioBluetoothAvailable {
                    self.applyAudioSourceMode(.radioBluetooth)
                    self.announceAccessibility("Radio Bluetooth audio connected")
                }
            }
        }
    }

    // MARK: - Device Management

    func refreshDevices() {
        availableInputDevices = deviceManager.inputDevices()
        availableOutputDevices = deviceManager.outputDevices()

        if selectedInputDeviceID == nil {
            selectedInputDeviceID = deviceManager.defaultInputDevice()
        }
        if selectedOutputDeviceID == nil {
            selectedOutputDeviceID = deviceManager.defaultOutputDevice()
        }

        // Update radio audio availability
        let hadUSB = radioUSBAvailable
        radioUSBAvailable = deviceManager.radioUSBInputDevice() != nil
            || deviceManager.radioUSBOutputDevice() != nil
        radioBluetoothAvailable = deviceManager.radioBluetoothInputDevice() != nil
            || deviceManager.radioBluetoothOutputDevice() != nil

        // Auto-select radio devices when mode matches and device just appeared
        if audioSourceMode == .radioUSB, radioUSBAvailable, !hadUSB {
            applyAudioSourceMode(.radioUSB)
            announceAccessibility("Radio USB audio detected")
        }
    }

    func setInputDevice(_ deviceID: AudioDeviceID) {
        selectedInputDeviceID = deviceID
    }

    func setOutputDevice(_ deviceID: AudioDeviceID) {
        selectedOutputDeviceID = deviceID
        if connectionState == .connected, gatewayMode == .software {
            try? audioEngine.startPlayback(outputDeviceID: deviceID)
        }
    }

    // MARK: - Audio Source Mode

    func setAudioSourceMode(_ mode: AudioSourceMode) {
        audioSourceMode = mode
        applyAudioSourceMode(mode)
    }

    private func applyAudioSourceMode(_ mode: AudioSourceMode) {
        switch mode {
        case .macDefault:
            selectedInputDeviceID = deviceManager.defaultInputDevice()
            selectedOutputDeviceID = deviceManager.defaultOutputDevice()

        case .radioUSB:
            if let input = deviceManager.radioUSBInputDevice() {
                selectedInputDeviceID = input.id
            }
            if let output = deviceManager.radioUSBOutputDevice() {
                selectedOutputDeviceID = output.id
            }

        case .radioBluetooth:
            if let input = deviceManager.radioBluetoothInputDevice() {
                selectedInputDeviceID = input.id
            }
            if let output = deviceManager.radioBluetoothOutputDevice() {
                selectedOutputDeviceID = output.id
            }
        }

        // If connected and playing, restart with new output device
        if connectionState == .connected, gatewayMode == .software,
           let outputID = selectedOutputDeviceID {
            try? audioEngine.startPlayback(outputDeviceID: outputID)
        }
    }

    // MARK: - Favorites

    func addFavorite(_ target: ReflectorTarget, label: String) {
        let label = label.trimmingCharacters(in: .whitespaces)
        let known = favoritesManager.favorites.contains { $0.target == target }
        favoritesManager.add(target: target, label: label.isEmpty ? target.name : label)
        objectWillChange.send()   // the menu lists favorites too
        say(known ? "\(target.name) is already a favorite." : "\(target.name) added to favorites.")
    }

    func removeFavorite(id: UUID) {
        favoritesManager.remove(id: id)
        objectWillChange.send()
        announceAccessibility("Favorite removed")
    }

    // MARK: - Radio (Terminal Mode)

    /// One radio being tried. Resumed once, by whichever answer comes first.
    @MainActor private final class RadioAttempt {
        enum Outcome { case ready, notReached, noAnswer, stopped }
        private var continuation: CheckedContinuation<Outcome, Never>?
        init(_ continuation: CheckedContinuation<Outcome, Never>) { self.continuation = continuation }
        func finish(_ outcome: Outcome) {
            continuation?.resume(returning: outcome)
            continuation = nil
        }
    }

    private static let lastRadioKey = "LastTerminalRadio"

    func connectRadio() {
        Task { await findRadio() }
    }

    /// The user chose another radio: let go of the one in use, so that the two
    /// never differ. The next reflector or Connect Radio uses the new one.
    func radioChosen(_ radio: TerminalRadioCandidate) {
        guard isFindingRadio || (radioReady && !isInUse(radio)) else { return }
        let old = radioInUse?.name
        releaseRadio()
        radioStatus = old.map { "\($0) disconnected. " } ?? ""
        radioStatus += "\(radio.name) is selected."
    }

    private func isInUse(_ chosen: TerminalRadioCandidate) -> Bool {
        radioInUse.map { !TerminalRadioFinder.matching(chosen, in: [$0]).isEmpty } ?? false
    }

    /// Connect to the radio in Terminal Mode: the one chosen in the Radio menu,
    /// or if none was, whichever is there, asking if there are several. Returns true once it has answered. The radio's own settings are never changed.
    @discardableResult
    private func findRadio() async -> Bool {
        if radioReady, radioStore?.chosenRadio.map(isInUse) ?? true { return true }
        if let findTask { return await findTask.value }
        let task = Task { await searchForRadio() }
        findTask = task
        isFindingRadio = true
        let found = await task.value
        findTask = nil
        isFindingRadio = false
        return found
    }

    private func searchForRadio() async -> Bool {
        dropBridge()
        radioSay("Looking for a radio in Terminal Mode.")
        bluetoothManager.refreshPaired()

        var usb: [(port: String, answer: TerminalRadioFinder.USBAnswer)] = []
        for port in USBRadioDetector.connectedRadioPorts() {
            usb.append((port, await TerminalRadioFinder.ask(port: port)))
        }
        guard !Task.isCancelled else { return false }
        let lastUsed = UserDefaults.standard.string(forKey: Self.lastRadioKey)
        let plan = TerminalRadioFinder.plan(usb: usb, bluetooth: bluetoothManager.radios, lastUsed: lastUsed)
        DiagnosticLog.write("Finding a radio: usb=\(usb) candidates=\(plan.candidates.map(\.name)) problems=\(plan.problems)")

        var problems = plan.problems
        var candidates = plan.candidates
        if let chosen = radioStore?.chosenRadio {
            // Only the chosen one: never fall back to a radio the user did not pick.
            candidates = TerminalRadioFinder.matching(chosen, in: candidates)
            problems = candidates.isEmpty ? [TerminalRadioFinder.chosenNotFound(chosen, problems: problems)] : []
        } else if let choices = TerminalRadioFinder.choices(candidates, lastUsed: lastUsed) {
            let chosen = await ask(choices)
            guard !Task.isCancelled else { return false }
            guard let chosen else {
                radioSay("No radio chosen.")
                return false
            }
            candidates = [chosen]
            problems = []
            // The answer counts for the whole app, as if picked in the Radio menu.
            radioStore?.use(chosen)
        }
        for radio in candidates {
            radioStatus = "Trying \(radio.name)…"
            let outcome = await tryRadio(radio)
            DiagnosticLog.write("\(radio.name) at \(radio.path): \(outcome)")
            guard !Task.isCancelled else { return false }
            switch outcome {
            case .ready:
                radioName = radio.name.hasPrefix("the ") ? "Radio on USB" : radio.name
                radioInUse = radio
                UserDefaults.standard.set(radio.path, forKey: Self.lastRadioKey)
                radioSay("\(radioName!) connected.")
                return true
            case .notReached:
                problems.append(TerminalRadioFinder.notReached(radio))
            case .noAnswer:
                problems.append(TerminalRadioFinder.noAnswer(from: radio))
            case .stopped:
                return false
            }
            dropBridge()
        }
        radioSay(problems.joined(separator: " "))
        return false
    }

    /// Ask which radio to use. Nil if the user cancels.
    private func ask(_ choices: RadioChoices) async -> TerminalRadioCandidate? {
        // The box that asked for a reflector may still be closing, and a
        // window shows only one sheet at a time.
        for _ in 0..<30 where NSApp?.windows.contains(where: { $0.attachedSheet != nil }) == true {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard !Task.isCancelled else { return nil }
        radioStatus = "Choose a radio."
        return await withCheckedContinuation {
            radioChoice = $0
            radioChoices = choices
        }
    }

    /// The answer to `radioChoices`. Safe to call again once it is answered.
    func chooseRadio(_ radio: TerminalRadioCandidate?) {
        radioChoices = nil
        radioChoice?.resume(returning: radio)
        radioChoice = nil
    }

    private func tryRadio(_ radio: TerminalRadioCandidate) async -> RadioAttempt.Outcome {
        let transport: any MMDVMTransport
        let port: RadioSerialPort
        if let address = THD75BluetoothLink.address(fromPseudoPath: radio.path) {
            let rfcomm = RFCOMMTransport(address: address)
            (transport, port) = (rfcomm, rfcomm.syntheticPort)
        } else {
            transport = MMDVMSerialTransport()
            port = RadioSerialPort(path: radio.path, displayName: radio.name, transportKind: .unknown, score: 0)
        }
        let bridge = MMDVMBridge(transport: transport, probeTimeout: radio.patience)
        setUpCallbacks(bridge)
        mmdvmTransport = transport
        mmdvmBridge = bridge

        return await withCheckedContinuation { continuation in
            let attempt = RadioAttempt(continuation)
            self.attempt = attempt
            // Off the main thread: IOBluetooth needs the main run loop free
            // while a connection is being opened.
            DispatchQueue.global(qos: .userInitiated).async {
                let failure: Error?
                do { try bridge.start(port: port); failure = nil } catch { failure = error }
                Task { @MainActor in
                    if let failure {
                        DiagnosticLog.write("Opening \(radio.name) failed: \(failure.localizedDescription)")
                        attempt.finish(.notReached)
                    } else if self.mmdvmBridge !== bridge {
                        bridge.stop()   // given up on while it was opening
                    }
                }
            }
        }
    }

    private func setUpCallbacks(_ bridge: MMDVMBridge) {
        bridge.onStateChange = { [weak self, weak bridge] newState in
            DiagnosticLog.write("Bridge state: \(newState)")
            Task { @MainActor in
                guard let self, let bridge, self.mmdvmBridge === bridge else { return }
                let wasReady = self.radioReady
                self.mmdvmState = newState
                switch newState {
                case .ready:
                    self.attempt?.finish(.ready)
                case .error(let message):
                    self.attempt?.finish(.noAnswer)
                    if wasReady { self.radioLost(message) }
                case .idle, .probing, .bridging:
                    break
                }
            }
        }

        bridge.onHeaderReceived = { [weak self] callsign in
            Task { @MainActor in self?.addHeardStation(callsign: callsign) }
        }

        let decoder = slowDataDecoder
        bridge.onNetworkFrame = { [weak self] frame in
            guard let decoded = decoder.feed(frame) else { return }
            Task { @MainActor in self?.received(decoded) }
        }

        bridge.onError = { [weak self] message in
            DiagnosticLog.write("Bridge: \(message)")
            Task { @MainActor in self?.log("[radio] \(message)") }
        }

        // Link, unlink, info and echo requests made on the radio itself
        bridge.onLinkRequest = { [weak self, weak bridge] target in
            Task { @MainActor in
                guard let self, let bridge else { return }
                self.log("[radio] Link request: \(target.name)")
                if let player = bridge.announcementPlayer {
                    bridge.playAnnouncement(player.linkingAnnouncement(), callsign: self.myCallsign)
                }
                self.link(to: target)
            }
        }

        bridge.onGroupRequest = { [weak self] group in
            Task { @MainActor in
                self?.log("[radio] Group request: \(group.name)")
                self?.join(group)
            }
        }

        bridge.onNotSent = { [weak self] problem in
            Task { @MainActor in self?.say(problem) }
        }

        bridge.onUnlinkRequest = { [weak self] in
            Task { @MainActor in
                self?.log("[radio] Unlink request")
                self?.disconnect()
            }
        }

        bridge.onInfoRequest = { [weak self, weak bridge] in
            Task { @MainActor in
                guard let self, let bridge else { return }
                let target = self.connectionState == .connected ? self.connectedReflector : nil
                if let player = bridge.announcementPlayer {
                    let frames = target.map { player.linkedAnnouncement(type: $0.type.rawValue, number: $0.number, module: $0.module) }
                    bridge.playAnnouncement(frames ?? player.unlinkedAnnouncement(), callsign: self.myCallsign)
                }
                let name = self.connectionState == .connected ? self.linkName : nil
                self.announceAccessibility(name.map { "Connected to \($0)" } ?? "Not connected to a reflector")
            }
        }

        bridge.onEchoRequest = { [weak self] in
            Task { @MainActor in
                self?.log("[radio] Echo test")
                self?.announceAccessibility("Echo test")
            }
        }
    }

    /// Unlink if needed and let go of the radio. Its settings stay as they are.
    func disconnectRadio() {
        let wasReady = radioReady
        releaseRadio()
        radioSay(wasReady ? "Radio disconnected. It stays in Terminal Mode until you change that on the radio." : "Stopped looking for a radio.")
    }

    private func releaseRadio() {
        findTask?.cancel()
        linkTask?.cancel()
        disconnect()
        dropBridge()
        attempt?.finish(.stopped)
        chooseRadio(nil)
    }

    private func radioLost(_ message: String) {
        let name = radioName ?? "the radio"
        disconnect()
        dropBridge()
        radioSay("Lost the connection to \(name). Check that it is on and in Terminal Mode, then press Connect Radio.")
        DiagnosticLog.write(message)
    }

    private func dropBridge() {
        let old = mmdvmBridge
        mmdvmBridge = nil
        mmdvmTransport = nil
        old?.stop()
        mmdvmState = .idle
        radioName = nil
        radioInUse = nil
    }

    private func radioSay(_ message: String) {
        radioStatus = message
        announceAccessibility(message)
    }

    private func say(_ message: String) {
        statusMessage = message
        announceAccessibility(message)
    }

    // MARK: - Reflector Connect / Disconnect

    private func log(_ message: String) {
        connectionLog.append(message)
        if connectionLog.count > 100 { connectionLog.removeFirst(connectionLog.count - 100) }
    }

    /// Write a connection event to both the UI log and the diagnostic file.
    private func connLog(_ msg: String) {
        log(msg)
        DiagnosticLog.write("Connect: \(msg)")
    }

    /// Connect to a reflector from wherever things stand: finds the radio
    /// first if needed, and leaves the current reflector.
    func link(to target: ReflectorTarget) {
        startLink { $0.connect(to: target) }
    }

    /// Join a QuadNet group, the same way.
    func join(_ group: QuadNetGroup) {
        startLink { $0.connect(to: group) }
    }

    private func startLink(_ connect: @escaping @MainActor (ReflectorStore) -> Void) {
        linkTask?.cancel()
        linkTask = Task {
            guard !myCallsign.isEmpty else { return say("Enter your callsign in Settings first. Press Command-comma.") }
            if gatewayMode == .terminalMode, await !findRadio() {
                if !Task.isCancelled { statusMessage = "Not connected: no radio." }
                return
            }
            if connectionState != .disconnected {
                disconnect()
                for _ in 0..<30 where connectionState != .disconnected { try? await Task.sleep(for: .milliseconds(100)) }
            }
            guard !Task.isCancelled else { return }
            connect(self)
        }
    }

    private func connect(to group: QuadNetGroup) {
        guard connectionState == .disconnected else { return }
        connectionState = .connecting
        linkProblem = nil
        connectedGroup = group
        connectionLog = []

        let client = QuadNetClient(group: group)
        reflectorClient = client
        setupClientCallbacks(client)
        say("Joining \(group.name). This takes about ten seconds.")
        client.connect(hostname: IRCDDBClient.quadNetHost, module: "A", callsign: myCallsign, localModule: "B")
    }

    private func connect(to target: ReflectorTarget) {
        guard connectionState == .disconnected else { return }
        guard target.isValid else { return say(ReflectorTarget.typingHelp) }

        connectionState = .connecting
        linkProblem = nil
        lastTarget = target
        connectedReflector = target
        connectionLog = []
        favoritesManager.updateLastUsed(target: target)

        // Create the appropriate reflector client
        let client = makeReflectorClient(for: target)
        self.reflectorClient = client
        setupClientCallbacks(client)

        // Resolve hostname from official host files, fall back to generated hostname
        let reflectorName = "\(target.type.rawValue)\(String(format: "%03d", target.number))"

        // For REF targets, always authenticate with DPlus trust server first.
        // DPlus auth registers our callsign+IP with the trust system — without it,
        // reflectors silently discard our packets.
        // XRF/XLX use DExtra protocol which doesn't require DPlus auth.
        if target.type == .ref {
            // Always authenticate with the DPlus trust server before connecting.
            // The TCP auth registers our callsign+IP with the trust system.
            // Without fresh auth, the reflector may accept login but silently
            // discard voice from unregistered IPs.
            say("Connecting to \(target.name).")
            connLog("Authenticating with DPlus trust server…")

            hostLookup.authenticateDPlus(callsign: myCallsign, diagnostic: { [weak self] msg in
                Task { @MainActor in self?.connLog("[auth] \(msg)") }
            }) { [weak self] count in
                Task { @MainActor in
                    guard let self, self.reflectorClient === client else { return }   // given up meanwhile
                    self.connLog("DPlus auth returned \(count) reflector IPs")
                    if let ip = self.hostLookup.lookup(target: target),
                       ReflectorHostLookup.isIPAddress(ip) {
                        self.connLog("Resolved \(reflectorName) → \(ip)")
                        self.performConnect(client: client, target: target, hostname: ip, reflectorName: reflectorName)
                    } else if let hostname = self.hostLookup.lookup(target: target), !hostname.isEmpty {
                        self.connLog("Auth failed — falling back to hostname \(hostname)")
                        self.performConnect(client: client, target: target, hostname: hostname, reflectorName: reflectorName)
                    } else {
                        let fallback = ReflectorHostLookup.fallbackHostname(type: target.type, number: target.number)
                        self.connLog("Auth failed, no host file entry — trying fallback \(fallback)")
                        self.performConnect(client: client, target: target, hostname: fallback, reflectorName: reflectorName)
                    }
                }
            }
            return
        }

        let hostname: String
        if let resolved = hostLookup.lookup(target: target) {
            hostname = resolved
            connLog("Resolved \(reflectorName) → \(hostname)")
        } else {
            hostname = ReflectorHostLookup.fallbackHostname(type: target.type, number: target.number)
            connLog("Host file lookup miss for \(reflectorName) — using fallback \(hostname)")
        }

        performConnect(client: client, target: target, hostname: hostname, reflectorName: reflectorName)
    }

    /// Actually initiate the network connection after hostname resolution.
    private func performConnect(client: ReflectorClientProtocol, target: ReflectorTarget, hostname: String, reflectorName: String) {
        let port: UInt16
        switch target.type {
        case .ref: port = DPlusProtocol.port
        case .dcs: port = DCSProtocol.port
        case .xrf, .xlx: port = DExtraProtocol.port
        }
        connLog("Connecting to \(reflectorName) module \(target.module) via \(hostname):\(port)…")
        if target.type != .ref { say("Connecting to \(target.name).") }   // said before signing in

        client.connect(
            hostname: hostname,
            module: target.module,
            callsign: myCallsign,
            localModule: "B"
        )
    }

    func disconnect() {
        guard connectionState != .disconnected, connectionState != .disconnecting else { return }

        if gatewayMode == .terminalMode {
            mmdvmBridge?.detachReflector()
        } else {
            stopTransmit()
            codecQueue.async { [codec, voiceReceiver] in
                codec.reset()
                voiceReceiver.reset()
            }
        }
        linkProblem = nil
        guard let client = reflectorClient, client.state != .disconnected else {
            // Still signing in: nothing has been opened yet.
            return linkEnded()
        }
        connectionState = .disconnecting
        client.disconnect()
    }

    private func linkEnded() {
        let name = linkName
        connectionState = .disconnected
        // Say so on the radio too, while the bridge can still send.
        if gatewayMode == .terminalMode, let player = mmdvmBridge?.announcementPlayer {
            mmdvmBridge?.detachReflector()
            mmdvmBridge?.playAnnouncement(player.unlinkedAnnouncement(), callsign: myCallsign)
        }
        connectedReflector = nil
        connectedGroup = nil
        mmdvmBridge?.activeGroup = nil
        currentRXStreamID = nil
        reflectorClient = nil
        appNapActivity = nil   // allow App Nap again
        if gatewayMode == .software {
            audioEngine.stopPlayback()
            audioEngine.teardownCaptureEngine()
        }
        if let linkProblem {
            say("Not connected to \(name ?? "the reflector"). \(linkProblem).")
        } else {
            say("Disconnected\(name.map { " from \($0)" } ?? "").")
        }
    }

    // MARK: - PTT (Software mode only)

    func startTransmit() {
        guard gatewayMode == .software else { return }
        guard connectionState == .connected, !isPTT else { return }
        isPTT = true

        let streamID = DExtraProtocol.randomStreamID()
        txStreamID = streamID
        txFrameCounter = 0
        codecTxState.frameCounter = 0

        reflectorClient?.sendHeader(streamID: streamID, myCallsign: myCallsign, yourCallsign: "CQCQCQ  ", rpt1Callsign: "        ", rpt2Callsign: "        ")

        do {
            try audioEngine.startCapture(inputDeviceID: selectedInputDeviceID)
        } catch {
            isPTT = false
            say("Could not use the microphone: \(error.localizedDescription)")
            return
        }

        statusMessage = "Transmitting"
        announceAccessibility("Transmitting")

        // Start TX timeout timer
        txTimeRemaining = txTimeoutSeconds
        txTimeoutTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isPTT else { return }
                self.txTimeRemaining -= 1
                if self.txTimeRemaining <= 0 {
                    self.stopTransmit()
                    self.announceAccessibility("Transmit timeout")
                }
            }
        }
    }

    func stopTransmit() {
        guard isPTT else { return }
        isPTT = false

        txTimeoutTimer?.invalidate()
        txTimeoutTimer = nil
        txTimeRemaining = 0

        if let streamID = txStreamID {
            let lastFrame = DVFrame(
                streamID: streamID,
                frameCounter: txFrameCounter | 0x40,
                ambeData: DExtraProtocol.silenceAMBE,
                slowData: DExtraProtocol.fillerSlowData
            )
            reflectorClient?.sendVoiceFrame(lastFrame)
        }

        txStreamID = nil
        txFrameCounter = 0
        audioEngine.stopCapture()

        statusMessage = "Connected"
        announceAccessibility("Transmit ended")
    }

    func togglePTT() {
        if isPTT {
            stopTransmit()
        } else {
            startTransmit()
        }
    }

    // MARK: - Client Factory

    private func makeReflectorClient(for target: ReflectorTarget) -> ReflectorClientProtocol {
        switch target.type {
        case .ref:
            return DPlusClient()
        case .dcs:
            return DCSClient()
        case .xrf, .xlx:
            return DExtraClient()
        }
    }

    // MARK: - Client Callbacks

    private func setupClientCallbacks(_ client: ReflectorClientProtocol) {
        client.onStateChange = { [weak self, weak client] newState in
            Task { @MainActor in
                guard let self, let client, self.reflectorClient === client else { return }
                // The client reports each step after it happened, so a late one
                // must not undo a disconnect.
                if self.connectionState == .disconnecting, newState != .disconnected { return }
                self.connectionState = newState

                switch newState {
                case .connected:
                    self.say(self.connectedGroup.map { "Joined \($0.menuTitle)." } ?? "Connected to \(self.linkName ?? "the reflector").")

                    // Prevent App Nap from throttling voice frame pacing
                    self.appNapActivity = ProcessInfo.processInfo.beginActivity(
                        options: [.userInitiated, .latencyCritical],
                        reason: "D-STAR reflector gateway — 20ms voice frame pacing"
                    )

                    if self.gatewayMode == .terminalMode {
                        self.mmdvmBridge?.activeGroup = self.connectedGroup
                        // Set reflector identity for header RPT1/RPT2 fields
                        if let target = self.connectedReflector {
                            let name = "\(target.type.rawValue)\(String(format: "%03d", target.number))"
                            self.mmdvmBridge?.reflectorCallsign = name
                            self.mmdvmBridge?.reflectorModule = target.module
                        }
                        // Play "linked" announcement BEFORE attaching reflector
                        // so the announcement doesn't compete with incoming traffic
                        if let target = self.connectedReflector,
                           let player = self.mmdvmBridge?.announcementPlayer {
                            let frames = player.linkedAnnouncement(
                                type: target.type.rawValue,
                                number: target.number,
                                module: target.module
                            )
                            self.mmdvmBridge?.playAnnouncement(frames, callsign: self.myCallsign)
                        }
                        // Attach reflector to MMDVM bridge
                        self.mmdvmBridge?.attachReflector(client)
                    } else {
                        try? self.audioEngine.startPlayback(outputDeviceID: self.selectedOutputDeviceID)
                        // Prepare capture engine now so the TCC mic prompt happens once,
                        // not on every PTT press.
                        try? self.audioEngine.prepareCaptureEngine(inputDeviceID: self.selectedInputDeviceID)
                    }

                case .disconnected:
                    self.linkEnded()

                case .connecting, .registering, .disconnecting:
                    break
                }
            }
        }

        // Only wire codec callbacks in software mode
        if gatewayMode == .software {
            client.onVoiceFrame = { [weak self] frame in
                guard let self else { return }
                self.codecQueue.async {
                    self.audioEngine.enqueueForPlayback(self.voiceReceiver.receive(frame))

                    let decoded = self.slowDataDecoder.feed(frame)
                    Task { @MainActor in
                        self.rxLevel = self.audioEngine.rxLevel
                        if let decoded { self.received(decoded) }
                    }
                }
            }
        }
        // In MMDVM mode, onVoiceFrame is set by MMDVMBridge.attachReflector()

        client.onHeaderReceived = { [weak self] callsign in
            Task { @MainActor in
                self?.addHeardStation(callsign: callsign)
            }
        }

        client.onLog = { [weak self] message in
            DiagnosticLog.write("Reflector: \(message)")
            Task { @MainActor in self?.log(message) }
        }

        client.onError = { [weak self, weak client] message in
            DiagnosticLog.write("Reflector: \(message)")
            Task { @MainActor in
                guard let self, let client, self.reflectorClient === client else { return }
                self.linkProblem = message   // spoken when the connection ends
                self.log(message)
            }
        }
    }

    // MARK: - Audio Engine Setup

    private func setupAudioEngine() {
        // Capture the non-actor codec state object directly so the codecQueue
        // closure doesn't go through @MainActor isolation when reading/writing
        // the frame counter. A nonisolated(unsafe) property on the @MainActor
        // class was silently cached by the Swift runtime, causing the counter
        // to never increment.
        let txState = codecTxState
        audioEngine.onCapturedFrame = { [weak self] pcmSamples in
            guard let self, let streamID = self.txStreamID else { return }

            self.codecQueue.async {
                let counter = txState.frameCounter
                let ambeData = self.codec.encode(pcm: pcmSamples)

                let frame = DVFrame(
                    streamID: streamID,
                    frameCounter: counter,
                    ambeData: ambeData,
                    slowData: DExtraProtocol.fillerSlowData
                )
                self.reflectorClient?.sendVoiceFrame(frame)

                txState.frameCounter = (counter &+ 1) % DExtraProtocol.framesPerSuperframe
            }

            Task { @MainActor in
                self.txLevel = self.audioEngine.txLevel
            }
        }
    }

    // MARK: - Heard Stations

    private func addHeardStation(callsign: String) {
        let trimmed = callsign.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }

        // Reflectors repeat the header about twice a second during one over.
        let repeated = heardStations.first?.callsign == trimmed && Date().timeIntervalSince(lastHeaderTime) < 2
        lastHeaderTime = Date()
        if repeated { return }

        // New transmission
        rxSlowDataText = ""
        rxGPSPosition = ""

        let station = HeardStation(callsign: trimmed, timestamp: Date())
        heardStations.insert(station, at: 0)
        if heardStations.count > maxHeardStations {
            heardStations.removeLast()
        }

        say("\(trimmed) transmitting")
    }

    /// Text or a position from the station that is transmitting now.
    private func received(_ data: SlowDataDecoder.DecodedData) {
        if !data.textMessage.isEmpty {
            rxSlowDataText = data.textMessage
            if !heardStations.isEmpty { heardStations[0].message = data.textMessage }
        }
        if !data.gpsPosition.isEmpty { rxGPSPosition = data.gpsPosition }
    }

    // MARK: - Accessibility

    func announceAccessibility(_ message: String) {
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
