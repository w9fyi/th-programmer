// APRSTests.swift — KISS framing, AX.25, APRS messages, the mailbox and the radio session

import SwiftUI
import XCTest
@testable import TH_Programmer

/// A TM-D750 that answers the commands KISSSession uses.
private final class FakeTNC: RadioByteStream, @unchecked Sendable {
    var callsign = "AI5OS-1"
    var tnc = "0,0", display = "1", memoryMode = "3", mode = "7", frequency = "0446000000"
    var band: String { String(tnc.suffix(1)) }
    var kissOnOtherPort = false
    var kissRefusals = 0
    var memoryModeAllowsTNC = false
    var kiss = false
    /// Set by the test and emptied by the session's thread, so it needs a lock.
    var onAir: Data {
        get { onAirLock.withLock { waiting } }
        set { onAirLock.withLock { waiting = newValue } }
    }
    private let onAirLock = NSLock()
    private var waiting = Data()
    private(set) var sent: [Data] = []
    private(set) var commands: [String] = []
    private(set) var closed = false
    private var input = Data(), output = Data()

    var isBluetooth = false
    /// Over Bluetooth the radio can hold its first answer for a while.
    var firstAnswerDelay: TimeInterval = 0
    private var silentUntil = Date.distantPast
    func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func close() { closed = true }
    func flushInput() { output.removeAll() }
    func isHealthy() -> Bool { true }

    func write(_ data: Data) throws {
        if data == KISS.exit {
            if kiss { kiss = false; tnc = "0,\(band)" }
            return
        }
        if kiss {
            if data.first == KISS.end { sent.append(data) }
            return
        }
        input += data
        while let end = input.firstIndex(of: 0x0D) {
            let line = String(decoding: input[input.startIndex..<end], as: UTF8.self)
            input = Data(input[(end + 1)...])
            if !line.isEmpty { answer(line) }
        }
    }

    private func answer(_ line: String) {
        commands.append(line)
        func say(_ text: String) { output += Data((text + "\r").utf8) }
        let value = String(line.drop { $0 != " " }.dropFirst())
        switch line {
        case "ID":
            if firstAnswerDelay > 0 { silentUntil = Date().addingTimeInterval(firstAnswerDelay); firstAnswerDelay = 0 }
            say("ID TM-D750")
        case "CS": say("CS \(callsign)")
        case "TN": say("TN \(tnc)")
        case "DL": say("DL \(display)")
        case "VM \(band)": say("VM \(band),\(memoryMode)")
        case "MD \(band)": say("MD \(band),\(mode)")
        case "FQ \(band)": say("FQ \(band),\(frequency)")
        case _ where line.hasPrefix("TN "):
            guard memoryModeAllowsTNC || display == "0" && memoryMode != "3" else { return say("N") }
            if value.hasPrefix("2"), kissRefusals > 0 { kissRefusals -= 1; return say("N") }
            tnc = value; say(line)
            if value.hasPrefix("2"), !kissOnOtherPort { kiss = true }
        case _ where line.hasPrefix("DL "): display = value; say(line)
        case _ where line.hasPrefix("VM \(band),"): memoryMode = String(value.dropFirst(2)); say(line)
        case _ where line.hasPrefix("MD \(band),"): mode = String(value.dropFirst(2)); say(line)
        case _ where line.hasPrefix("FQ \(band),"): frequency = String(value.dropFirst(2)); say(line)
        default: say("?")
        }
    }

    func read(count: Int, timeout: TimeInterval) throws -> Data { throw SerialError.timeout(0, count) }

    func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data {
        onAirLock.withLock {
            defer { waiting.removeAll() }
            return waiting
        }
    }

    func readLine(timeout: TimeInterval) throws -> String {
        guard Date() >= silentUntil, let end = output.firstIndex(of: 0x0D) else {
            Thread.sleep(forTimeInterval: min(timeout, 0.05))
            return ""
        }
        let line = String(decoding: output[output.startIndex..<end], as: UTF8.self)
        output = Data(output[(end + 1)...])
        return line
    }
}

final class APRSTests: XCTestCase {

    private let me = APRSAddress("AI5OS-1")!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func packet(from: String, _ info: String) -> APRSPacket {
        APRSPacket(ax25: APRSPacket.encode(source: APRSAddress(from)!, destination: APRSAddress("APRS")!,
                                           path: [APRSAddress("WIDE1-1")!], info: Data(info.utf8)))!
    }

    private func mailbox(transmit: Bool = true) -> APRSMailbox {
        var box = APRSMailbox(me: me, path: [APRSAddress("WIDE2-2")!])
        box.mayTransmit = transmit
        return box
    }

    private func info(_ data: Data) -> String { String(decoding: APRSPacket(ax25: data)!.info, as: UTF8.self) }

    // MARK: - KISS

    func testKISSEscapesAndSurvivesSplitDelivery() {
        let packet = Data([1, KISS.end, 2, KISS.escape, 3])
        let framed = KISS.frame(packet)
        XCTAssertEqual(framed, Data([0xC0, 0x00, 1, 0xDB, 0xDC, 2, 0xDB, 0xDD, 3, 0xC0]))
        var decoder = KISS.Decoder()
        var frames: [Data] = []
        for byte in framed + framed { frames += decoder.receive(Data([byte])) }
        XCTAssertEqual(frames, [packet, packet])
    }

    func testKISSIgnoresNoiseCommandsAndDamage() {
        var decoder = KISS.Decoder()
        XCTAssertEqual(decoder.receive(Data("TN 2,0\r".utf8)), [])
        XCTAssertEqual(decoder.receive(Data([0xC0, 0x01, 5, 0xC0])), [], "Not a data frame")
        XCTAssertEqual(decoder.receive(Data([0xC0, 0x00, 0xDB, 0x05, 0xC0])), [], "Bad escape")
        XCTAssertEqual(decoder.receive(Data([0x00, 9, 0xC0])), [Data([9])])
    }

    // MARK: - AX.25

    func testAX25KnownBytes() {
        let bytes = APRSPacket.encode(source: me, destination: APRSAddress("APZTHP")!,
                                      path: [APRSAddress("WIDE2-2")!], info: Data("hi".utf8))
        XCTAssertEqual([UInt8](bytes), [0x82, 0xA0, 0xB4, 0xA8, 0x90, 0xA0, 0xE0,
                                        0x82, 0x92, 0x6A, 0x9E, 0xA6, 0x40, 0x62,
                                        0xAE, 0x92, 0x88, 0x8A, 0x64, 0x40, 0x65,
                                        0x03, 0xF0, 0x68, 0x69])
        let decoded = APRSPacket(ax25: bytes)
        XCTAssertEqual(decoded?.source, "AI5OS-1")
        XCTAssertEqual(decoded?.destination, "APZTHP")
        XCTAssertEqual(decoded?.path, ["WIDE2-2"])
    }

    func testAX25MarksUsedDigipeatersAndRejectsRubbish() {
        var bytes = APRSPacket.encode(source: me, destination: APRSAddress("APRS")!,
                                      path: [APRSAddress("W5KA-3")!], info: Data(">x".utf8))
        bytes[20] |= 0x80
        XCTAssertEqual(APRSPacket(ax25: bytes)?.path, ["W5KA-3*"])
        XCTAssertNil(APRSPacket(ax25: bytes.prefix(15)))
        XCTAssertNil(APRSPacket(ax25: Data()))
        XCTAssertNil(APRSPacket(ax25: Data(repeating: 0, count: 40)))
    }

    func testAddresses() {
        XCTAssertEqual(APRSAddress(" w5ka-7 ")?.description, "W5KA-7")
        XCTAssertEqual(APRSAddress("W5KA-0"), APRSAddress("W5KA"))
        for bad in ["", "TOOLONG1", "W5KA-16", "W5KA-", "W5KA-07", "W5-KA-1", "W5 KA"] { XCTAssertNil(APRSAddress(bad), bad) }
    }

    func testThirdPartyPacketNamesItsRealSender() {
        let inner = packet(from: "IGATE-10", "}KJ4ERJ-1>APWW11,TCPIP,IGATE-10*::AI5OS-1  :hello{12").unwrapped
        XCTAssertEqual(inner.source, "KJ4ERJ-1")
        XCTAssertEqual(APRSMessage(info: inner.info), .text(to: "AI5OS-1", body: "hello", number: "12", replyAck: nil))
    }

    // MARK: - Messages

    func testMessageParsing() {
        func parse(_ text: String) -> APRSMessage? { APRSMessage(info: Data(text.utf8)) }
        XCTAssertEqual(parse(":AI5OS-1  :hi there"), .text(to: "AI5OS-1", body: "hi there", number: nil, replyAck: nil))
        XCTAssertEqual(parse(":AI5OS-1  :hi{5\r"), .text(to: "AI5OS-1", body: "hi", number: "5", replyAck: nil))
        XCTAssertEqual(parse(":AI5OS-1  :hi{AB}CD"), .text(to: "AI5OS-1", body: "hi", number: "AB}CD", replyAck: "CD"))
        XCTAssertEqual(parse(":AI5OS-1  :ack17"), .ack(to: "AI5OS-1", number: "17"))
        XCTAssertEqual(parse(":AI5OS-1  :rej17"), .reject(to: "AI5OS-1", number: "17"))
        XCTAssertEqual(parse(":AI5OS-1  :ack the plan"), .text(to: "AI5OS-1", body: "ack the plan", number: nil, replyAck: nil))
        XCTAssertNil(parse("!3000.00N/09700.00W-"))
        XCTAssertNil(parse(":short:x"))
    }

    func testMessageLimits() {
        XCTAssertNil(APRSMessage.problem(with: String(repeating: "a", count: 67)))
        XCTAssertNotNil(APRSMessage.problem(with: String(repeating: "a", count: 68)))
        for bad in ["", "   ", "a{b", "a|b", "a~b", "café", "line\nbreak"] { XCTAssertNotNil(APRSMessage.problem(with: bad), bad) }
    }

    // MARK: - Mailbox

    func testReceivingListsOnceAndConfirms() {
        var box = mailbox()
        let hello = packet(from: "W5KA-7", ":AI5OS-1  :hello{12")
        let first = box.receive(hello, at: now)
        XCTAssertEqual(first.events, [.message(from: "W5KA-7", text: "hello")])
        XCTAssertEqual(first.outgoing.map(info), [":W5KA-7   :ack12"])
        let copy = box.receive(hello, at: now + 2)
        XCTAssertTrue(copy.events.isEmpty && copy.outgoing.isEmpty, "A digipeated copy")
        let again = box.receive(hello, at: now + 40)
        XCTAssertTrue(again.events.isEmpty)
        XCTAssertEqual(again.outgoing.count, 1, "They did not hear our confirmation")
        XCTAssertEqual(box.items.count, 1)
        XCTAssertEqual(box.stations.first?.count, 3)
    }

    func testNothingIsSentUnlessAllowed() {
        var box = mailbox(transmit: false)
        let result = box.receive(packet(from: "W5KA-7", ":AI5OS-1  :hello{12"), at: now)
        XCTAssertEqual(result.events.count, 1)
        XCTAssertTrue(result.outgoing.isEmpty)
        XCTAssertTrue(box.send("hi", to: APRSAddress("W5KA-7")!, number: "1", at: now).isEmpty)
        XCTAssertTrue(box.tick(at: now + 9999).outgoing.isEmpty)
    }

    func testOtherPeoplesMessagesAndOurOwnEchoAreNotListed() {
        var box = mailbox()
        XCTAssertTrue(box.receive(packet(from: "W5KA-7", ":N5XX     :private{1"), at: now).outgoing.isEmpty)
        XCTAssertTrue(box.receive(packet(from: "W5KA-7", ":AI5OS-7  :for the handheld{1"), at: now).outgoing.isEmpty)
        _ = box.receive(packet(from: "AI5OS-1", ":AI5OS-1  :echo{1"), at: now)
        XCTAssertTrue(box.items.isEmpty)
        XCTAssertEqual(box.stations.map(\.call), ["W5KA-7"])
    }

    func testSendingIsConfirmed() {
        var box = mailbox()
        XCTAssertEqual(box.send("hi", to: APRSAddress("W5KA-7")!, number: "4", at: now).map(info), [":W5KA-7   :hi{4"])
        XCTAssertTrue(box.receive(packet(from: "N5XX", ":AI5OS-1  :ack4"), at: now).events.isEmpty, "Another station")
        XCTAssertEqual(box.receive(packet(from: "W5KA-7", ":AI5OS-1  :ack4"), at: now).events, [.confirmed(by: "W5KA-7")])
        XCTAssertEqual(box.items[0].state, .confirmed)
        XCTAssertTrue(box.tick(at: now + 9999).outgoing.isEmpty)
    }

    func testRetriesThenGivesUpAndAcceptsALateConfirmation() {
        var box = mailbox()
        var transmissions = box.send("hi", to: APRSAddress("W5KA-7")!, number: "4", at: now).count
        var events: [APRSMailbox.Event] = []
        for second in 1...1000 {
            let result = box.tick(at: now + Double(second))
            transmissions += result.outgoing.count
            events += result.events
        }
        XCTAssertEqual(transmissions, 5)
        XCTAssertEqual(events, [.noAnswer(from: "W5KA-7")])
        XCTAssertEqual(box.receive(packet(from: "W5KA-7", ":AI5OS-1  :ack4"), at: now + 1001).events, [.confirmed(by: "W5KA-7")])
    }

    func testStoppingEndsRetries() {
        var box = mailbox()
        _ = box.send("hi", to: APRSAddress("W5KA-7")!, number: "4", at: now)
        box.stopAll()
        XCTAssertEqual(box.items[0].state, .stopped)
        XCTAssertTrue(box.tick(at: now + 9999).outgoing.isEmpty)
    }

    // MARK: - Radio session

    func testSessionReceivesSendsAndPutsTheRadioBack() throws {
        let radio = FakeTNC()
        let session = KISSSession(port: radio)
        XCTAssertEqual(try session.start(), me)
        XCTAssertTrue(radio.kiss)
        XCTAssertEqual(radio.frequency, KISSSession.frequency)

        let heard = Data([1, 2, 3])
        radio.onAir = KISS.frame(heard)
        session.send([Data([9])])
        var received: [Data] = []
        try session.run { received.append($0); session.stop() }
        XCTAssertEqual(received, [heard])
        XCTAssertEqual(radio.sent, [KISS.frame(Data([9]))])

        XCTAssertFalse(radio.kiss)
        XCTAssertTrue(radio.closed)
        XCTAssertEqual([radio.display, radio.memoryMode, radio.mode, radio.frequency], ["1", "3", "7", "0446000000"])
    }

    func testSessionReturnsToAPRSMode() throws {
        let radio = FakeTNC()
        radio.tnc = "1,0"; radio.display = "0"; radio.memoryMode = "0"; radio.mode = "0"; radio.frequency = KISSSession.frequency
        let session = KISSSession(port: radio)
        _ = try session.start()
        session.stop()
        try session.run { _ in }
        XCTAssertEqual(radio.tnc, "1,0")
    }

    func testSessionUsesBandBWhenTheRadioDoes() throws {
        for tnc in ["0,1", "1,1"] {
            let radio = FakeTNC()
            radio.tnc = tnc
            let session = KISSSession(port: radio)
            _ = try session.start()
            XCTAssertEqual(session.bandName, "B")
            XCTAssertTrue(radio.kiss)
            XCTAssertEqual(radio.frequency, KISSSession.frequency)
            session.stop()
            // The fake refuses TN until the band is out of DR mode, as the radio does.
            radio.memoryModeAllowsTNC = true
            try session.run { _ in }
            XCTAssertEqual(radio.tnc, tnc)
            XCTAssertEqual([radio.display, radio.memoryMode, radio.mode, radio.frequency], ["1", "3", "7", "0446000000"])
            XCTAssertFalse(radio.commands.contains { $0.contains(" 0,") && !$0.hasPrefix("TN ") || $0.hasSuffix(" 0") && $0 != "DL 0" },
                           "Band A was touched: \(radio.commands)")
        }
    }

    func testSessionExplainsTheWrongPortAndRestores() {
        let radio = FakeTNC()
        radio.kissOnOtherPort = true
        XCTAssertThrowsError(try KISSSession(port: radio).start()) { XCTAssertEqual($0 as? KISSError, .otherPort) }
        XCTAssertEqual(radio.tnc, "0,0")
        XCTAssertEqual(radio.frequency, "0446000000")
        XCTAssertTrue(radio.closed)
    }

    func testSessionWaitsForTheFirstAnswerOverBluetooth() throws {
        let radio = FakeTNC()
        radio.isBluetooth = true; radio.firstAnswerDelay = 3.5
        XCTAssertEqual(try KISSSession(port: radio).start(), me)
        XCTAssertEqual(radio.commands.filter { $0 == "ID" }.count, 1, "late answers must not pile up")
        XCTAssertTrue(radio.kiss)
    }

    func testSessionTriesAgainAfterOneRefusal() throws {
        let radio = FakeTNC()
        radio.kissRefusals = 1
        XCTAssertEqual(try KISSSession(port: radio).start(), me)
        XCTAssertTrue(radio.kiss)
    }

    func testSessionRefusalAndMissingCallsign() {
        let refusing = FakeTNC()
        refusing.kissRefusals = .max
        XCTAssertThrowsError(try KISSSession(port: refusing).start()) { XCTAssertEqual($0 as? KISSError, .refused("TN 2,0")) }
        XCTAssertEqual(refusing.memoryMode, "3")
        let unnamed = FakeTNC()
        unnamed.callsign = "NOCALL"
        XCTAssertThrowsError(try KISSSession(port: unnamed).start()) { XCTAssertEqual($0 as? KISSError, .noCallsign) }
        XCTAssertFalse(unnamed.commands.contains { $0.hasPrefix("TN ") || $0.hasPrefix("FQ 0,") })
    }

    // MARK: - Store and window

    @MainActor
    private func wait(_ what: String, until done: () -> Bool) async throws {
        for _ in 0..<150 where !done() { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(done(), what)
    }

    @MainActor
    func testWindowShowsMessagesAndSendsOnlyWhenAllowed() async throws {
        let radio = FakeTNC()
        let store = APRSStore(makePort: { _ in radio })
        store.start(portPath: "/dev/cu.usbmodemTest")
        try await wait("started") { store.phase == .on }
        XCTAssertEqual(store.callsign, "AI5OS-1")

        func hear(_ from: String, _ info: String) {
            radio.onAir = KISS.frame(APRSPacket.encode(source: APRSAddress(from)!, destination: APRSAddress("APRS")!,
                                                       path: [], info: Data(info.utf8)))
        }
        hear("W5KA-7", ":AI5OS-1  :Good morning{12")
        try await wait("message listed") { store.items.count == 1 }
        XCTAssertFalse(store.send("hello", to: "W5KA-7"))
        XCTAssertTrue(radio.sent.isEmpty, "Nothing may be sent until it is allowed")

        store.mayTransmit = true
        XCTAssertTrue(store.send("hello", to: "w5ka-7"))
        try await wait("handed to the radio") { radio.sent.count == 1 }
        XCTAssertFalse(store.send("hello", to: "not a call"))
        XCTAssertNotNil(store.errorMessage)
        store.errorMessage = nil

        if let path = ProcessInfo.processInfo.environment["APRS_SNAPSHOT"] {
            let host = NSHostingView(rootView: APRSMessagesView(portPath: "/dev/cu.usbmodemTest", radioInUse: false).environmentObject(store))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .seconds(1))
            let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: image)
            try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
            func dump(_ element: Any, _ depth: Int) {
                guard depth < 25, let item = element as? NSAccessibilityProtocol else { return }
                let parts = [item.accessibilityLabel(), item.accessibilityTitle(), item.accessibilityValue().map { "\($0)" }, item.accessibilityHelp()]
                    .compactMap { $0 }.filter { !$0.isEmpty }
                let actions = (item.accessibilityCustomActions() ?? []).map(\.name)
                print("AX " + String(repeating: " ", count: depth) + (item.accessibilityRole()?.rawValue ?? "-"), parts, actions)
                for child in item.accessibilityChildren() ?? [] { dump(child, depth + 1) }
            }
            dump(host, 0)
        }

        store.stop()
        try await wait("stopped") { store.phase == .off }
        XCTAssertEqual(store.items.map(\.state), [.stopped, .received])
        XCTAssertEqual(radio.frequency, "0446000000")
    }
}
