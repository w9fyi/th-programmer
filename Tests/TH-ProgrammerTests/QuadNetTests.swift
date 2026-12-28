// QuadNetTests.swift — Talk groups, tested against a pretend QuadNet on this Mac

import XCTest
@testable import TH_Programmer

/// A routing server and a group server in one, on 127.0.0.1. Follows the real servers'
/// rules: a first call joins and is answered, later calls are relayed to the group.
private final class PretendQuadNet: @unchecked Sendable {

    nonisolated deinit {}

    private let lock = NSLock()
    private var listener: Int32 = -1, voice: Int32 = -1, connection: Int32 = -1
    private(set) var ircPort: UInt16 = 0, voicePort: UInt16 = 0
    private var ircLines: [String] = [], relayed: [G2Protocol.Packet] = [], calls: [G2Protocol.Header] = []
    private var member: String?, caller = sockaddr_in(), lastStream: UInt16?, relaying = false, pongs = 0
    var knowsGroup = true
    var answers = true

    init() {
        (listener, ircPort) = Self.bound(SOCK_STREAM)
        (voice, voicePort) = Self.bound(SOCK_DGRAM)
        listen(listener, 1)
        Thread.detachNewThread { [self] in serveIRC() }
        Thread.detachNewThread { [self] in serveVoice() }
    }

    func stop() {
        for descriptor in [connection, listener, voice] where descriptor >= 0 { shutdown(descriptor, SHUT_RDWR); close(descriptor) }
    }

    var lines: [String] { lock.withLock { ircLines } }
    var heard: [G2Protocol.Packet] { lock.withLock { relayed } }
    var headers: [G2Protocol.Header] { lock.withLock { calls } }
    var joined: String? { lock.withLock { member } }
    var pongCount: Int { lock.withLock { pongs } }

    /// Someone who is still joined from before.
    func alreadyJoined(_ call: String) { lock.withLock { member = call } }

    func send(_ data: Data) {
        var address = lock.withLock { caller }
        _ = data.withUnsafeBytes { bytes in
            withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(voice, bytes.baseAddress, data.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }

    /// Text in slow data, laid out as the D-STAR standard says.
    func say(_ text: String, from myCall: String, stream: UInt16, lastFrame: Bool = true) {
        let header = G2Protocol.build(G2Protocol.Header(rpt2: "N0CALL B", rpt1: "N0CALL G", yourCall: "N0CALL  ", myCall: myCall, suffix: "    "), streamID: stream)
        for _ in 0..<5 { send(header) }
        let padded = Array(text.padding(toLength: 20, withPad: " ", startingAt: 0).utf8)
        var data: [UInt8] = []
        for block in 0..<4 { data += [0x40 + UInt8(block)] + padded[(block * 5)..<(block * 5 + 5)] }
        let mask: [UInt8] = [0x70, 0x4F, 0x93]
        for index in 0..<10 where index < 9 || lastFrame {
            let slow = index == 0 ? Data([0x55, 0x2D, 0x16]) : index == 9 ? DExtraProtocol.fillerSlowData : Data((0..<3).map { data[(index - 1) * 3 + $0] ^ mask[$0] })
            send(G2Protocol.build(DVFrame(streamID: stream, frameCounter: UInt8(index) | (index == 9 ? 0x40 : 0),
                                          ambeData: Data(repeating: UInt8(index), count: 9), slowData: slow)))
            usleep(2000)
        }
    }

    private func serveIRC() {
        connection = accept(listener, nil, nil)
        guard connection >= 0 else { return }
        var buffer = IRCLineBuffer(), nick = "", bytes = [UInt8](repeating: 0, count: 4096)
        func reply(_ line: String) { let data = Array((line + "\r\n").utf8); _ = Darwin.send(connection, data, data.count, 0) }
        while true {
            let count = recv(connection, &bytes, bytes.count, 0)
            if count <= 0 { return }
            for line in buffer.append(Data(bytes[0..<count])) {
                lock.withLock { ircLines.append(line) }
                let words = line.split(separator: " ").map(String.init)
                switch words[0] {
                case "NICK": nick = words[1]
                case "USER": reply(":server 004 \(nick) server one two three")
                case "JOIN": reply(":\(nick)!n0call@127.0.0.1 JOIN :#dstar")
                case "WHO":
                    reply(":server 352 \(nick) #dstar s-one 127.0.0.1 server s-one H@ :0 server")
                    reply(":server 352 \(nick) #dstar kn4rsc 127.0.0.1 server kn4rsc-1 H :0 group server")
                    reply(":server 315 \(nick) #dstar :End")
                case "PRIVMSG" where words[2] == ":FIND":
                    // As seen from the real server on 2026-12-26: no G on the gateway.
                    reply(":s-one!b@h PRIVMSG \(nick) :UPDATE 1 2026-12-26 23:27:39 KN4RSC_A KN4RSC__")
                    reply(knowsGroup ? ":s-one!b@h PRIVMSG \(nick) :UPDATE 0 2026-12-26 23:27:39 \(words[3]) KN4RSC_A"
                                     : ":s-one!b@h PRIVMSG \(nick) :NOT_FOUND 0 \(words[3])")
                default: break
                }
            }
        }
    }

    private func serveVoice() {
        var bytes = [UInt8](repeating: 0, count: 2048)
        while true {
            var from = sockaddr_in(), length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &from) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(voice, &bytes, bytes.count, 0, $0, &length) }
            }
            if count <= 0 { return }
            let data = Data(bytes[0..<count])
            lock.withLock { caller = from }
            if data == Data("PONG".utf8) { lock.withLock { pongs += 1 } }
            guard let packet = G2Protocol.parse(data) else { continue }
            var answer: String?
            lock.withLock {
                if case .header(let stream, let header) = packet {
                    guard stream != lastStream else { return }
                    lastStream = stream
                    calls.append(header)
                    if header.yourCall == "DSTAR1 T" {
                        relaying = false
                        if member == header.myCall { member = nil }
                    } else {
                        relaying = member == header.myCall
                        if !relaying { member = header.myCall; answer = "Logged in" }
                    }
                }
                if case .voice(let frame) = packet, frame.streamID != lastStream { return }
                if relaying { relayed.append(packet) }
            }
            if let answer, answers {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { self.say(answer, from: "DSTAR1  ", stream: 0x0102) }
            }
        }
    }

    static func bound(_ type: Int32) -> (Int32, UInt16) {
        let descriptor = socket(AF_INET, type, 0)
        var address = sockaddr_in(), length = socklen_t(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                precondition(bind(descriptor, $0, length) == 0)
                getsockname(descriptor, $0, &length)
            }
        }
        return (descriptor, UInt16(bigEndian: address.sin_port))
    }
}

final class QuadNetTests: XCTestCase {

    nonisolated deinit {}

    private var network: PretendQuadNet!
    private var client: QuadNetClient!

    override func setUp() { network = PretendQuadNet() }
    override func tearDown() {
        client?.disconnect()
        waitUntil("closed") { self.client == nil || self.client.state == .disconnected }
        network.stop()
    }

    private final class Record: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [String] = []
        func add(_ text: String) { lock.withLock { stored.append(text) } }
        var all: [String] { lock.withLock { stored } }
    }

    private func waitUntil(_ what: String, timeout: TimeInterval = 6, _ condition: () -> Bool) {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertTrue(condition(), "Never happened: \(what)")
    }

    @discardableResult
    private func start(join: Bool = true, localPort: UInt16? = nil) throws -> (errors: Record, headers: Record, frames: Record) {
        let group = try XCTUnwrap(QuadNetGroup.typed("dstar1"))
        client = QuadNetClient(group: group, ircPort: network.ircPort, voicePort: network.voicePort, localPort: localPort ?? freePort(),
                               timing: .init(lookup: 3, beforeJoin: 0.4, answer: 1, lostStream: 0.3, closing: 0.4, tick: 0.05))
        let errors = Record(), headers = Record(), frames = Record()
        client.onError = { errors.add($0) }
        client.onHeaderReceived = { headers.add($0) }
        client.onVoiceFrame = { frames.add($0.isLastFrame ? "last" : "voice") }
        client.connect(hostname: "127.0.0.1", module: "A", callsign: "N0CALL", localModule: "B")
        if join { waitUntil("joined") { self.client.state == .connected } }
        return (errors, headers, frames)
    }

    /// A fixed port, as in real use, that nothing is using now.
    private func freePort() -> UInt16 {
        let (descriptor, port) = PretendQuadNet.bound(SOCK_DGRAM)
        close(descriptor)
        return port
    }

    // MARK: Packets

    func testHeaderPacketLayout() {
        let header = G2Protocol.Header(rpt2: "KN4RSC A", rpt1: "KN4RSC G", yourCall: "DSTAR1  ", myCall: "N0CALL  ", suffix: "D750")
        let packet = [UInt8](G2Protocol.build(header, streamID: 0x1234))
        XCTAssertEqual(packet.count, 56)
        XCTAssertEqual(Array(packet[0..<18]), Array("DSVT".utf8) + [0x10, 0, 0x15, 9, 0x20, 0, 2, 1, 0x12, 0x34, 0x80, 0, 0, 0])
        XCTAssertEqual(String(decoding: packet[18..<54], as: UTF8.self), "KN4RSC AKN4RSC GDSTAR1  N0CALL  D750")
        XCTAssertEqual(G2Protocol.parse(Data(packet)), .header(streamID: 0x1234, header))
    }

    func testVoicePacketLayout() {
        let frame = DVFrame(streamID: 0x1234, frameCounter: 0x45, ambeData: Data(1...9), slowData: Data([7, 8, 9]))
        let packet = [UInt8](G2Protocol.build(frame))
        XCTAssertEqual(packet.count, 27)
        XCTAssertEqual(Array(packet[4..<15]), [0x20, 0, 0x15, 9, 0x20, 0, 2, 1, 0x12, 0x34, 0x45])
        XCTAssertEqual(G2Protocol.parse(Data(packet)), .voice(frame))
        XCTAssertNil(G2Protocol.parse(Data("PING".utf8)))
        XCTAssertNil(G2Protocol.parse(Data()))
    }

    // MARK: Groups

    func testGroupsCanBeTypedAndCalled() {
        XCTAssertEqual(QuadNetGroup.typed(" qnet20 ")?.name, "QNET20 C")
        XCTAssertEqual(QuadNetGroup.typed("QNET20-C")?.name, "QNET20 C")
        XCTAssertNil(QuadNetGroup.typed("REF030 C"))
        XCTAssertNil(QuadNetGroup.typed(""))
        XCTAssertTrue(QuadNetGroup.all.allSatisfy { $0.callsign.count == 8 && $0.leaveCallsign.count == 8 })
        XCTAssertEqual(URCALLCommand.parse("DSTAR1  "), .group(QuadNetGroup.all[0]))
        XCTAssertEqual(URCALLCommand.parse("DSTAR1 T"), .leaveGroup(QuadNetGroup.all[0]))
        XCTAssertEqual(URCALLCommand.parse("CQCQCQ  "), .voice)
    }

    // MARK: Joining and leaving

    func testJoiningReportsTheStationThenCallsTheGroup() throws {
        let seen = try start()
        XCTAssertEqual(network.joined, "N0CALL  ")
        XCTAssertEqual(network.headers.map(\.yourCall), ["DSTAR1 T", "DSTAR1  "])
        XCTAssertEqual(network.headers.last?.rpt2, "KN4RSC A")
        XCTAssertEqual(network.headers.last?.rpt1, "KN4RSC G")
        XCTAssertTrue(network.lines.contains("NICK n0call-1"))
        XCTAssertEqual(network.lines.filter { $0.contains("UPDATE") && $0.hasSuffix("N0CALL__ N0CALL_B 0 N0CALL_G DSTAR1__ 00 00 00 ____ 00 KN4RSC_A") }.count, 1)
        XCTAssertEqual(seen.errors.all, [])
        XCTAssertEqual(network.heard, [], "Joining must not be heard by the group")

        client.disconnect()
        waitUntil("left") { self.client.state == .disconnected && self.network.joined == nil }
        waitUntil("signed off") { self.network.lines.contains { $0.hasPrefix("QUIT") } }
    }

    func testAnEarlierSessionIsNotAKerchunk() throws {
        network.alreadyJoined("N0CALL  ")
        try start()
        XCTAssertEqual(network.heard, [])
    }

    func testAnotherProgramOnTheUsualPortIsNoProblem() throws {
        let (descriptor, port) = PretendQuadNet.bound(SOCK_DGRAM)
        defer { close(descriptor) }
        XCTAssertEqual(try start(localPort: port).errors.all, [])
    }

    func testNoAnswerIsExplainedAndLeaves() throws {
        network.answers = false
        let seen = try start(join: false)
        waitUntil("gave up") { self.client.state == .disconnected }
        XCTAssertEqual(seen.errors.all.count, 1)
        XCTAssertTrue(seen.errors.all[0].contains("forward UDP port"))
        XCTAssertEqual(network.headers.map(\.yourCall), ["DSTAR1 T", "DSTAR1  ", "DSTAR1 T", "DSTAR1  ", "DSTAR1 T"])
        XCTAssertNil(network.joined)
    }

    func testUnknownGroup() throws {
        network.knowsGroup = false
        let seen = try start(join: false)
        waitUntil("gave up") { self.client.state == .disconnected }
        XCTAssertEqual(seen.errors.all, ["QuadNet has no server for DSTAR1 right now"])
        XCTAssertEqual(network.headers, [], "Nothing may be sent")
    }

    // MARK: Voice

    func testVoiceFromTheGroupReachesTheRadioOnce() throws {
        let seen = try start()
        network.say("Hello", from: "W1AW    ", stream: 0x0A0B)
        waitUntil("heard") { seen.frames.all.last == "last" }
        XCTAssertEqual(seen.headers.all, ["W1AW    "])
        XCTAssertEqual(seen.frames.all, Array(repeating: "voice", count: 9) + ["last"])
    }

    func testALostEndIsClosed() throws {
        let seen = try start()
        network.say("Hello", from: "W1AW    ", stream: 0x0A0B, lastFrame: false)
        waitUntil("closed") { seen.frames.all.last == "last" }
        XCTAssertEqual(seen.frames.all.count, 10)
    }

    func testKeepAliveIsAnswered() throws {
        try start()
        network.send(Data("PING".utf8))
        waitUntil("answered") { self.network.pongCount == 1 }
    }

    /// The whole path: a radio in Terminal Mode, the bridge, and the group.
    func testRadioThroughTheBridge() throws {
        final class Radio: MMDVMTransport, @unchecked Sendable {
            var onStateChange: (@Sendable (MMDVMTransportState) -> Void)?
            var onDataReceived: (@Sendable (Data) -> Void)?
            func open(port: RadioSerialPort) throws {}
            func close() {}
            func send(_ data: Data) throws {}
            func setDTR(_ enabled: Bool) throws {}
            func key(my: String, to: String) {
                onDataReceived?(MMDVMProtocol.buildDStarHeader(myCallsign: my, yourCallsign: to))
                for index in 0..<5 { onDataReceived?(MMDVMProtocol.buildDStarData(ambe: Data(repeating: UInt8(index), count: 9), slowData: Data([1, 2, 3]))) }
                onDataReceived?(MMDVMProtocol.buildDStarEOT())
            }
        }
        let radio = Radio(), bridge = MMDVMBridge(transport: radio), notes = Record()
        bridge.courtesyBeepEnabled = false
        bridge.onNotSent = { notes.add($0) }
        bridge.onGroupRequest = { notes.add("join \($0.name)") }
        bridge.onUnlinkRequest = { notes.add("leave") }
        try bridge.start(port: RadioSerialPort(path: "x", displayName: "x", transportKind: .unknown, score: 0))
        radio.onDataReceived?(MMDVMProtocol.buildFrame(command: MMDVMProtocol.getVersion, payload: Data([1]) + Data("Test".utf8)))
        waitUntil("radio ready") { bridge.state == .ready }

        // Before joining, the group in TO asks to join it.
        radio.key(my: "N0CALL K", to: "DSTAR1  ")
        waitUntil("asked") { notes.all == ["join DSTAR1"] }

        // Talking to nobody is said out loud.
        radio.key(my: "N0CALL K", to: "CQCQCQ  ")
        waitUntil("told") { notes.all.count == 2 }
        XCTAssertEqual(notes.all[1], "Not sent. No reflector or group is connected.")

        try start()
        bridge.activeGroup = client.group
        bridge.attachReflector(client)

        for to in ["CQCQCQ  ", "DSTAR1  "] {
            let before = network.heard.count
            radio.key(my: "N0CALL K", to: to)
            waitUntil("relayed \(to)") { self.network.heard.count == before + 7 }
        }
        let headers = network.heard.compactMap { packet -> G2Protocol.Header? in if case .header(_, let header) = packet { header } else { nil } }
        XCTAssertEqual(headers.map(\.yourCall), ["DSTAR1  ", "DSTAR1  "])
        XCTAssertEqual(headers.map(\.myCall), ["N0CALL  ", "N0CALL  "], "The letter after the callsign would make it a new station")

        // Anything that is not for the group must not reach it.
        let count = network.heard.count
        radio.key(my: "N0CALL K", to: "W1AW    ")
        radio.key(my: "K9ZZZ   ", to: "CQCQCQ  ")
        radio.key(my: "N0CALL K", to: "DSTAR1 T")
        waitUntil("explained") { notes.all.count == 5 }
        XCTAssertTrue(notes.all[2].contains("TO on the radio is W1AW"))
        XCTAssertTrue(notes.all[3].contains("K9ZZZ"))
        XCTAssertEqual(notes.all[4], "leave")
        XCTAssertEqual(network.heard.count, count)
        bridge.stop()
    }
}
