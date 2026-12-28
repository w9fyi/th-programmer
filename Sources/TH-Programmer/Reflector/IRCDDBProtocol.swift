// IRCDDBProtocol.swift — Messages and login steps for ircDDB-style routing networks (QuadNet)
//
// Written from a description of the protocol, not from the GPL gateway sources.
// A listener only logs in, reads the routing channel and looks stations up. A gateway
// may also tell the network that a station was heard, which others need to answer it.
// Neither publishes a location or a frequency.

import Foundation

// MARK: - IRC line

/// One line of the IRC protocol, split into its parts.
struct IRCLine: Equatable, Sendable {
    /// Sender's nickname, empty when the line has no prefix.
    let nick: String
    /// Sender's host name or address, empty when not given.
    let host: String
    let command: String
    let params: [String]

    /// Returns nil for an empty or meaningless line.
    static func parse(_ line: String) -> IRCLine? {
        var rest = Substring(line)
        var nick = ""
        var host = ""

        if rest.first == ":" {
            guard let space = rest.firstIndex(of: " ") else { return nil }
            let prefix = rest[rest.index(after: rest.startIndex)..<space]
            rest = rest[space...]
            let atParts = prefix.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
            if atParts.count == 2 { host = String(atParts[1]) }
            nick = String(atParts[0].split(separator: "!", maxSplits: 1, omittingEmptySubsequences: false)[0])
        }

        var words: [String] = []
        while true {
            rest = rest.drop(while: { $0 == " " })
            guard let first = rest.first else { break }
            if first == ":" && !words.isEmpty {
                words.append(String(rest.dropFirst()))
                break
            }
            let end = rest.firstIndex(of: " ") ?? rest.endIndex
            words.append(String(rest[..<end]))
            rest = rest[end...]
        }

        guard let command = words.first else { return nil }
        return IRCLine(nick: nick, host: host, command: command.uppercased(), params: Array(words.dropFirst()))
    }
}

/// Collects received bytes and hands back whole lines.
struct IRCLineBuffer {
    private var pending = Data()
    /// Longest partial line kept, so a faulty server cannot fill memory.
    private static let limit = 65_536

    mutating func append(_ data: Data) -> [String] {
        pending.append(data)
        var lines: [String] = []
        while let newline = pending.firstIndex(of: 0x0A) {
            let bytes = pending[pending.startIndex..<newline].filter { $0 != 0x0D }
            if !bytes.isEmpty { lines.append(String(decoding: bytes, as: UTF8.self)) }
            pending = Data(pending[pending.index(after: newline)...])
        }
        if pending.count > Self.limit { pending.removeAll() }
        return lines
    }
}

// MARK: - Routing update

/// A routing entry announced by the network's server.
struct IRCDDBUpdate: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// `key` is a station, `value` is the repeater it was last heard on.
        case station
        /// `key` is a repeater, `value` is its gateway.
        case repeater
    }

    let kind: Kind
    /// "YYYY-MM-DD HH:MM:SS" as sent by the server.
    let time: String
    /// Eight characters, space padded.
    let key: String
    /// Eight characters, space padded.
    let value: String

    /// Text form: `[table ]YYYY-MM-DD HH:MM:SS KEY VALUE ...`, with underscores for spaces.
    static func parse(_ text: String) -> IRCDDBUpdate? {
        var words = text.split(separator: " ").map(String.init)
        var kind = Kind.station

        if let first = words.first, first.count == 1 {
            switch first {
            case "0": kind = .station
            case "1": kind = .repeater
            default: return nil
            }
            words.removeFirst()
        }

        guard words.count >= 4,
              matches(words[0], pattern: "dddd-dd-dd"),
              matches(words[1], pattern: "dd:dd:dd"),
              isPaddedCallsign(words[2]),
              isPaddedCallsign(words[3]) else { return nil }

        return IRCDDBUpdate(
            kind: kind,
            time: words[0] + " " + words[1],
            key: words[2].replacingOccurrences(of: "_", with: " "),
            value: words[3].replacingOccurrences(of: "_", with: " ")
        )
    }

    private static func matches(_ text: String, pattern: String) -> Bool {
        text.count == pattern.count && zip(text, pattern).allSatisfy { character, expected in
            expected == "d" ? (character.isASCII && character.isNumber) : character == expected
        }
    }

    private static func isPaddedCallsign(_ text: String) -> Bool {
        text.count == 8 && text.allSatisfy {
            $0 == "_" || ($0.isASCII && ($0.isNumber || $0.isUppercase))
        }
    }
}

// MARK: - Route and heard report

/// Where to send a call: the answer to a lookup.
struct IRCDDBRoute: Equatable, Sendable {
    /// All eight characters, space padded.
    let callsign: String
    let repeater: String
    let gateway: String
    /// IPv4 address of the gateway.
    let address: String
}

/// Tells the network which repeater and gateway a station is using.
struct IRCDDBHeard: Equatable, Sendable {
    let myCall: String
    let suffix: String
    let repeater: String
    let gateway: String
    let yourCall: String
    /// The repeater being called.
    let destination: String

    func message(at date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return "UPDATE \(formatter.string(from: date)) \(Self.field(myCall)) \(Self.field(repeater)) 0 \(Self.field(gateway))"
            + " \(Self.field(yourCall)) 00 00 00 \(Self.field(suffix, length: 4)) 00 \(Self.field(destination))"
    }

    /// Fixed length, with an underscore for anything that is not a callsign character.
    static func field(_ text: String, length: Int = 8) -> String {
        String(text.uppercased().padding(toLength: length, withPad: " ", startingAt: 0).map {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "/") ? $0 : "_"
        })
    }
}

// MARK: - Session

/// The login steps and keep-alives, with no networking, so they can be tested directly.
/// Feed it lines and the time; it returns the lines to send.
struct IRCDDBSession {

    enum State: Equatable, Sendable {
        case idle
        case loggingIn
        case joining
        case listening
        case failed(String)
    }

    enum Role: Sendable {
        case listener
        case gateway
    }

    enum Event: Equatable, Sendable {
        case state(State)
        case update(IRCDDBUpdate)
        /// The list of gateways has arrived, so stations can be looked up.
        case ready
        case located(IRCDDBRoute)
        /// The station asked for is unknown, or its gateway is not on the network now.
        case notFound(String)
    }

    static let channel = "#dstar"

    /// Whether a session in this role may send the line. A listener may look a station
    /// up but not report one.
    static func mayRoleSend(_ line: String, role: Role) -> Bool {
        let words = line.split(separator: " ")
        switch words.first {
        case "PASS", "NICK", "USER", "JOIN", "WHO", "PING", "PONG", "QUIT":
            return true
        case "PRIVMSG":
            guard words.count > 2, words[1].hasPrefix("s-") else { return false }
            return words[2] == ":FIND" || (role == .gateway && words[2] == ":UPDATE")
        default:
            return false
        }
    }

    private static let stepTimeout: TimeInterval = 20
    private static let pingInterval: TimeInterval = 30
    private static let pongTimeout: TimeInterval = 30

    private let user: String
    private let password: String
    private let clientName: String
    private var nicknames: [String]

    private(set) var state = State.idle
    private(set) var nickname: String
    /// Nicknames present on the channel, lowercased.
    var members: Set<String> { Set(hosts.keys) }
    /// Address and order of arrival of each nickname. The latest arrival wins.
    private var hosts: [String: (host: String, order: Int)] = [:]
    private var arrivals = 0
    /// The network's own server, which answers lookups.
    private(set) var serverNick: String?
    private var gateways: [String: String] = [:]
    private var searching: String?
    private var stepStarted = Date.distantPast
    private var lastPing = Date.distantPast
    private var awaitingPong = false

    /// Returns nil when the callsign has characters that do not belong in one.
    init?(callsign: String, password: String = "", clientName: String, role: Role = .listener) {
        let cleaned = callsign.trimmingCharacters(in: .whitespaces).lowercased()
        guard (3...7).contains(cleaned.count),
              cleaned.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              !(password + clientName).contains(where: { $0.isNewline }) else { return nil }
        user = cleaned
        self.password = password
        self.clientName = clientName
        // Gateways look for a station's gateway under -1 to -4. A listener stays out of
        // that range so nobody's call is sent here instead of to the user's hotspot.
        nicknames = (role == .gateway ? 1...4 : 5...8).map { "\(cleaned)-\($0)" }
        nickname = nicknames.removeFirst()
    }

    mutating func start(now: Date) -> (send: [String], events: [Event]) {
        state = .loggingIn
        stepStarted = now
        return (["PASS :\(password)", "NICK \(nickname)", "USER \(user) 0 * :\(clientName)"],
                [.state(state)])
    }

    mutating func receive(_ text: String, now: Date) -> (send: [String], events: [Event]) {
        guard let line = IRCLine.parse(text) else { return ([], []) }

        switch line.command {
        case "PING":
            return (["PONG :\(line.params.first ?? "")"], [])

        case "PONG":
            awaitingPong = false

        case "433":
            guard state == .loggingIn else { break }
            guard !nicknames.isEmpty else {
                return fail("Every name for this callsign is already in use on the network.")
            }
            nickname = nicknames.removeFirst()
            return (["NICK \(nickname)"], [])

        case "432":
            return fail("The network did not accept the name \(nickname).")

        case "464", "465":
            return fail("The network refused the login: \(line.params.last ?? "no reason given")")

        case "ERROR":
            return fail("The network closed the connection: \(line.params.last ?? "no reason given")")

        case "004":
            guard state == .loggingIn else { break }
            state = .joining
            stepStarted = now
            return (["JOIN \(Self.channel)"], [.state(state)])

        case "403", "405", "471", "473", "474", "475":
            guard state == .joining else { break }
            return fail("The network did not allow joining \(Self.channel): \(line.params.last ?? "no reason given")")

        case "JOIN":
            guard isChannel(line.params.first) else { break }
            arrived(line.nick, host: line.host)
            guard state == .joining, isMe(line.nick) else { break }
            state = .listening
            lastPing = now
            awaitingPong = false
            return (["WHO \(Self.channel)"], [.state(state)])

        case "352":
            if line.params.count > 5, isChannel(line.params[1]) {
                arrived(line.params[5], host: line.params[3])
                if line.params.count > 6, line.params[6].contains("@") { noteOperator(line.params[5]) }
            }

        case "315":
            guard state == .listening, line.params.count > 1, isChannel(line.params[1]) else { break }
            return ([], [.ready])

        case "MODE":
            if isChannel(line.params.first), line.params.count > 2, line.params[1].hasPrefix("+o") {
                noteOperator(line.params[2])
            }

        case "PART":
            if isChannel(line.params.first) { left(line.nick) }

        case "QUIT":
            left(line.nick)

        case "KICK":
            guard line.params.count > 1, isChannel(line.params[0]) else { break }
            if isMe(line.params[1]) {
                return fail("The network removed this station from \(Self.channel): \(line.params.last ?? "")")
            }
            left(line.params[1])

        case "PRIVMSG":
            // Only the network's own servers, named s-..., publish routing entries.
            guard line.params.count > 1, line.nick.lowercased().hasPrefix("s-") else { break }
            if isMe(line.params[0]) { return ([], answer(line.params[1])) }
            guard isChannel(line.params[0]), let update = IRCDDBUpdate.parse(line.params[1]) else { break }
            if update.kind == .repeater { noteGateway(update) }
            return ([], [.update(update)])

        default:
            break
        }
        return ([], [])
    }

    /// Call about once a second for timeouts and keep-alives.
    mutating func tick(now: Date) -> (send: [String], events: [Event]) {
        switch state {
        case .loggingIn where now.timeIntervalSince(stepStarted) > Self.stepTimeout:
            return fail("The network did not answer the login.")
        case .joining where now.timeIntervalSince(stepStarted) > Self.stepTimeout:
            return fail("The network did not confirm joining \(Self.channel).")
        case .listening:
            let sincePing = now.timeIntervalSince(lastPing)
            if awaitingPong {
                if sincePing > Self.pongTimeout { return fail("The network stopped answering.") }
            } else if sincePing >= Self.pingInterval {
                lastPing = now
                awaitingPong = true
                return (["PING :\(nickname)"], [])
            }
        default:
            break
        }
        return ([], [])
    }

    // MARK: Lookups and reports

    /// Ask where a station is. The answer comes as `located` or `notFound`.
    mutating func find(_ callsign: String) -> [String] {
        guard state == .listening, let serverNick else { return [] }
        searching = IRCDDBHeard.field(callsign)
        return ["PRIVMSG \(serverNick) :FIND \(searching!)"]
    }

    func report(_ heard: IRCDDBHeard, now: Date) -> [String] {
        guard state == .listening, let serverNick else { return [] }
        return ["PRIVMSG \(serverNick) :\(heard.message(at: now))"]
    }

    private mutating func answer(_ text: String) -> [Event] {
        let words = text.split(separator: " ", maxSplits: 1).map(String.init)
        guard let searching, words.count == 2 else { return [] }
        let callsign = searching.replacingOccurrences(of: "_", with: " ")

        switch words[0] {
        case "NOT_FOUND":
            guard words[1].hasSuffix(searching) else { return [] }
            self.searching = nil
            return [.notFound(callsign)]

        case "UPDATE":
            guard let update = IRCDDBUpdate.parse(words[1]) else { return [] }
            if update.kind == .repeater {
                noteGateway(update)
                return []
            }
            guard update.key == callsign else { return [] }
            self.searching = nil
            // Nearly every repeater's gateway is its own callsign with a G.
            let gateway = gateways[update.value] ?? String(update.value.prefix(7)) + "G"
            guard let address = address(ofGateway: gateway) else { return [.notFound(callsign)] }
            return [.located(IRCDDBRoute(callsign: callsign, repeater: update.value, gateway: gateway, address: address))]

        default:
            return []
        }
    }

    /// IPv4 address of a gateway that is on the network now.
    func address(ofGateway gateway: String) -> String? {
        let base = gateway.prefix(7).trimmingCharacters(in: .whitespaces).lowercased()
        let host = (1...4).compactMap { hosts["\(base)-\($0)"] }.max { $0.order < $1.order }?.host
        var parsed = in_addr()
        guard let host, inet_pton(AF_INET, host, &parsed) == 1 else { return nil }
        return host
    }

    /// The server may leave out the G that marks a gateway.
    private mutating func noteGateway(_ update: IRCDDBUpdate) {
        gateways[update.key] = String(update.value.prefix(7)) + "G"
    }

    private mutating func arrived(_ nick: String, host: String) {
        arrivals += 1
        hosts[nick.lowercased()] = (host, arrivals)
    }

    private mutating func left(_ nick: String) {
        hosts[nick.lowercased()] = nil
        if nick.lowercased() == serverNick?.lowercased() { serverNick = nil }
    }

    private mutating func noteOperator(_ nick: String) {
        if nick.lowercased().hasPrefix("s-") { serverNick = nick }
    }

    private mutating func fail(_ reason: String) -> (send: [String], events: [Event]) {
        state = .failed(reason)
        return ([], [.state(state)])
    }

    private func isMe(_ nick: String) -> Bool { nick.lowercased() == nickname.lowercased() }
    private func isChannel(_ name: String?) -> Bool { name?.lowercased() == Self.channel }
}
