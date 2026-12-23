// BluetoothManager.swift — IOBluetooth discovery and connection for TH-D75 SPP

import Foundation
import IOBluetooth
import AppKit

// MARK: - Model

struct BluetoothRadio: Identifiable, Equatable {
    var id: String { addressString }
    var name: String
    var addressString: String
    var isConnected: Bool
    var portPath: String?       // /dev/cu.* once connected, nil until then

    var statusLabel: String {
        if let path = portPath {
            if THD75BluetoothLink.isPseudoPath(path) {
                return "Ready — direct Bluetooth"
            }
            return "Ready — \(URL(fileURLWithPath: path).lastPathComponent)"
        }
        return isConnected ? "Connected" : "Not connected"
    }
}

// MARK: - Manager

@MainActor
final class BluetoothManager: NSObject, ObservableObject {

    @Published private(set) var radios: [BluetoothRadio] = []
    @Published private(set) var isScanning = false
    @Published private(set) var scanStatus = ""
    @Published private(set) var connectStatus = ""

    private var inquiry: IOBluetoothDeviceInquiry?
    private var foundDevices: [IOBluetoothDevice] = []

    /// Called on the main thread when a paired TH-D74/75 comes in range and connects.
    var onRadioConnected: ((BluetoothRadio) -> Void)?

    /// The same for the reflector gateway, which shares this manager. Never
    /// called for a TM-D750.
    var onHandheldConnected: ((BluetoothRadio) -> Void)?

    /// The radios the reflector gateway can use.
    var handheldRadios: [BluetoothRadio] { Self.handhelds(in: radios) }

    nonisolated static func handhelds(in radios: [BluetoothRadio]) -> [BluetoothRadio] {
        radios.filter { RadioModel(bluetoothName: $0.name) != .tmd750 }
    }

    /// macOS can report one paired radio twice.
    nonisolated static func withoutRepeats(_ radios: [BluetoothRadio]) -> [BluetoothRadio] {
        var seen = Set<String>()
        return radios.filter { seen.insert($0.addressString.lowercased()).inserted }
    }

    private var connectNotification: IOBluetoothUserNotification?

    /// The TM-D750 is only listed for memory programming: the reflector
    /// gateway drives a TH-D74/D75's terminal mode.
    private let includesTMD750: Bool

    init(includesTMD750: Bool = false) {
        self.includesTMD750 = includesTMD750
        super.init()
    }

    nonisolated deinit {}

    private func isListed(_ device: IOBluetoothDevice) -> Bool {
        guard let model = RadioModel(bluetoothName: device.name ?? "") else { return false }
        return model == .handheld || includesTMD750
    }

    // MARK: - Public API

    /// Populate `radios` from already-paired devices. Call on appear.
    /// Falls back to checking /dev/ for existing BT serial ports if IOBluetooth
    /// returns nothing (common when TCC permission is invalidated by ad-hoc re-signing).
    func refreshPaired() {
        let allPaired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []

        let supported = allPaired.filter { isListed($0) }
        if !supported.isEmpty {
            connectStatus = "Found \(supported.count) paired radio\(supported.count == 1 ? "" : "s")"
            updateRadios(from: supported)
            return
        }

        // Fallback: IOBluetooth returned nothing. Check if /dev/cu.TH-D75 or similar
        // already exists (macOS creates it when the device is connected via System Settings).
        if let fallbackRadio = detectRadioFromDevPorts() {
            radios = [fallbackRadio]
            if fallbackRadio.portPath != nil {
                connectStatus = "Found \(fallbackRadio.name) via serial port (Bluetooth permission not needed)"
            } else {
                connectStatus = "IOBluetooth unavailable — pair and connect via System Settings \u{2192} Bluetooth"
            }
            return
        }

        if allPaired.isEmpty {
            connectStatus = "No paired devices found — pair your radio in System Settings \u{2192} Bluetooth"
        } else {
            let names = allPaired.map { $0.name ?? "(nil)" }
            connectStatus = "Found \(allPaired.count) paired device(s) but none matched TH-D74/D75: \(names.joined(separator: ", "))"
        }
        updateRadios(from: [])
    }

    /// Check /dev/ for existing TH-D74/D75 Bluetooth serial ports.
    /// This works even without IOBluetooth TCC permission.
    /// Uses system_profiler to get the real MAC address for direct RFCOMM.
    private func detectRadioFromDevPorts() -> BluetoothRadio? {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: "/dev") else {
            return nil
        }

        let btPort = entries.first { entry in
            guard entry.hasPrefix("cu.") else { return false }
            let lower = entry.lowercased()
            return lower.contains("th-d75") || lower.contains("thd75")
                || lower.contains("th-d74") || lower.contains("thd74")
        }

        guard let btPort else { return nil }
        let path = "/dev/\(btPort)"
        let name = btPort.contains("D75") || btPort.contains("d75") ? "TH-D75" : "TH-D74"

        // Try to get the real MAC address from system_profiler
        // (IOBluetooth TCC may be blocked by ad-hoc signing, but system_profiler works)
        let address = Self.macAddressFromSystemProfiler(radioName: name) ?? "detected-from-dev"

        return BluetoothRadio(
            name: name,
            addressString: address,
            isConnected: true,
            portPath: path
        )
    }

    /// Query system_profiler for the Bluetooth MAC address of a paired radio.
    nonisolated static func macAddressFromSystemProfiler(radioName: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        guard let data = try? pipe.fileHandleForReading.readDataToEndOfFile(),
              let output = String(data: data, encoding: .utf8) else {
            return nil
        }

        // Parse: look for radioName followed by "Address: XX:XX:XX:XX:XX:XX"
        let lines = output.components(separatedBy: "\n")
        var foundRadio = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(radioName) && trimmed.hasSuffix(":") {
                foundRadio = true
                continue
            }
            if foundRadio && trimmed.hasPrefix("Address:") {
                let addr = trimmed
                    .replacingOccurrences(of: "Address:", with: "")
                    .trimmingCharacters(in: .whitespaces)
                if addr.contains(":") && addr.count >= 17 {
                    return addr
                }
            }
            // Stop if we hit another device entry
            if foundRadio && !trimmed.hasPrefix("Address") && !trimmed.isEmpty
                && !trimmed.hasPrefix("Minor") && !trimmed.hasPrefix("RSSI")
                && !trimmed.hasPrefix("Services") && !trimmed.hasPrefix("Vendor")
                && !trimmed.hasPrefix("Product") && !trimmed.hasPrefix("Firmware")
                && !trimmed.hasPrefix(radioName) {
                break
            }
        }
        return nil
    }

    /// Register for IOBluetooth connection notifications so we detect a paired
    /// radio the moment it comes in range — no manual scan needed.
    func startMonitoringConnections() {
        guard connectNotification == nil else { return }
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(bluetoothDeviceConnected(_:device:))
        )
    }

    /// Scan the air for new devices (~10 s). Already-paired devices are also surfaced.
    func startScan() {
        guard !isScanning else { return }
        isScanning = true
        scanStatus = "Scanning…"
        foundDevices = []

        inquiry = IOBluetoothDeviceInquiry(delegate: self)
        inquiry?.inquiryLength = 10
        inquiry?.updateNewDeviceNames = true
        inquiry?.start()
    }

    func stopScan() {
        inquiry?.stop()
    }

    /// Open a Bluetooth connection to the device via the shared RFCOMM link.
    /// Returns the rfcomm:// pseudo-path on success, nil on failure.
    /// Radios detected only via /dev (no usable MAC) keep their serial path.
    func connect(_ radio: BluetoothRadio) async -> String? {
        guard radio.addressString != "detected-from-dev" else {
            // IOBluetooth unavailable (TCC) — fall back to the virtual serial port.
            return radio.portPath
        }

        connectStatus = "Opening Bluetooth connection…"
        let link = THD75BluetoothLink.shared(for: radio.addressString)

        // link.connect() blocks and sleeps between retries — run it off the
        // main thread so IOBluetooth can deliver events on the main run loop.
        let failure: String? = await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try link.connect()
                    cont.resume(returning: nil)
                } catch {
                    cont.resume(returning: error.localizedDescription)
                }
            }
        }

        updateRadios(from: activePairedDevices())

        if let failure {
            connectStatus = "Bluetooth connection failed: \(failure)"
            return nil
        }
        connectStatus = "Connected — direct Bluetooth"
        return THD75BluetoothLink.pseudoPath(for: radio.addressString)
    }

    // MARK: - Helpers

    /// The TM-D750 sometimes gives its processor board's name instead.
    private static func displayName(of device: IOBluetoothDevice) -> String {
        let name = device.name ?? "TH-D75"
        return RadioModel(bluetoothName: name) == .tmd750 ? "TM-D750" : name
    }

    nonisolated static func isSupportedRadio(_ device: IOBluetoothDevice) -> Bool {
        isSupportedRadioName(device.name ?? "")
    }

    /// Pure string test — exposed for unit testing.
    nonisolated static func isSupportedRadioName(_ name: String) -> Bool {
        RadioModel(bluetoothName: name) != nil
    }

    private func ioBluetoothDevice(for radio: BluetoothRadio) -> IOBluetoothDevice? {
        IOBluetoothDevice(addressString: radio.addressString)
    }

    private func activePairedDevices() -> [IOBluetoothDevice] {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.filter { isListed($0) }
    }

    private func updateRadios(from devices: [IOBluetoothDevice]) {
        radios = Self.withoutRepeats(devices.filter { isListed($0) }.map { device in
            let address = device.addressString ?? ""
            if let model = RadioModel(bluetoothName: device.name ?? "") {
                THD75BluetoothLink.setModel(model, for: address)
            }
            let portPath: String?
            if !address.isEmpty,
               Self.usesDirectLink(name: device.name ?? "", isConnected: device.isConnected()) {
                // Unified stack: connected radios are reachable via the
                // shared RFCOMM link, no virtual serial port needed.
                portPath = THD75BluetoothLink.pseudoPath(for: address)
            } else {
                portPath = findPort(for: device)
            }
            return BluetoothRadio(
                name: Self.displayName(of: device),
                addressString: address,
                isConnected: device.isConnected(),
                portPath: portPath
            )
        })
    }

    /// The TM-D750 is always used over the direct link, which opens on demand.
    /// Looking up a serial port for it would find a paired TH-D75's instead.
    nonisolated static func usesDirectLink(name: String, isConnected: Bool) -> Bool {
        isConnected || RadioModel(bluetoothName: name) == .tmd750
    }

    /// Find the /dev/cu.* path for a Bluetooth device by matching its name
    /// or address against the port filename.
    func findPort(for device: IOBluetoothDevice) -> String? {
        let devName = device.name ?? ""
        let addrSuffix = device.addressString?
            .replacingOccurrences(of: ":", with: "-")
            ?? ""

        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: "/dev") else {
            return nil
        }

        return entries.sorted()
            .first { entry in
                entry.hasPrefix("cu.") &&
                Self.portEntryMatches(entry, deviceName: devName, addressSuffix: addrSuffix)
            }
            .map { "/dev/\($0)" }
    }

    /// Pure string test — exposed for unit testing.
    nonisolated static func portEntryMatches(_ entry: String, deviceName: String, addressSuffix: String) -> Bool {
        let lower      = entry.lowercased()
        let nameSlug   = deviceName.replacingOccurrences(of: " ", with: "-").lowercased()
        let addrLower  = addressSuffix.lowercased()

        // Direct keyword match (radio name or address in port name)
        if !nameSlug.isEmpty && lower.contains(nameSlug)  { return true }
        if !addrLower.isEmpty && lower.contains(addrLower) { return true }
        // Generic Kenwood port keyword fallback
        return lower.contains("th-d75") || lower.contains("thd75")
            || lower.contains("th-d74") || lower.contains("thd74")
    }
}

// MARK: - IOBluetooth connect notification

extension BluetoothManager {
    /// Fires on the main thread when any Bluetooth device connects.
    /// Filtered to TH-D74/75 only; announces the radio via `onRadioConnected`.
    @objc nonisolated func bluetoothDeviceConnected(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        guard Self.isSupportedRadio(device) else { return }
        // This arrives on the main thread while registering, but on one of
        // IOBluetooth's own queues for later connections. The device is only
        // handed over, not used here again.
        nonisolated(unsafe) let device = device
        Task { @MainActor in
            guard isListed(device) else { return }
            updateRadios(from: activePairedDevices())
            // Unified stack: the radio is immediately reachable via the
            // shared RFCOMM link — no waiting for a virtual serial port.
            let address = device.addressString ?? ""
            let radio = BluetoothRadio(
                name: Self.displayName(of: device),
                addressString: address,
                isConnected: true,
                portPath: address.isEmpty
                    ? findPort(for: device)
                    : THD75BluetoothLink.pseudoPath(for: address)
            )
            onRadioConnected?(radio)
            if !Self.handhelds(in: [radio]).isEmpty { onHandheldConnected?(radio) }
        }
    }
}

// MARK: - IOBluetoothDeviceInquiryDelegate

extension BluetoothManager: IOBluetoothDeviceInquiryDelegate {

    nonisolated func deviceInquiryStarted(_ sender: IOBluetoothDeviceInquiry!) {
        Task { @MainActor in scanStatus = "Scanning for devices…" }
    }

    nonisolated func deviceInquiryDeviceFound(_ sender: IOBluetoothDeviceInquiry!,
                                              device: IOBluetoothDevice!) {
        guard let device, Self.isSupportedRadio(device) else { return }
        // Not guaranteed to arrive on the main thread; see above.
        nonisolated(unsafe) let found = device
        Task { @MainActor in
            if !foundDevices.contains(found) {
                foundDevices.append(found)
            }
            updateRadios(from: foundDevices + activePairedDevices())
            scanStatus = "Found \(radios.count) device(s)…"
        }
    }

    nonisolated func deviceInquiryComplete(_ sender: IOBluetoothDeviceInquiry!,
                                           error: IOReturn,
                                           aborted: Bool) {
        Task { @MainActor in
            isScanning = false
            // Merge scan results with already-paired devices
            let all = (foundDevices + activePairedDevices())
                .reduce(into: [String: IOBluetoothDevice]()) { dict, d in
                    if let addr = d.addressString { dict[addr] = d }
                }
                .values
            updateRadios(from: Array(all))
            scanStatus = radios.isEmpty ? "No supported radios found." :
                         "Found \(radios.count) device(s)."
        }
    }
}
