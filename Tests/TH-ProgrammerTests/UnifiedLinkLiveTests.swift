// UnifiedLinkLiveTests.swift — Hardware-in-the-loop tests for the unified
// Bluetooth stack (THD75BluetoothLink + RFCOMMTransport).
//
// Requires a TH-D74/D75 paired with this Mac, powered on, in terminal mode
// (Menu 650 Reflector TERM Mode ON). Tests skip cleanly when no radio is
// reachable or when the test runner lacks macOS Bluetooth (TCC) permission.
//
// Note: XCTest runs on the main thread, and IOBluetooth delivers RFCOMM
// delegate callbacks on the main run loop — so all waiting must go through
// XCTestExpectation (which pumps the run loop), never a blocking wait.

import XCTest
import IOBluetooth
@testable import TH_Programmer

final class UnifiedLinkLiveTests: XCTestCase {

    nonisolated deinit {}

    /// Find the paired radio's MAC address, or nil when absent.
    static func radioAddress() -> String? {
        if let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice],
           let radio = paired.first(where: { BluetoothManager.isSupportedRadio($0) }),
           let addr = radio.addressString {
            return addr
        }
        return BluetoothManager.macAddressFromSystemProfiler(radioName: "TH-D75")
            ?? BluetoothManager.macAddressFromSystemProfiler(radioName: "TH-D74")
    }

    /// Connect via RFCOMMTransport (the MMDVM adapter over the shared link),
    /// probe with MMDVM GET_VERSION, and expect a version frame back.
    /// Also verifies the lease arbitration: while terminal mode holds the
    /// link, a clone/CAT stream cannot take it; after close, it can.
    func testMMDVMProbe_overUnifiedLink() throws {
        guard let address = Self.radioAddress() else {
            throw XCTSkip("No paired TH-D74/D75 found — radio off or not paired")
        }

        let transport = RFCOMMTransport(address: address)

        // Parse incoming MMDVM frames directly in the data callback
        // (delivered on the main run loop) and fulfill when version arrives.
        let versionReceived = expectation(description: "MMDVM version frame")
        versionReceived.assertForOverFulfill = false
        let state = ProbeState()
        transport.onDataReceived = { data in
            if let version = state.feed(data) {
                print("📻 Unified link MMDVM probe OK — firmware: \(version)")
                versionReceived.fulfill()
            }
        }

        // open() blocks between retries — run it off the main thread so the
        // main run loop stays free for IOBluetooth events (same rule as the app).
        let opened = expectation(description: "link open")
        nonisolated(unsafe) var openError: Error?
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try transport.open(port: transport.syntheticPort)
            } catch {
                openError = error
            }
            opened.fulfill()
        }
        wait(for: [opened], timeout: 60.0)

        if let openError {
            let msg = openError.localizedDescription
            if msg.lowercased().contains("permission") {
                throw XCTSkip("Bluetooth TCC permission denied for test runner: \(msg)")
            }
            XCTFail("Unified link connect failed: \(msg)")
            return
        }

        // While the MMDVM adapter holds the lease, the programming path must
        // be refused — this is the arbitration that replaces the old
        // releaseRFCOMMChannel() handoff.
        let cloneStream = BluetoothLinkStream(address: address)
        XCTAssertThrowsError(
            try cloneStream.open(baudRate: 9600, hardwareFlowControl: false, twoStopBits: false),
            "Clone stream must not steal the link while terminal mode holds it"
        )

        // Send GET_VERSION probes (spaced 1.5s apart, like MMDVMBridge does),
        // then pump the run loop until the version frame arrives.
        try transport.send(MMDVMProtocol.buildGetVersion())
        for delay in [1.5, 3.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                try? transport.send(MMDVMProtocol.buildGetVersion())
            }
        }
        wait(for: [versionReceived], timeout: 10.0)

        XCTAssertNotNil(state.version,
                        "No MMDVM version response — is the radio in terminal mode (Menu 650 ON)?")

        // Release the lease (channel stays connected) and confirm the clone
        // stream can now take it without reconnecting.
        transport.close()
        XCTAssertNoThrow(
            try cloneStream.open(baudRate: 9600, hardwareFlowControl: false, twoStopBits: false),
            "Clone stream should acquire the link after terminal mode releases it"
        )
        XCTAssertTrue(cloneStream.isHealthy(), "Channel should remain connected across lease change")
        cloneStream.close()
    }

    /// MMDVM parser state shared with the data callback (all access happens
    /// on the main run loop where IOBluetooth delivers data).
    private final class ProbeState: @unchecked Sendable {
        private let parser = MMDVMParser()
        private(set) var version: String?

        /// Feed bytes; returns the firmware version when first seen.
        func feed(_ data: Data) -> String? {
            for frame in parser.feed(data) {
                if case .version(let v) = frame, version == nil {
                    version = v
                    return v
                }
            }
            return nil
        }
    }
}
