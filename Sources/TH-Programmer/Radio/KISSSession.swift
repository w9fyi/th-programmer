// KISSSession.swift — Run a TM-D750 as a KISS TNC
//
// Checked on firmware 1.03 over the panel's USB-C port:
//   TN 2,b → TN 2,b, then the port carries KISS instead of commands
//   b is the data band, 0 for A or 1 for B. Menu 506 chooses it, and this uses
//   whichever is set, so the other band is left alone.
//   C0 FF C0 → leaves KISS with the TNC off, and commands work again
// If Menu 984 names another port, TN 2,b is still accepted but this port keeps
// answering commands. A band in DR mode refuses TN, and a band hidden by the
// single band display refuses every change, so both are changed first and put
// back afterwards.

import Foundation

enum KISSError: Error, LocalizedError, Equatable {
    case noCallsign
    case otherPort
    case refused(String)
    case notRestored

    var errorDescription: String? {
        switch self {
        case .noCallsign:
            return "The radio has no APRS callsign. Set it in Menu 500 on the radio, then try again."
        case .otherPort:
            return "The radio sends packets to a different port. In Menu 984 on the radio, choose the port this Mac is "
                + "connected to. For a cable in the front panel, that is USB (Panel). Without a cable, it is Bluetooth."
        case .refused(let command):
            return "The radio did not switch to packet mode (it refused \(command)). Turn off Direct Mode and any scan, leave the menu, then try again."
        case .notRestored:
            return "The radio may still be in packet mode. Turn it off and on, then check that the APRS band is where you want it."
        }
    }
}

final class KISSSession: @unchecked Sendable {

    static let frequency = "0144390000"

    private let port: any RadioByteStream
    private let lock = NSLock()
    private var queue: [Data] = []
    private var stopping = false
    /// The radio's data band: 0 for A, 1 for B. Read by `start`.
    private var band = "0"
    /// Commands that undo what `start` changed, in the order to send them.
    private var undo: [String] = []

    /// "A" or "B", known once `start` returns.
    var bandName: String { band == "1" ? "B" : "A" }

    init(port: any RadioByteStream) { self.port = port }

    nonisolated deinit {}

    // MARK: - Starting and leaving

    /// Put the radio in KISS mode and return its APRS callsign.
    func start() throws -> APRSAddress {
        try port.open(baudRate: 9600, hardwareFlowControl: false, twoStopBits: false)
        do {
            Thread.sleep(forTimeInterval: 0.3)
            port.flushInput()
            // A session that was cut off can leave the radio in KISS mode.
            try port.write(KISS.exit)
            Thread.sleep(forTimeInterval: 0.5)
            port.flushInput()
            try port.write(Data("\r".utf8))
            // Over Bluetooth the radio can hold its first answer for a while.
            try RadioIdentity.require(.tmd750, on: port,
                                      attempts: port.isBluetooth ? 1 : 3, timeout: port.isBluetooth ? 35 : 1)
            port.flushInput()

            let call = try ask("CS", "CS ")
            guard let call, call.uppercased() != "NOCALL", let me = APRSAddress(call) else { throw KISSError.noCallsign }
            try prepare()
            let kiss = "TN 2,\(band)"
            // Seen once on firmware 1.03: refused, then accepted moments later.
            var accepted = false
            for attempt in 0..<6 where !accepted {
                if attempt > 0 { Thread.sleep(forTimeInterval: 0.5) }
                accepted = try ask(kiss, "TN ") == "2,\(band)"
            }
            guard accepted else { throw KISSError.refused(kiss) }
            Thread.sleep(forTimeInterval: 0.3)
            if try ask("TN", "TN ") != nil { throw KISSError.otherPort }
            return me
        } catch {
            try? leave()
            port.close()
            throw error
        }
    }

    /// The data band on 144.390 MHz FM, remembering what was there.
    private func prepare() throws {
        guard let tnc = try ask("TN", "TN "), let band = tnc.last.map(String.init), ["0", "1"].contains(band) else {
            throw KISSError.refused("TN")
        }
        self.band = band
        let display = try ask("DL", "DL ")
        let memoryMode = try ask("VM \(band)", "VM \(band),")

        if display == "1" { try change("DL 0", undo: "DL 1") }
        if let memoryMode, memoryMode != "0" { try change("VM \(band),0", undo: "VM \(band),\(memoryMode)") }
        if let mode = try ask("MD \(band)", "MD \(band),"), mode != "0" {
            try change("MD \(band),0", undo: "MD \(band),\(mode)")
        }
        if let frequency = try ask("FQ \(band)", "FQ \(band),"), frequency != Self.frequency {
            try change("FQ \(band),\(Self.frequency)", undo: "FQ \(band),\(frequency)")
        }
        // APRS mode can only be put back once the band is as it was, so it goes last.
        if tnc.hasPrefix("1,") { undo.append("TN \(tnc)") }
    }

    private func change(_ command: String, undo reverse: String) throws {
        guard try ask(command, String(command.prefix(3))) != nil else { throw KISSError.refused(command) }
        undo.insert(reverse, at: 0)
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// Leave KISS mode and put the data band back.
    private func leave() throws {
        try port.write(KISS.exit)
        Thread.sleep(forTimeInterval: 0.5)
        port.flushInput()
        try port.write(Data("\r".utf8))
        var restored = false
        for _ in 0..<3 where !restored {
            guard let mode = try ask("TN", "TN ") else { continue }
            // Still in KISS mode, on another port: this port takes commands.
            if mode.hasPrefix("2") { _ = try ask("TN 0,\(band)", "TN ") } else { restored = true }
        }
        guard restored else { throw KISSError.notRestored }
        for command in undo {
            if try ask(command, String(command.prefix(3))) == nil { restored = false }
            Thread.sleep(forTimeInterval: 0.3)
        }
        undo = []
        guard restored else { throw KISSError.notRestored }
    }

    /// Send a command and return what follows `prefix` in its answer. Nil when
    /// the radio refuses ("N" or "?") or says nothing for a second.
    private func ask(_ command: String, _ prefix: String) throws -> String? {
        try port.write(Data((command + "\r").utf8))
        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline {
            let line = try port.readLine(timeout: max(0.05, deadline.timeIntervalSinceNow))
            if line == "N" || line == "?" { return nil }
            if line.hasPrefix(prefix) { return String(line.dropFirst(prefix.count)) }
        }
        return nil
    }

    // MARK: - Running

    /// Hand frames to `received` until `stop` is called, then restore the radio.
    func run(received: (Data) -> Void) throws {
        defer { port.close() }
        var decoder = KISS.Decoder()
        while true {
            lock.lock()
            let done = stopping, outgoing = queue
            queue = []
            lock.unlock()
            if done { break }
            for packet in outgoing { try port.write(KISS.frame(packet)) }
            for frame in decoder.receive(try port.readAvailable(maxCount: 512, timeout: 0.2)) { received(frame) }
        }
        try leave()
    }

    func send(_ packets: [Data]) {
        lock.withLock { if !stopping { queue += packets } }
    }

    /// Ask `run` to finish. Packets not yet handed to the radio are dropped.
    func stop() {
        lock.withLock { stopping = true; queue = [] }
    }
}
