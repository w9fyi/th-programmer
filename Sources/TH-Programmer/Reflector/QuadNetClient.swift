// QuadNetClient.swift — Joins a QuadNet talk group and carries its voice

import Foundation

/// Behaves like a reflector client, so the radio bridge and the Mac microphone both work.
///
/// Joining: log in to the routing network, look up the group's server, tell the network
/// where this station is, then call the group. The server answers "Logged in" over the
/// voice path, which also proves that the group's audio can reach this Mac.
final class QuadNetClient: ReflectorClientProtocol, @unchecked Sendable {

    nonisolated deinit {}

    struct Timing: Sendable {
        var lookup: TimeInterval = 45
        /// Between leaving, in case of an earlier session, and joining.
        var beforeJoin: TimeInterval = 1.5
        /// The server answers about four seconds after it is called.
        var answer: TimeInterval = 12
        var lostStream: TimeInterval = 1
        var closing: TimeInterval = 0.8
        var tick: TimeInterval = 0.5
    }

    // MARK: - Callbacks

    var onVoiceFrame: ((DVFrame) -> Void)?
    var onHeaderReceived: ((String) -> Void)?
    var onStateChange: ((ReflectorConnectionState) -> Void)?
    var onError: ((String) -> Void)?
    var onLog: ((String) -> Void)?

    // MARK: - State

    private let lock = NSLock()
    private var lockedState = ReflectorConnectionState.disconnected
    private var lockedCallsign = ""
    private(set) var state: ReflectorConnectionState {
        get { lock.withLock { lockedState } }
        set {
            let changed = lock.withLock {
                defer { lockedState = newValue }
                return lockedState != newValue
            }
            if changed { onStateChange?(newValue) }
        }
    }

    let group: QuadNetGroup
    private let ircPort: UInt16
    private let voicePort: UInt16
    private let localPort: UInt16
    private let timing: Timing

    /// Everything below is used on this queue only.
    private let queue = DispatchQueue(label: "com.th-programmer.quadnet", qos: .userInteractive)
    private let network: IRCDDBClient
    private var route: IRCDDBRoute?
    private var socket: PosixUDPSocket?
    private var timer: DispatchSourceTimer?
    private var deadline: Date?
    private var joinAttempts = 0
    private var lastSent = Date()
    private var sendingStream: UInt16?

    private struct Incoming {
        let streamID: UInt16
        let fromServer: Bool
        var lastPacket = Date()
        var text = G2TextReader()
    }
    private var incoming: Incoming?

    init(group: QuadNetGroup, ircPort: UInt16 = IRCDDBClient.port, voicePort: UInt16 = G2Protocol.port,
         localPort: UInt16 = G2Protocol.port, timing: Timing = Timing()) {
        self.group = group
        self.ircPort = ircPort
        self.voicePort = voicePort
        self.localPort = localPort
        self.timing = timing
        network = IRCDDBClient(role: .gateway, callbackQueue: queue)
    }

    /// Read from any thread, set once by connect().
    private var callsign: String { lock.withLock { lockedCallsign } }

    private var repeaterCall: String { callsign.padding(toLength: 7, withPad: " ", startingAt: 0) + "B" }
    private var gatewayCall: String { callsign.padding(toLength: 7, withPad: " ", startingAt: 0) + "G" }

    // MARK: - Connect / Disconnect

    /// `hostname` is the routing network's server. The module arguments are not used.
    func connect(hostname: String, module: Character, callsign: String, localModule: Character) {
        guard state == .disconnected else { return }
        lock.withLock { lockedCallsign = callsign.uppercased().trimmingCharacters(in: .whitespaces) }
        state = .connecting
        queue.async { [self] in
            deadline = Date().addingTimeInterval(timing.lookup)
            network.onEvent = { [weak self] in self?.handle($0) }
            network.onLog = { [weak self] line in
                // The full list of stations is thousands of lines.
                if !line.contains(" 352 "), !line.contains(" 353 "), !line.contains("#dstar"),
                   !line.contains(" QUIT ") { self?.onLog?("QuadNet \(line)") }
            }
            startTimer()
            network.connect(callsign: self.callsign, host: hostname, port: ircPort)
        }
    }

    func disconnect() {
        queue.async { [self] in finish() }
    }

    /// Leave the group if it was called, then close everything.
    private func finish(_ problem: String? = nil) {
        guard state != .disconnected, state != .disconnecting else { return }
        if let problem { onError?(problem.hasSuffix(".") ? String(problem.dropLast()) : problem) }
        endIncoming()
        deadline = nil
        sendingStream = nil
        let joined = socket != nil
        state = .disconnecting
        if joined { call(group.leaveCallsign) }
        queue.asyncAfter(deadline: .now() + (joined ? timing.closing : 0)) { [self] in
            timer?.cancel()
            timer = nil
            socket?.close()
            socket = nil
            network.disconnect()
            state = .disconnected
        }
    }

    // MARK: - Routing network

    private func handle(_ event: IRCDDBSession.Event) {
        guard state != .disconnected, state != .disconnecting else { return }
        switch event {
        case .state(.failed(let reason)):
            finish(reason)
        case .ready:
            network.find(group.callsign)
        case .notFound:
            finish("QuadNet has no server for \(group.name) right now")
        case .located(let route):
            guard state == .connecting else { return }
            open(route)
        case .state, .update:
            break
        }
    }

    private func open(_ route: IRCDDBRoute) {
        self.route = route
        onLog?("\(group.name) is at \(route.repeater), gateway \(route.gateway), \(route.address)")

        // The usual port lets a router rule for it work. Any other also works, because
        // the group's server answers the port it was called from.
        guard let socket = makeSocket(route.address, from: localPort) ?? makeSocket(route.address, from: 0) else {
            return finish("Could not open a voice connection to \(group.name)")
        }
        self.socket = socket
        socket.startReceiving()
        state = .registering
        join()
    }

    private func makeSocket(_ address: String, from port: UInt16) -> PosixUDPSocket? {
        let socket = PosixUDPSocket(queue: queue)
        socket.onlyFromRemote = true
        socket.onReceive = { [weak self] in self?.receive($0) }
        socket.onError = { [weak self] in self?.onLog?("Voice: \($0)") }
        return socket.open(host: address, port: voicePort, localPort: port) ? socket : nil
    }

    // MARK: - Joining

    private func join() {
        joinAttempts += 1
        onLog?("Calling \(group.name), attempt \(joinAttempts)")
        deadline = Date().addingTimeInterval(timing.beforeJoin + timing.answer)
        // The group's server finds this Mac through this report.
        reportHeard(suffix: "")
        // A station still joined from before would be heard by the whole group instead
        // of being answered, so always leave first.
        call(group.leaveCallsign)
        queue.asyncAfter(deadline: .now() + timing.beforeJoin) { [weak self] in
            guard let self, self.state == .registering else { return }
            self.call(self.group.callsign)
        }
    }

    /// A short silent transmission, as if the radio had been keyed with this in TO.
    private func call(_ yourCall: String) {
        let streamID = DExtraProtocol.randomStreamID()
        sendHeader(yourCall: yourCall, suffix: "", streamID: streamID)
        let count = 10
        for index in 0..<count {
            let frame = DVFrame(streamID: streamID, frameCounter: UInt8(index) | (index == count - 1 ? 0x40 : 0),
                                ambeData: DExtraProtocol.silenceAMBE,
                                slowData: index == 0 ? G2Protocol.syncSlowData : DExtraProtocol.fillerSlowData)
            queue.asyncAfter(deadline: .now() + 0.02 * Double(index + 1)) { [weak self] in
                self?.send(G2Protocol.build(frame))
            }
        }
    }

    private func reportHeard(suffix: String) {
        guard let route else { return }
        network.report(heard: IRCDDBHeard(myCall: callsign, suffix: suffix, repeater: repeaterCall, gateway: gatewayCall,
                                          yourCall: group.callsign, destination: route.repeater))
    }

    // MARK: - Sending

    /// The radio's own TO is allowed to say CQCQCQ, as it does for a reflector.
    func problem(myCallsign: String, yourCallsign: String) -> String? {
        let own = callsign
        let sender = myCallsign.split(separator: " ").first.map { $0.uppercased() } ?? ""
        guard sender == own else {
            return "Not sent. The radio's callsign is \(sender.isEmpty ? "empty" : sender), but Settings has \(own)."
        }
        let to = yourCallsign.trimmingCharacters(in: .whitespaces)
        guard to.isEmpty || to == "CQCQCQ" || to == group.name else {
            return "Not sent. TO on the radio is \(to). Set it to CQCQCQ to talk to \(group.name)."
        }
        return nil
    }

    func sendRawHeader(streamID: UInt16, headerPayload: Data) {
        let bytes = [UInt8](headerPayload)
        guard bytes.count >= 39 else { return }
        let suffix = String(decoding: bytes[35..<39].map { (0x21..<0x7F).contains($0) ? $0 : 0x20 }, as: UTF8.self).uppercased()
        begin(streamID: streamID, suffix: suffix)
    }

    func sendHeader(streamID: UInt16, myCallsign: String, yourCallsign: String, rpt1Callsign: String, rpt2Callsign: String) {
        begin(streamID: streamID, suffix: "")
    }

    private func begin(streamID: UInt16, suffix: String) {
        queue.async { [self] in
            guard state == .connected else { return }
            sendingStream = streamID
            sendHeader(yourCall: group.callsign, suffix: suffix, streamID: streamID)
            reportHeard(suffix: suffix)
        }
    }

    func sendVoiceFrame(_ frame: DVFrame) {
        queue.async { [self] in
            guard state == .connected, sendingStream == frame.streamID else { return }
            send(G2Protocol.build(frame))
            if frame.isLastFrame { sendingStream = nil }
        }
    }

    private func sendHeader(yourCall: String, suffix: String, streamID: UInt16) {
        guard let route else { return }
        // Always the plain callsign: the server knows a station by all eight characters,
        // and a radio may add a letter that the call that joined did not have.
        let packet = G2Protocol.build(
            G2Protocol.Header(rpt2: route.repeater, rpt1: route.gateway, yourCall: yourCall, myCall: callsign, suffix: suffix),
            streamID: streamID)
        for _ in 0..<G2Protocol.headerRepeats { send(packet) }
        lastSent = Date()
    }

    private func send(_ packet: Data) {
        _ = socket?.send(packet)
    }

    // MARK: - Receiving

    private func receive(_ data: Data) {
        guard state == .registering || state == .connected else { return }
        // The server's keep-alive. Answering keeps the path through a router open.
        if data == Data("PING".utf8) { return send(Data("PONG".utf8)) }

        switch G2Protocol.parse(data) {
        case .header(let streamID, let header):
            guard incoming?.streamID != streamID else { return }   // a repeat
            endIncoming()
            incoming = Incoming(streamID: streamID, fromServer: header.myCall == group.callsign)
            if state == .connected { onHeaderReceived?(header.myCall) }

        case .voice(let frame):
            guard incoming?.streamID == frame.streamID else { return }
            incoming?.lastPacket = Date()
            incoming?.text.feed(frame)
            if state == .connected { onVoiceFrame?(frame) }
            if frame.isLastFrame { incomingEnded() }

        case nil:
            break
        }
    }

    /// Close a transmission whose last packet was lost, so the radio stops receiving it.
    private func endIncoming() {
        guard let incoming else { return }
        if state == .connected {
            onVoiceFrame?(DVFrame(streamID: incoming.streamID, frameCounter: 0x40,
                                  ambeData: DExtraProtocol.silenceAMBE, slowData: G2Protocol.syncSlowData))
        }
        incomingEnded()
    }

    private func incomingEnded() {
        guard let ended = incoming else { return }
        incoming = nil
        guard ended.fromServer else { return }
        let text = ended.text.text
        onLog?("\(group.name) says: \(text.isEmpty ? "nothing readable" : text)")
        let signedOff = text.lowercased().contains("logged off")
        if state == .registering, !signedOff {
            deadline = nil
            state = .connected
        } else if state == .connected, signedOff {
            finish("The group signed this station off")
        }
    }

    // MARK: - Timer

    private func startTimer() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + timing.tick, repeating: timing.tick)
        timer.setEventHandler { [weak self] in self?.tick() }
        self.timer = timer
        timer.resume()
    }

    private func tick() {
        let now = Date()
        if let incoming, now.timeIntervalSince(incoming.lastPacket) > timing.lostStream { endIncoming() }

        if let deadline, now > deadline {
            if state == .connecting {
                finish("QuadNet did not answer")
            } else if state == .registering, joinAttempts < 2 {
                join()
            } else if state == .registering {
                finish("\(group.name) did not answer. If this keeps happening, forward UDP port \(voicePort) to this Mac in your router")
            }
        }
        if state == .connected, now.timeIntervalSince(lastSent) > Double(group.timeoutMinutes) * 60 {
            finish("The group drops a station that has not transmitted for \(group.timeoutMinutes / 60) hours")
        }
    }
}
