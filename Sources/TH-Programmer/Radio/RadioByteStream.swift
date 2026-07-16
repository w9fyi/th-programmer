// RadioByteStream.swift — Byte-stream abstraction over USB serial and Bluetooth RFCOMM
//
// THD75Connection (clone protocol) and THD75LiveConnection (live CAT) are
// synchronous state machines that expect blocking, timed reads. This protocol
// lets them run unchanged over either transport:
//   - SerialPort        — POSIX termios on /dev/cu.* (USB cable)
//   - BluetoothLinkStream — the shared THD75BluetoothLink (direct RFCOMM ch2)
//
// Baud-rate and stop-bit parameters only have meaning for real UARTs; the
// Bluetooth implementation ignores them (RFCOMM is a plain byte pipe).

import Foundation

protocol RadioByteStream: AnyObject, Sendable {

    /// True when the underlying transport is Bluetooth (no real UART signals).
    var isBluetooth: Bool { get }

    /// Open the stream. For Bluetooth this acquires the link lease and
    /// connects the RFCOMM channel; baud parameters are ignored.
    func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws

    /// Reconfigure line settings. No-op over Bluetooth.
    func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws

    /// Close the stream. For Bluetooth this releases the lease but keeps the
    /// RFCOMM channel connected for the next consumer.
    func close()

    func write(_ data: Data) throws

    /// Read exactly `count` bytes, blocking up to `timeout` seconds total.
    func read(count: Int, timeout: TimeInterval) throws -> Data

    /// Read up to `maxCount` bytes within `timeout` seconds.
    /// Returns empty Data on timeout with nothing received.
    func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data

    /// Read one line (up to '\r' or '\n'), with timeout.
    func readLine(timeout: TimeInterval) throws -> String

    /// Discard any buffered receive bytes.
    func flushInput()

    /// Non-blocking, non-destructive health check.
    func isHealthy() -> Bool
}
