// TerminalModeTests.swift — Finding any radio in Terminal Mode, and typing reflectors

import XCTest
@testable import TH_Programmer

final class TerminalModeTests: XCTestCase {

    nonisolated deinit {}

    private let d75 = BluetoothRadio(name: "TH-D75", addressString: "00-00-00-00-00-01", isConnected: false)
    private let d750 = BluetoothRadio(name: "TM-D750", addressString: "00-00-00-00-00-0a", isConnected: false)
    private let d75Path = "rfcomm://00-00-00-00-00-01", d750Path = "rfcomm://00-00-00-00-00-0a"

    private func plan(_ usb: [(port: String, answer: TerminalRadioFinder.USBAnswer)] = [], _ bluetooth: [BluetoothRadio] = [],
                      last: String? = nil) -> TerminalRadioFinder.Plan {
        TerminalRadioFinder.plan(usb: usb, bluetooth: bluetooth, lastUsed: last)
    }

    // MARK: - Which radio

    func testARadioThatSaysItIsInTerminalModeIsTriedFirst() {
        let found = plan([("/dev/a", .commands(.tmd750, gateway: 2))], [d75, d750], last: d75Path)
        XCTAssertEqual(found.candidates.map(\.path), [d750Path, d75Path])
        XCTAssertEqual(found.candidates.map(\.confirmed), [true, false])
        XCTAssertEqual(found.problems, [])
    }

    func testADirectModeD750IsLeftAloneAndExplained() {
        let found = plan([("/dev/a", .commands(.tmd750, gateway: 1))], [d750, d75])
        XCTAssertEqual(found.candidates.map(\.path), [d75Path])
        XCTAssertEqual(found.problems, ["The TM-D750 is not in Terminal Mode. Set Menu 650 to Terminal Mode on the radio."])
    }

    func testASilentUSBPortMayBeTheVoiceLink() {
        XCTAssertEqual(plan([("/dev/a", .silent)], [d75]).candidates.map(\.path), ["/dev/a", d75Path])
        XCTAssertEqual(plan([("/dev/a", .commands(.handheld, gateway: nil))], [d75]).candidates.map(\.path), [d75Path])
    }

    func testTheLastRadioThenConnectedOnesGoFirst() {
        XCTAssertEqual(plan([], [d75, d750], last: d750Path).candidates.map(\.path), [d750Path, d75Path])
        var near = d750; near.isConnected = true
        XCTAssertEqual(plan([], [d75, near]).candidates.map(\.path), [d750Path, d75Path])
        XCTAssertEqual(plan([], [d75, d750]).candidates.map(\.path), [d75Path, d750Path])
    }

    func testEveryDeadEndSaysWhatToDo() {
        XCTAssertEqual(plan().problems.count, 1)
        XCTAssertTrue(plan([("/dev/a", .commands(.tmd750, gateway: 2))]).problems[0].contains("Menu 934"))
        XCTAssertTrue(plan([("/dev/a", .unavailable)]).problems[0].contains("in use"))
        let confirmed = TerminalRadioCandidate(name: "TM-D750", path: d750Path, confirmed: true)
        XCTAssertTrue(TerminalRadioFinder.noAnswer(from: confirmed).contains("Menu 986"))
        XCTAssertGreaterThan(confirmed.patience, TerminalRadioCandidate(name: "TH-D75", path: d75Path).patience)
        XCTAssertEqual(TerminalRadioFinder.notReached(TerminalRadioCandidate(name: "the radio on USB", path: "/dev/a")),
                       "The radio on USB could not be opened.")
    }

    // MARK: - Choosing between radios

    func testOneRadioIsUsedWithoutAsking() {
        XCTAssertNil(TerminalRadioFinder.choices(plan([], [d75]).candidates, lastUsed: nil))
        XCTAssertNil(TerminalRadioFinder.choices([], lastUsed: d75Path))
        // A D750 in Direct Mode cannot be used, so it is no choice.
        XCTAssertNil(TerminalRadioFinder.choices(plan([("/dev/a", .commands(.tmd750, gateway: 1))], [d750, d75]).candidates, lastUsed: nil))
    }

    func testTwoRadiosKeepTheirNumbersAndReturnTakesTheLastUsed() throws {
        for last in [d75Path, d750Path] {
            let choices = try XCTUnwrap(TerminalRadioFinder.choices(plan([], [d750, d75], last: last).candidates, lastUsed: last))
            XCTAssertEqual(choices.radios.map(\.path), [d75Path, d750Path])
            XCTAssertEqual(choices.usual.path, last)
            XCTAssertEqual(choices.radios.map(choices.title), ["TH-D75, Bluetooth", "TM-D750, Bluetooth"])
        }
        let new = try XCTUnwrap(TerminalRadioFinder.choices(plan([], [d750, d75], last: "gone").candidates, lastUsed: "gone"))
        XCTAssertEqual(new.usual.path, d750Path)
    }

    func testTwoOfTheSameRadioCanBeToldApart() throws {
        let other = BluetoothRadio(name: "TH-D75", addressString: "00-00-00-00-00-02", isConnected: false)
        let choices = try XCTUnwrap(TerminalRadioFinder.choices(plan([("/dev/a", .silent)], [d75, other]).candidates, lastUsed: nil))
        XCTAssertEqual(choices.radios.map(choices.title), ["TH-D75 (00-01), Bluetooth", "TH-D75 (00-02), Bluetooth", "Radio on USB"])
        XCTAssertEqual(choices.radios.map(choices.name), ["TH-D75 (00-01)", "TH-D75 (00-02)", "Radio on USB"])
    }

    // MARK: - One choice for the whole app

    func testOnlyTheChosenRadioIsUsedForTerminalMode() {
        let chosen = TerminalRadioCandidate(name: "TH-D75", path: d75Path)
        let both = plan([], [d750, d75], last: d750Path).candidates
        XCTAssertEqual(TerminalRadioFinder.matching(chosen, in: both).map(\.path), [d75Path])
        XCTAssertEqual(TerminalRadioFinder.matching(chosen, in: plan([], [d750]).candidates), [], "never another radio")
        XCTAssertTrue(TerminalRadioFinder.chosenNotFound(chosen, problems: ["About the TM-D750."]).hasPrefix("TH-D75 was not found"))
    }

    func testARadioChosenByItsUSBPortMayCarryVoiceOverBluetooth() {
        let d750USB = TerminalRadioCandidate(name: "TM-D750", path: "/dev/a")
        let found = plan([("/dev/a", .commands(.tmd750, gateway: 2))], [d75, d750])
        XCTAssertEqual(TerminalRadioFinder.matching(d750USB, in: found.candidates).map(\.path), [d750Path])
        let d75USB = TerminalRadioCandidate(name: "TH-D75", path: "/dev/b")
        XCTAssertEqual(TerminalRadioFinder.matching(d75USB, in: plan([("/dev/b", .silent)], [d75, d750]).candidates).map(\.path), ["/dev/b"])
        let direct = plan([("/dev/a", .commands(.tmd750, gateway: 1))], [d75, d750])
        XCTAssertEqual(TerminalRadioFinder.matching(d750USB, in: direct.candidates), [])
        XCTAssertTrue(TerminalRadioFinder.chosenNotFound(d750USB, problems: direct.problems).contains("Set Menu 650"))
    }

    func testTheRadioMenuListsOneRadioToo() throws {
        XCTAssertNil(RadioChoices([], selected: nil))
        let cable = TerminalRadioCandidate(name: "TH-D75", path: "/dev/cu.usbmodem1")
        let air = TerminalRadioCandidate(name: "TH-D75", path: d75Path)
        XCTAssertEqual(RadioChoices([air], selected: nil)?.usual, air)
        let choices = try XCTUnwrap(RadioChoices([cable, air], selected: d75Path))
        XCTAssertEqual(choices.usual, air)
        XCTAssertEqual(choices.radios.map(choices.title), ["TH-D75, USB cable", "TH-D75, Bluetooth"])
    }

    /// The TM-D750 is listed first when it is connected, and used to be taken instead.
    @MainActor
    func testABluetoothSerialPortIsNeverSwappedForAnotherRadio() {
        let d75 = TerminalRadioCandidate(name: "TH-D75", path: d75Path), d750 = TerminalRadioCandidate(name: "TM-D750", path: d750Path)
        XCTAssertEqual(RadioStore.directPort(for: "/dev/cu.TH-D75", among: [d750, d75]), d75Path)
        XCTAssertNil(RadioStore.directPort(for: "/dev/cu.TH-D75", among: [d750]))
        XCTAssertNil(RadioStore.directPort(for: d75Path, among: [d750, d75]))
        XCTAssertNil(RadioStore.directPort(for: "/dev/cu.usbmodem1", among: [d750, d75]))
    }

    // MARK: - Asking over USB

    private final class Port: RadioByteStream, @unchecked Sendable {
        var answers: [String: String] = [:]
        private(set) var sent: [String] = []
        private var lines: [String] = []
        var isBluetooth: Bool { false }
        func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
        func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
        func close() {}
        func write(_ data: Data) throws {
            let command = String(decoding: data, as: UTF8.self)
            sent.append(command)
            if let answer = answers[command] { lines += ["$GPGGA,noise", answer] }
        }
        func read(count: Int, timeout: TimeInterval) throws -> Data { Data() }
        func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data { Data() }
        func readLine(timeout: TimeInterval) throws -> String { lines.isEmpty ? "" : lines.removeFirst() }
        func flushInput() {}
        func isHealthy() -> Bool { true }
    }

    func testAskingARadioOnlyReads() {
        let port = Port()
        port.answers = ["ID\r": "ID TM-D750", "GW\r": "GW 2"]
        XCTAssertEqual(TerminalRadioFinder.ask(port, timeout: 0.05), .commands(.tmd750, gateway: 2))
        XCTAssertEqual(port.sent, ["ID\r", "GW\r"])

        let handheld = Port()
        handheld.answers = ["ID\r": "ID TH-D75"]
        XCTAssertEqual(TerminalRadioFinder.ask(handheld, timeout: 0.05), .commands(.handheld, gateway: nil))
        XCTAssertEqual(handheld.sent, ["ID\r"], "GW means something else on some TH-D75 firmware")

        XCTAssertEqual(TerminalRadioFinder.ask(Port(), timeout: 0.05), .silent)
    }

    // MARK: - Losing the radio

    func testLosingTheRadioIsReported() throws {
        final class Modem: MMDVMTransport, @unchecked Sendable {
            var onStateChange: (@Sendable (MMDVMTransportState) -> Void)?
            var onDataReceived: (@Sendable (Data) -> Void)?
            func open(port: RadioSerialPort) throws { onStateChange?(.error("retrying")) }
            func close() { onStateChange?(.disconnected) }
            func send(_ data: Data) throws {}
            func setDTR(_ enabled: Bool) throws {}
        }
        let modem = Modem(), bridge = MMDVMBridge(transport: modem)
        let ready = expectation(description: "ready"), lost = expectation(description: "lost")
        bridge.onStateChange = {
            if $0 == .ready { ready.fulfill() }
            if case .error = $0 { lost.fulfill() }
        }
        try bridge.start(port: RadioSerialPort(path: "x", displayName: "x", transportKind: .unknown, score: 0))
        modem.onDataReceived?(MMDVMProtocol.buildFrame(command: MMDVMProtocol.getVersion, payload: Data([1]) + Data("Test".utf8)))
        wait(for: [ready], timeout: 3)
        modem.onStateChange?(.error("Bluetooth channel closed unexpectedly"))
        wait(for: [lost], timeout: 3)
        bridge.stop()
    }

    // MARK: - Typing a reflector

    func testReflectorsCanBeTypedInAnyUsualForm() {
        for (text, name) in [("REF030 C", "REF030 C"), ("ref30c", "REF030 C"), ("xrf-12-a", "XRF012 A"),
                             (" dcs001 z ", "DCS001 Z"), ("XLX 757 A", "XLX757 A")] {
            XCTAssertEqual(ReflectorTarget(text)?.name, name, text)
        }
        for text in ["", "REF", "REF030", "REF000 A", "REF1234 A", "ABC001 A", "REF030 CC", "REF030 1"] {
            XCTAssertNil(ReflectorTarget(text), text)
        }
        XCTAssertEqual(ReflectorTarget(ReflectorTarget(type: .xlx, number: 7, module: "B").name), ReflectorTarget(type: .xlx, number: 7, module: "B"))
    }
}
