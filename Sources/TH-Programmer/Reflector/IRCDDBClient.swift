// IRCDDBClient.swift — Connection to an ircDDB-style routing network (QuadNet)

import Foundation

/// Logs in to a routing network, reports what its servers announce, and looks stations up.
/// A listener publishes nothing about the station; a gateway may report it as heard.
/// Voice does not travel here. Uses POSIX sockets for the same reason as DPlusAuthenticator.
final class IRCDDBClient: @unchecked Sendable {

    nonisolated deinit {}

    static let quadNetHost = "ircv4.openquad.net"
    static let port: UInt16 = 9007

    /// Callbacks arrive on the callback queue. Set them before calling connect().
    var onEvent: (@Sendable (IRCDDBSession.Event) -> Void)?
    /// Details for the connection log only.
    var onLog: (@Sendable (String) -> Void)?

    private enum Request {
        case find(String)
        case report(IRCDDBHeard)
    }

    private let role: IRCDDBSession.Role
    private let callbackQueue: DispatchQueue
    private let queue = DispatchQueue(label: "com.th-programmer.ircddb")
    private let lock = NSLock()
    private var generation = 0
    private var requests: [Request] = []

    init(role: IRCDDBSession.Role = .listener, callbackQueue: DispatchQueue = .main) {
        self.role = role
        self.callbackQueue = callbackQueue
    }

    func connect(callsign: String, host: String = IRCDDBClient.quadNetHost, port: UInt16 = IRCDDBClient.port) {
        let run = nextGeneration()
        guard let session = IRCDDBSession(callsign: callsign, clientName: "TH-Programmer", role: role) else {
            report(.state(.failed("Enter a valid callsign in Settings first.")))
            return
        }
        queue.async { self.run(session, host: host, port: port, generation: run) }
    }

    /// Leaves the network. Takes effect within a fraction of a second.
    func disconnect() {
        _ = nextGeneration()
    }

    /// Ask where a station is. Answered by a `located` or `notFound` event.
    func find(_ callsign: String) { request(.find(callsign)) }

    /// Tell the network this station was heard here. Ignored for a listener.
    func report(heard: IRCDDBHeard) { request(.report(heard)) }

    // MARK: - Connection loop

    private func run(_ initial: IRCDDBSession, host: String, port: UInt16, generation: Int) {
        guard isCurrent(generation) else { return }
        var session = initial
        var lines = IRCLineBuffer()
        let socket = PosixTCPSocket()
        defer { socket.close() }

        log("Connecting to \(host) port \(port)")
        guard socket.connect(host: host, port: port, timeout: 15) else {
            if isCurrent(generation) { report(.state(.failed("Could not reach \(host) on port \(port)."))) }
            return
        }

        guard perform(session.start(now: Date()), on: socket) else { return }

        while isCurrent(generation) {
            switch socket.receiveChunk(timeout: 0.1) {
            case .data(let data):
                for line in lines.append(data) {
                    log("< \(line)")
                    guard perform(session.receive(line, now: Date()), on: socket) else { return }
                }
            case .timedOut:
                break
            case .closed:
                if isCurrent(generation) { report(.state(.failed("The network closed the connection."))) }
                return
            }
            for request in takeRequests() {
                let toSend = switch request {
                case .find(let callsign): session.find(callsign)
                case .report(let heard): session.report(heard, now: Date())
                }
                guard perform((toSend, []), on: socket) else { return }
            }
            guard perform(session.tick(now: Date()), on: socket) else { return }
        }

        _ = send("QUIT :Goodbye", on: socket)
        report(.state(.idle))
    }

    /// Sends the lines and reports the events. Returns false when the session is over.
    private func perform(_ step: (send: [String], events: [IRCDDBSession.Event]), on socket: PosixTCPSocket) -> Bool {
        var alive = true
        for event in step.events {
            report(event)
            if case .state(.failed) = event { alive = false }
        }
        for line in step.send where alive {
            if !send(line, on: socket) {
                report(.state(.failed("The connection to the network was lost.")))
                alive = false
            }
        }
        return alive
    }

    private func send(_ line: String, on socket: PosixTCPSocket) -> Bool {
        guard IRCDDBSession.mayRoleSend(line, role: role), !line.contains(where: \.isNewline) else {
            // Say nothing of what the line held: it could be the password line.
            log("A line was not sent: this connection may not send it.")
            return true
        }
        log("> \(line.hasPrefix("PASS") ? "PASS" : line)")
        return socket.sendAll(Data((line + "\r\n").utf8))
    }

    // MARK: - Reporting

    private func report(_ event: IRCDDBSession.Event) {
        let handler = onEvent
        callbackQueue.async { handler?(event) }
    }

    private func log(_ message: String) {
        onLog?(message)
    }

    // MARK: - Shared state

    private func request(_ request: Request) {
        lock.lock()
        defer { lock.unlock() }
        requests.append(request)
    }

    private func takeRequests() -> [Request] {
        lock.lock()
        defer { lock.unlock() }
        let taken = requests
        requests = []
        return taken
    }

    private func nextGeneration() -> Int {
        lock.lock()
        defer { lock.unlock() }
        generation += 1
        requests = []
        return generation
    }

    private func isCurrent(_ value: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return generation == value
    }
}
