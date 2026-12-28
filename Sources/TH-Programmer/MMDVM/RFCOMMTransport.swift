// RFCOMMTransport.swift — MMDVM transport over the shared TH-D75 Bluetooth link
//
// Streams MMDVM frames on the radio's RFCOMM channel 2 via THD75BluetoothLink,
// the process-wide owner of that channel. Because the link is shared with the
// programming/CAT path, connecting terminal mode no longer requires tearing
// down anyone else's channel — it just takes the link's lease.

import Foundation

/// Direct RFCOMM transport for MMDVM frame I/O with the TH-D75.
final class RFCOMMTransport: MMDVMTransport, @unchecked Sendable {

    // MARK: - MMDVMTransport Callbacks

    var onStateChange: (@Sendable (MMDVMTransportState) -> Void)?
    var onDataReceived: (@Sendable (Data) -> Void)?

    // MARK: - Configuration

    /// Bluetooth MAC address of the TH-D75.
    let address: String

    private let link: THD75BluetoothLink
    private let owner = "mmdvm-" + UUID().uuidString

    // MARK: - Init

    init(address: String) {
        self.address = address
        self.link = THD75BluetoothLink.shared(for: address)
    }

    // MARK: - MMDVMTransport

    /// Blocking (retries with backoff inside the link) — call from a
    /// background thread so the main run loop can service IOBluetooth events.
    func open(port: RadioSerialPort) throws {
        onStateChange?(.connecting("RFCOMM \(address)"))

        do {
            try link.lease(owner: owner)
            try link.connect(keepTrying: false)
        } catch {
            link.endLease(owner: owner)
            let message = error.localizedDescription
            onStateChange?(.error(message))
            throw MMDVMTransportError.deviceUnavailable(message)
        }

        link.flushInput()
        link.installTap { [weak self] data in
            self?.onDataReceived?(data)
        }
        link.setOnChannelClosed { [weak self] in
            self?.onStateChange?(.error("Bluetooth channel closed unexpectedly"))
        }

        onStateChange?(.connected("RFCOMM ch\(THD75BluetoothLink.channelID) \(address)"))
    }

    /// Releases the lease but keeps the RFCOMM channel connected so the
    /// programming/CAT path (or a reconnect) can reuse it instantly.
    func close() {
        link.endLease(owner: owner)
        onStateChange?(.disconnected)
    }

    func send(_ data: Data) throws {
        do {
            try link.write(data)
        } catch {
            throw MMDVMTransportError.writeFailed(error.localizedDescription)
        }
    }

    func setDTR(_ enabled: Bool) throws {
        // DTR is not applicable to RFCOMM — no-op.
    }

    // MARK: - Synthetic Port

    /// Create a synthetic RadioSerialPort for this RFCOMM connection.
    /// Used by MMDVMBridge's reconnect logic which stores `lastPort`.
    var syntheticPort: RadioSerialPort {
        RadioSerialPort(
            path: THD75BluetoothLink.pseudoPath(for: address),
            displayName: "Direct RFCOMM — \(address)",
            transportKind: .bluetoothSPP,
            score: 300  // highest priority
        )
    }
}
