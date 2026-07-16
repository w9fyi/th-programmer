// CloneDownloadLiveTests.swift — Hardware-in-the-loop clone download over the
// unified Bluetooth link (rfcomm:// pseudo-port → THD75BluetoothLink).
//
// Requires a TH-D74/D75 paired, powered on, in NORMAL mode (not terminal
// mode, not already in clone mode). Downloads the full memory image.
//
// XCTest runs on the main thread and IOBluetooth delivers RFCOMM data on the
// main run loop, so the blocking clone protocol runs on a background queue
// while the test waits with XCTestExpectation (which pumps the run loop).

import XCTest
import IOBluetooth
@testable import TH_Programmer

final class CloneDownloadLiveTests: XCTestCase {

    nonisolated deinit {}

    func testFullDownload_overUnifiedLink() throws {
        guard let address = UnifiedLinkLiveTests.radioAddress() else {
            throw XCTSkip("No paired TH-D74/D75 found — radio off or not paired")
        }

        let pseudoPath = THD75BluetoothLink.pseudoPath(for: address)
        let done = expectation(description: "clone download complete")
        nonisolated(unsafe) var result: Result<MemoryMap, Error>?

        DispatchQueue.global(qos: .userInitiated).async {
            let conn = THD75Connection(portPath: pseudoPath)
            do {
                try conn.open()
                let map = try conn.download { progress in
                    if progress.current % 100 == 0 {
                        print("📻 Download progress: \(progress.current)/\(progress.total) blocks")
                    }
                }
                conn.close()
                result = .success(map)
            } catch {
                conn.close()
                result = .failure(error)
            }
            done.fulfill()
        }

        // Full image is 675 blocks over Bluetooth — allow plenty of time.
        wait(for: [done], timeout: 420.0)

        switch result {
        case .success(let map):
            XCTAssertEqual(map.raw.count, 172_800, "Full TH-D75 image expected")
            print("📻 Clone download over unified link OK — \(map.raw.count) bytes")
        case .failure(let error):
            XCTFail("Download failed: \(error.localizedDescription) — " +
                    "if the radio shows PC MODE, power-cycle it and re-run. " +
                    "Byte log: /tmp/thd75_swift.log")
        case nil:
            XCTFail("Download did not finish within timeout")
        }
    }
}
