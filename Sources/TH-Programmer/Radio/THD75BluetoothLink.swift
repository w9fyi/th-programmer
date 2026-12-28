// THD75BluetoothLink.swift — Single shared owner of the TH-D75's RFCOMM channel
//
// The TH-D75 exposes one SPP service on RFCOMM channel 2, and that single
// channel carries BOTH the clone/CAT programming protocol and MMDVM
// terminal-mode frames — the radio decides how to interpret the bytes.
// The radio only supports one RFCOMM session at a time, so this class is the
// process-wide owner of that channel: one instance per radio address.
//
// Consumers take a lease (one at a time) and either:
//   - do blocking, timed reads against the internal buffer (clone/CAT), or
//   - install a tap to stream incoming bytes (MMDVM terminal mode).
//
// The channel stays connected across lease changes, so switching between
// managing the radio and terminal mode does not tear down Bluetooth.

import Foundation
import IOBluetooth

final class THD75BluetoothLink: NSObject, @unchecked Sendable {

    // MARK: - Registry (one link per radio address)

    private static let registryLock = NSLock()
    nonisolated(unsafe) private static var registry: [String: THD75BluetoothLink] = [:]

    static func shared(for address: String) -> THD75BluetoothLink {
        let key = normalizedAddress(address)
        registryLock.lock()
        defer { registryLock.unlock() }
        if let existing = registry[key] { return existing }
        let link = THD75BluetoothLink(address: address)
        registry[key] = link
        return link
    }

    /// IOBluetooth uses "aa-bb-cc-dd-ee-ff"; system_profiler uses colons.
    static func normalizedAddress(_ address: String) -> String {
        address.lowercased().replacingOccurrences(of: ":", with: "-")
    }

    // MARK: - Pseudo port path
    // Bluetooth radios appear in the port pickers as "rfcomm://<address>" so
    // the existing path-string plumbing (RadioStore.portPath etc.) still works.

    static let pseudoPathScheme = "rfcomm://"

    static func pseudoPath(for address: String) -> String {
        pseudoPathScheme + normalizedAddress(address)
    }

    static func address(fromPseudoPath path: String) -> String? {
        guard path.hasPrefix(pseudoPathScheme) else { return nil }
        let addr = String(path.dropFirst(pseudoPathScheme.count))
        return addr.isEmpty ? nil : addr
    }

    static func isPseudoPath(_ path: String) -> Bool {
        path.hasPrefix(pseudoPathScheme)
    }

    // Which model is at each address, noted when paired radios are listed.
    nonisolated(unsafe) private static var models: [String: RadioModel] = [:]

    static func setModel(_ model: RadioModel, for address: String) {
        registryLock.lock()
        defer { registryLock.unlock() }
        models[normalizedAddress(address)] = model
    }

    static func model(forAddress address: String) -> RadioModel {
        registryLock.lock()
        defer { registryLock.unlock() }
        return models[normalizedAddress(address)] ?? .handheld
    }

    static func model(forPseudoPath path: String) -> RadioModel {
        address(fromPseudoPath: path).map(model(forAddress:)) ?? .handheld
    }

    /// Human-readable name for a port path (pseudo or /dev).
    static func displayName(forPortPath path: String) -> String {
        if isPseudoPath(path) {
            return model(forPseudoPath: path) == .tmd750 ? "TM-D750 Bluetooth" : "TH-D75 Bluetooth (direct)"
        }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    // MARK: - Constants

    /// The TH-D75 serves SPP data on RFCOMM channel 2 (confirmed via d75link).
    static let channelID: BluetoothRFCOMMChannelID = 2

    static let maxConnectAttempts = 5

    // MARK: - State

    let address: String

    /// Guards rxBuffer, channel state, lease, tap, and closed-handler; also
    /// the condition blocked readers wait on.
    private let cond = NSCondition()
    private var rxBuffer = Data()
    private var isChannelOpen = false
    private var leaseOwner: String?
    private var tap: (@Sendable (Data) -> Void)?
    private var closedHandler: (@Sendable () -> Void)?
    private var device: IOBluetoothDevice?
    private var channel: IOBluetoothRFCOMMChannel?

    /// Channels let go of with a write stuck in them, until they are closed.
    private let abandoned = DispatchGroup()

    /// Serializes connect() so concurrent callers don't race the radio.
    private let connectLock = NSLock()

    private init(address: String) {
        self.address = address
        super.init()
    }

    // MARK: - Diagnostics

    private func log(_ message: String) { DiagnosticLog.write("[link \(address)] \(message)") }

    // MARK: - Lease

    /// Claim exclusive use of the byte stream. Throws if another consumer
    /// (e.g. terminal mode) currently holds it. Re-leasing with the same
    /// owner token is allowed (reconnect paths).
    func lease(owner: String) throws {
        cond.lock()
        defer { cond.unlock() }
        if let current = leaseOwner, current != owner {
            throw LinkError.busy(current)
        }
        leaseOwner = owner
    }

    /// Release the lease. The RFCOMM channel stays connected for the next
    /// consumer. Clears the tap/closed handler if this owner installed them.
    func endLease(owner: String) {
        cond.lock()
        defer { cond.unlock() }
        guard leaseOwner == owner else { return }
        leaseOwner = nil
        tap = nil
        closedHandler = nil
    }

    var currentLeaseOwner: String? {
        cond.lock()
        defer { cond.unlock() }
        return leaseOwner
    }

    // MARK: - Connect / Disconnect

    var isConnected: Bool {
        cond.lock()
        defer { cond.unlock() }
        return isChannelOpen && channel != nil
    }

    /// The channel to open. Fixed on the TH-D75; the TM-D750 is asked for the
    /// channel of its Serial Port service, since it isn't documented.
    private func serialChannel(of device: IOBluetoothDevice) -> BluetoothRFCOMMChannelID? {
        guard Self.model(forAddress: address) == .tmd750 else { return Self.channelID }
        func lookUp() -> BluetoothRFCOMMChannelID? {
            for record in (device.services as? [IOBluetoothSDPServiceRecord]) ?? [] {
                var id: BluetoothRFCOMMChannelID = 0
                if record.matchesUUID16(0x1101), record.getRFCOMMChannelID(&id) == kIOReturnSuccess { return id }
            }
            return nil
        }
        if let id = lookUp() { return id }
        log("asking for services: 0x\(String(format: "%08X", device.performSDPQuery(nil)))")
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.25)
            if let id = lookUp() { return id }
        }
        return nil
    }

    /// Open the ACL connection and the serial RFCOMM channel. Idempotent — returns
    /// immediately if already connected. Blocking (sleeps between retries):
    /// call from a background thread, never from the main thread (IOBluetooth
    /// needs the main run loop free to deliver events).
    ///
    /// - Parameter keepTrying: false gives up at once on a radio that can't be
    ///   reached at all, which already takes the Mac about 15 seconds.
    func connect(keepTrying: Bool = true) throws {
        connectLock.lock()
        defer { connectLock.unlock() }

        if isConnected { return }
        // The end of a stuck channel must not get mixed up with the new one.
        if abandoned.wait(timeout: .now() + 10) == .timedOut { log("the stuck channel is still closing") }

        guard let btDevice = IOBluetoothDevice(addressString: address) else {
            log("FATAL: invalid Bluetooth address")
            throw LinkError.invalidAddress(address)
        }

        log("=== connect() name=\(btDevice.name ?? "nil") paired=\(btDevice.isPaired()) ===")
        var lastError = "unknown error"

        // NEVER tear down an existing ACL — a second "connection completed"
        // event on the radio corrupts terminal-mode state. Open the ACL only
        // if absent, then retry RFCOMM with backoff.
        for attempt in 1...Self.maxConnectAttempts {
            if attempt > 1 {
                let delay = min(Double(1 << (attempt - 2)), 8.0)
                log("retry \(attempt)/\(Self.maxConnectAttempts) after \(delay)s")
                Thread.sleep(forTimeInterval: delay)
            }

            if !btDevice.isConnected() {
                let aclResult = btDevice.openConnection()
                log("attempt \(attempt): openConnection=0x\(String(format: "%08X", aclResult))")
                if aclResult != kIOReturnSuccess {
                    lastError = "ACL failed (0x\(String(format: "%08X", aclResult)))"
                    if !keepTrying { break }
                    continue
                }
                // Give macOS time to complete the ACL handshake.
                Thread.sleep(forTimeInterval: 2.0)
            }

            guard let channelID = serialChannel(of: btDevice) else {
                lastError = "the radio did not list its serial service"
                log("attempt \(attempt): \(lastError)")
                continue
            }

            var rfcommChannel: IOBluetoothRFCOMMChannel?
            let openResult = btDevice.openRFCOMMChannelSync(
                &rfcommChannel,
                withChannelID: channelID,
                delegate: self
            )
            log("attempt \(attempt): openRFCOMMChannelSync=0x\(String(format: "%08X", openResult))")

            if openResult == kIOReturnSuccess, let rfcommChannel {
                cond.lock()
                device = btDevice
                channel = rfcommChannel
                isChannelOpen = true
                rxBuffer.removeAll()
                cond.unlock()
                log("SUCCESS: RFCOMM ch\(channelID) open, MTU \(rfcommChannel.getMTU())")
                return
            }

            if openResult == IOReturn(kIOReturnNotPermitted) {
                // macOS TCC Bluetooth prompt may be showing — wait for Allow.
                lastError = "Bluetooth permission required — check macOS prompt"
                Thread.sleep(forTimeInterval: 2.0)
            } else if openResult == IOReturn(kIOReturnExclusiveAccess) {
                // Something else holds ch2 (e.g. macOS virtual serial port).
                lastError = "RFCOMM channel in exclusive use — close /dev/cu.TH-D75 users"
                Thread.sleep(forTimeInterval: 1.0)
            } else {
                lastError = "RFCOMM ch\(channelID) failed (0x\(String(format: "%08X", openResult)))"
            }
            log("attempt \(attempt): \(lastError)")
        }

        log("FAILED: \(lastError)")
        throw LinkError.connectFailed(lastError)
    }

    /// Fully close the RFCOMM channel (explicit user disconnect / app quit).
    /// Leaves the ACL up — macOS closes it when no channels remain.
    func disconnect() {
        cond.lock()
        let ch = channel
        channel = nil
        device = nil
        isChannelOpen = false
        cond.broadcast()
        cond.unlock()

        if let ch {
            _ = ch.close()
            ch.setDelegate(nil)
            log("disconnect(): channel closed")
        }
    }

    // MARK: - Tap (streaming consumers, e.g. MMDVM)

    /// While a tap is installed, incoming bytes are delivered to it directly
    /// and NOT buffered for blocking reads.
    func installTap(_ handler: (@Sendable (Data) -> Void)?) {
        cond.lock()
        tap = handler
        cond.unlock()
    }

    /// Called when the channel closes unexpectedly (radio off / out of range).
    func setOnChannelClosed(_ handler: (@Sendable () -> Void)?) {
        cond.lock()
        closedHandler = handler
        cond.unlock()
    }

    // MARK: - Write

    func write(_ data: Data) throws {
        cond.lock()
        guard isChannelOpen, let ch = channel else {
            cond.unlock()
            throw LinkError.notConnected
        }
        cond.unlock()

        let mtu = Int(ch.getMTU())
        let chunkSize = mtu > 0 ? mtu : 512
        let bytes = [UInt8](data)
        var offset = 0
        while offset < bytes.count {
            let chunk = Array(bytes[offset..<min(offset + chunkSize, bytes.count)])
            let started = Date()
            nonisolated(unsafe) let channel = ch
            let result = Self.finish(within: Self.writeLimit) {
                var chunk = chunk
                return channel.writeSync(&chunk, length: UInt16(chunk.count))
            }
            let seconds = Date().timeIntervalSince(started)
            if seconds > 2 { log("write took \(Int(seconds)) s") }
            guard let result else {
                abandon(ch)
                throw LinkError.notAccepting
            }
            guard result == kIOReturnSuccess else {
                throw LinkError.writeFailed(result)
            }
            offset += chunk.count
        }
    }

    /// How long the radio may hold up one write. A TM-D750 has twice taken no
    /// data, both times with a menu list open, though it has also worked with
    /// one open. macOS alone waits about 76 seconds.
    /// After a restart it can need more than 20 seconds, so don't go far below this.
    static let writeLimit: TimeInterval = 35

    /// Run a blocking call, but stop waiting for it after `limit` seconds.
    /// Returns nil then; the call itself ends later, on its own thread.
    static func finish(within limit: TimeInterval, _ work: @escaping @Sendable () -> IOReturn) -> IOReturn? {
        // IOBluetooth needs the main run loop, so never hold it up for another thread.
        if Thread.isMainThread { return work() }
        final class Outcome: @unchecked Sendable { var result: IOReturn? }
        let outcome = Outcome()
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            outcome.result = work()
            done.signal()
        }
        return done.wait(timeout: .now() + limit) == .success ? outcome.result : nil
    }

    /// Let go of a channel with a write still stuck in it. Closing it can wait
    /// for that write, so it happens on another thread. On a TM-D750 the whole
    /// connection goes: twice, a new channel on the old one was lost in seconds.
    private func abandon(_ stuck: IOBluetoothRFCOMMChannel) {
        cond.lock()
        let current = channel === stuck
        let connection = current && Self.model(forAddress: address) == .tmd750 ? device : nil
        if current {
            channel = nil
            device = nil
            isChannelOpen = false
            cond.broadcast()
        }
        let handler = current ? closedHandler : nil
        cond.unlock()
        log("write not accepted; dropping the channel")
        nonisolated(unsafe) let stuck = stuck
        nonisolated(unsafe) let device = connection
        DispatchQueue.global(qos: .utility).async(group: abandoned) {
            handler?()
            stuck.setDelegate(nil)
            if let device { self.log("closeConnection=0x\(String(format: "%08X", device.closeConnection()))") }
            _ = stuck.close()
            self.log("the stuck channel is closed")
        }
    }

    /// Whether the news that `closed` has closed is about the channel in use.
    /// For a stuck channel it can come more than a minute late.
    static func concerns(_ closed: AnyObject?, current: AnyObject?, currentIsOpen: Bool) -> Bool {
        current == nil || closed === current || !currentIsOpen
    }

    // MARK: - Blocking reads (buffered consumers, e.g. clone/CAT)

    /// Read exactly `count` bytes, blocking up to `timeout` seconds.
    func read(count: Int, timeout: TimeInterval) throws -> Data {
        let deadline = Date().addingTimeInterval(timeout)
        cond.lock()
        defer { cond.unlock() }
        while rxBuffer.count < count {
            guard isChannelOpen else { throw SerialError.portDied }
            if !cond.wait(until: deadline) {
                throw SerialError.timeout(rxBuffer.count, count)
            }
        }
        let out = Data(rxBuffer.prefix(count))
        rxBuffer.removeFirst(count)
        return out
    }

    /// Read up to `maxCount` bytes; waits up to `timeout` for the first byte,
    /// then returns whatever is buffered. Empty Data on timeout.
    func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data {
        let deadline = Date().addingTimeInterval(timeout)
        cond.lock()
        defer { cond.unlock() }
        while rxBuffer.isEmpty {
            guard isChannelOpen else { throw SerialError.portDied }
            if !cond.wait(until: deadline) { return Data() }
        }
        let n = min(maxCount, rxBuffer.count)
        let out = Data(rxBuffer.prefix(n))
        rxBuffer.removeFirst(n)
        return out
    }

    /// Read one line up to '\r' or '\n' (terminator consumed, not returned).
    func readLine(timeout: TimeInterval) throws -> String {
        let deadline = Date().addingTimeInterval(timeout)
        cond.lock()
        defer { cond.unlock() }
        var result = Data()
        while true {
            while rxBuffer.isEmpty {
                guard isChannelOpen else { throw SerialError.portDied }
                if !cond.wait(until: deadline) {
                    // Timeout — same behavior as SerialPort.readLine: return
                    // what we have (possibly empty).
                    return String(data: result, encoding: .ascii) ?? ""
                }
            }
            let byte = rxBuffer.removeFirst()
            if byte == 0x0D || byte == 0x0A {
                return String(data: result, encoding: .ascii) ?? ""
            }
            result.append(byte)
        }
    }

    func flushInput() {
        cond.lock()
        rxBuffer.removeAll()
        cond.unlock()
    }

    func isHealthy() -> Bool {
        cond.lock()
        let open = isChannelOpen
        let dev = device
        cond.unlock()
        guard open else { return false }
        return dev?.isConnected() ?? false
    }
}

// MARK: - IOBluetoothRFCOMMChannelDelegate

extension THD75BluetoothLink: IOBluetoothRFCOMMChannelDelegate {

    func rfcommChannelData(
        _ rfcommChannel: IOBluetoothRFCOMMChannel!,
        data dataPointer: UnsafeMutableRawPointer!,
        length dataLength: Int
    ) {
        guard let dataPointer, dataLength > 0 else { return }
        let data = Data(bytes: dataPointer, count: dataLength)

        cond.lock()
        let currentTap = tap
        if currentTap == nil {
            rxBuffer.append(data)
            cond.broadcast()
        }
        cond.unlock()

        currentTap?(data)
    }

    func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        cond.lock()
        guard Self.concerns(rfcommChannel, current: channel, currentIsOpen: channel?.isOpen() ?? false) else {
            cond.unlock()
            log("rfcommChannelClosed for an earlier channel, ignored")
            return
        }
        let wasOpen = isChannelOpen
        isChannelOpen = false
        channel = nil
        let handler = closedHandler
        cond.broadcast()
        cond.unlock()

        log("rfcommChannelClosed (wasOpen=\(wasOpen))")
        if wasOpen {
            handler?()
        }
    }
}

// MARK: - Per-consumer stream adapter

/// RadioByteStream adapter over the shared link. Each consumer creates its
/// own instance; open() takes the lease (with a unique owner token) and
/// close() releases it, so two consumers can't interleave bytes — mirroring
/// the TIOCEXCL exclusivity of the USB serial path.
final class BluetoothLinkStream: RadioByteStream, @unchecked Sendable {

    private let link: THD75BluetoothLink
    private let owner = "stream-" + UUID().uuidString

    init(link: THD75BluetoothLink) {
        self.link = link
    }

    convenience init(address: String) {
        self.init(link: THD75BluetoothLink.shared(for: address))
    }

    var isBluetooth: Bool { true }

    func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {
        try link.lease(owner: owner)
        do {
            try link.connect()
        } catch {
            link.endLease(owner: owner)
            throw error
        }
        // Discard stale bytes from a previous consumer's session.
        link.flushInput()
    }

    func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {
        // RFCOMM has no line settings — nothing to do.
    }

    func close() {
        link.endLease(owner: owner)
    }

    /// Close the channel too. The TM-D750 restarts after a session, so its
    /// connection can't be reused. Call before `close()`.
    func disconnect() { link.disconnect() }

    func write(_ data: Data) throws { try link.write(data) }

    func read(count: Int, timeout: TimeInterval) throws -> Data {
        try link.read(count: count, timeout: timeout)
    }

    func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data {
        try link.readAvailable(maxCount: maxCount, timeout: timeout)
    }

    func readLine(timeout: TimeInterval) throws -> String {
        try link.readLine(timeout: timeout)
    }

    func flushInput() { link.flushInput() }

    func isHealthy() -> Bool { link.isHealthy() }
}

// MARK: - Errors

enum LinkError: Error, LocalizedError {
    case invalidAddress(String)
    case connectFailed(String)
    case notConnected
    case writeFailed(IOReturn)
    case notAccepting
    case busy(String)

    var errorDescription: String? {
        switch self {
        case .invalidAddress(let addr):
            return "Invalid Bluetooth address: \(addr)"
        case .connectFailed(let detail):
            return "Bluetooth connection failed: \(detail)"
        case .notConnected:
            return "Bluetooth link is not connected"
        case .writeFailed(let code):
            return "Bluetooth write failed (0x\(String(format: "%08X", code)))"
        case .notAccepting:
            return "The radio is connected by Bluetooth, but is not accepting data. "
                + "If a menu or a list is open on the radio, leave it, then try again."
        case .busy(let owner):
            return "Bluetooth link is in use (\(owner.hasPrefix("mmdvm") ? "terminal mode active — disconnect it first" : "another radio operation is running"))"
        }
    }
}
