// BluetoothManagerTests.swift — Unit tests for BluetoothManager pure-logic helpers

import XCTest
@testable import TH_Programmer

final class BluetoothManagerTests: XCTestCase {

    nonisolated deinit {}

    // MARK: - BluetoothRadio.statusLabel

    func testStatusLabel_portPath() {
        let radio = BluetoothRadio(
            name: "TH-D75",
            addressString: "AA:BB:CC:DD:EE:FF",
            isConnected: true,
            portPath: "/dev/cu.TH-D75-SerialPort"
        )
        XCTAssertEqual(radio.statusLabel, "Ready — cu.TH-D75-SerialPort")
    }

    func testStatusLabel_connectedNoPort() {
        let radio = BluetoothRadio(
            name: "TH-D75",
            addressString: "AA:BB:CC:DD:EE:FF",
            isConnected: true,
            portPath: nil
        )
        XCTAssertEqual(radio.statusLabel, "Connected")
    }

    func testStatusLabel_directBluetoothPseudoPath() {
        let radio = BluetoothRadio(
            name: "TH-D75",
            addressString: "AA:BB:CC:DD:EE:FF",
            isConnected: true,
            portPath: THD75BluetoothLink.pseudoPath(for: "AA:BB:CC:DD:EE:FF")
        )
        XCTAssertEqual(radio.statusLabel, "Ready — direct Bluetooth")
    }

    func testPseudoPath_roundtrip() {
        let path = THD75BluetoothLink.pseudoPath(for: "AA:BB:CC:DD:EE:FF")
        XCTAssertEqual(path, "rfcomm://aa-bb-cc-dd-ee-ff")
        XCTAssertEqual(THD75BluetoothLink.address(fromPseudoPath: path), "aa-bb-cc-dd-ee-ff")
        XCTAssertNil(THD75BluetoothLink.address(fromPseudoPath: "/dev/cu.TH-D75"))
        XCTAssertNil(THD75BluetoothLink.address(fromPseudoPath: "rfcomm://"))
    }

    func testPseudoPath_isBluetoothPort() {
        XCTAssertTrue(SerialPort.isBluetoothPort("rfcomm://aa-bb-cc-dd-ee-ff"))
        XCTAssertTrue(SerialPort.isBluetoothPort("/dev/cu.TH-D75"))
        XCTAssertFalse(SerialPort.isBluetoothPort("/dev/cu.usbmodem1101"))
    }

    func testStatusLabel_notConnected() {
        let radio = BluetoothRadio(
            name: "TH-D75",
            addressString: "AA:BB:CC:DD:EE:FF",
            isConnected: false,
            portPath: nil
        )
        XCTAssertEqual(radio.statusLabel, "Not connected")
    }

    // MARK: - BluetoothRadio.id

    func testRadioID_equalsAddressString() {
        let radio = BluetoothRadio(
            name: "TH-D75",
            addressString: "11:22:33:44:55:66",
            isConnected: false,
            portPath: nil
        )
        XCTAssertEqual(radio.id, "11:22:33:44:55:66")
    }

    // MARK: - isSupportedRadioName

    func testSupportedName_THD75_uppercase() {
        XCTAssertTrue(BluetoothManager.isSupportedRadioName("TH-D75"))
    }

    func testSupportedName_THD74_uppercase() {
        XCTAssertTrue(BluetoothManager.isSupportedRadioName("TH-D74"))
    }

    func testSupportedName_THD75_noDash() {
        XCTAssertTrue(BluetoothManager.isSupportedRadioName("THD75"))
    }

    func testSupportedName_THD74_noDash() {
        XCTAssertTrue(BluetoothManager.isSupportedRadioName("THD74"))
    }

    func testSupportedName_lowercase() {
        XCTAssertTrue(BluetoothManager.isSupportedRadioName("th-d75 amateur transceiver"))
    }

    func testSupportedName_mixedCase() {
        XCTAssertTrue(BluetoothManager.isSupportedRadioName("Kenwood TH-D75A"))
    }

    func testSupportedName_CTR2_rejected() {
        XCTAssertFalse(BluetoothManager.isSupportedRadioName("CTR2 MIDI Controller"))
    }

    func testSupportedName_empty_rejected() {
        XCTAssertFalse(BluetoothManager.isSupportedRadioName(""))
    }

    func testSupportedName_unrelatedDevice_rejected() {
        XCTAssertFalse(BluetoothManager.isSupportedRadioName("AirPods Pro"))
    }

    // MARK: - portEntryMatches — keyword fallback

    func testPortMatch_keyword_THD75() {
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.TH-D75-SerialPort", deviceName: "", addressSuffix: ""))
    }

    func testPortMatch_keyword_THD75_noDash() {
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.THD75", deviceName: "", addressSuffix: ""))
    }

    func testPortMatch_keyword_THD74() {
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.TH-D74", deviceName: "", addressSuffix: ""))
    }

    func testPortMatch_keyword_THD74_noDash() {
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.THD74", deviceName: "", addressSuffix: ""))
    }

    // MARK: - portEntryMatches — device name slug

    func testPortMatch_nameSlug_exact() {
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.TH-D75A-SerialPort", deviceName: "TH-D75A", addressSuffix: ""))
    }

    func testPortMatch_nameSlug_withSpaces() {
        // Device name "Kenwood TH-D75" → slug "kenwood-th-d75"
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.Kenwood-TH-D75", deviceName: "Kenwood TH-D75", addressSuffix: ""))
    }

    func testPortMatch_nameSlug_caseInsensitive() {
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.th-d75-serialport", deviceName: "TH-D75", addressSuffix: ""))
    }

    // MARK: - portEntryMatches — address suffix

    func testPortMatch_addressSuffix() {
        // macOS sometimes names the port after the BT address
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.aa-bb-cc-dd-ee-ff", deviceName: "", addressSuffix: "AA-BB-CC-DD-EE-FF"))
    }

    func testPortMatch_addressSuffix_caseInsensitive() {
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "cu.AA-BB-CC-DD-EE-FF", deviceName: "", addressSuffix: "aa-bb-cc-dd-ee-ff"))
    }

    // MARK: - portEntryMatches — non-matching ports

    func testPortMatch_usbmodem_rejected() {
        XCTAssertFalse(BluetoothManager.portEntryMatches(
            "cu.usbmodem12345", deviceName: "", addressSuffix: ""))
    }

    func testPortMatch_SLAB_rejected() {
        XCTAssertFalse(BluetoothManager.portEntryMatches(
            "cu.SLAB_USBtoUART", deviceName: "", addressSuffix: ""))
    }

    func testPortMatch_Bluetooth_generic_rejected() {
        // A generic BT port with no radio-specific keyword should not match
        XCTAssertFalse(BluetoothManager.portEntryMatches(
            "cu.Bluetooth-PDA-Sync", deviceName: "", addressSuffix: ""))
    }

    func testPortMatch_emptyName_emptyAddr_noKeyword_rejected() {
        XCTAssertFalse(BluetoothManager.portEntryMatches(
            "cu.RandomDevice", deviceName: "", addressSuffix: ""))
    }

    // MARK: - portEntryMatches — prefix filtering is findPort's responsibility

    func testPortMatch_ttyPrefix_notProbed() {
        // portEntryMatches does NOT enforce the "cu." prefix — that guard lives in
        // findPort, which only passes entries that already start with "cu.".
        // A "tty.*" entry with a matching name slug WILL return true here; the
        // caller is responsible for pre-filtering to cu.* before calling this.
        XCTAssertTrue(BluetoothManager.portEntryMatches(
            "tty.TH-D75", deviceName: "TH-D75", addressSuffix: ""),
            "portEntryMatches matches on name slug regardless of cu./tty. prefix")
    }
}

/// A radio that stops taking data, as a TM-D750 has done with a menu list open.
final class BluetoothWriteLimitTests: XCTestCase {

    func testFinishedCallGivesItsResult() {
        let done = expectation(description: "done")
        DispatchQueue.global().async {
            XCTAssertEqual(THD75BluetoothLink.finish(within: 5) { 0 }, 0)
            XCTAssertEqual(THD75BluetoothLink.finish(within: 5) { -1 }, -1)
            done.fulfill()
        }
        wait(for: [done], timeout: 10)
    }

    func testStuckCallIsLeftAtTheLimit() {
        let release = DispatchSemaphore(value: 0)
        let done = expectation(description: "done")
        DispatchQueue.global().async {
            let started = Date()
            XCTAssertNil(THD75BluetoothLink.finish(within: 0.2) { release.wait(); return 0 })
            XCTAssertLessThan(Date().timeIntervalSince(started), 4)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        release.signal()
    }

    /// A TM-D750 can need this long for its first answer after a restart.
    func testLimitLeavesTimeForARestart() {
        XCTAssertGreaterThanOrEqual(THD75BluetoothLink.writeLimit, 30)
    }

    /// A stuck channel is reported closed late, when a new one may be open.
    func testClosingAnEarlierChannelLeavesTheNewOneAlone() {
        let old = NSObject(), new = NSObject()
        XCTAssertFalse(THD75BluetoothLink.concerns(old, current: new, currentIsOpen: true))
        XCTAssertTrue(THD75BluetoothLink.concerns(new, current: new, currentIsOpen: true))
        XCTAssertTrue(THD75BluetoothLink.concerns(old, current: new, currentIsOpen: false))
        XCTAssertTrue(THD75BluetoothLink.concerns(old, current: nil, currentIsOpen: false))
    }

    func testMessageSaysWhatToDo() {
        final class Stuck: RadioByteStream, @unchecked Sendable {
            var isBluetooth: Bool { true }
            func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
            func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
            func close() {}
            func flushInput() {}
            func isHealthy() -> Bool { true }
            func write(_ data: Data) throws { throw LinkError.notAccepting }
            func read(count: Int, timeout: TimeInterval) throws -> Data { Data() }
            func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data { Data() }
            func readLine(timeout: TimeInterval) throws -> String { "" }
        }
        XCTAssertThrowsError(try RadioIdentity.read(from: Stuck())) {
            XCTAssertEqual($0 as? RadioIdentityError, .notAccepting)
            XCTAssertTrue($0.localizedDescription.contains("leave it, then try again"))
            XCTAssertTrue($0.localizedDescription.hasSuffix("Nothing was read or written."))
        }
    }
}
