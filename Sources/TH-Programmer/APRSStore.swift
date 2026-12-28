// APRSStore.swift — APRS messaging through the TM-D750's KISS TNC

import AppKit
import SwiftUI

@MainActor
final class APRSStore: ObservableObject {

    enum Phase: Equatable { case off, starting, on, stopping }

    @Published private(set) var phase: Phase = .off
    @Published private(set) var status = "Not receiving."
    @Published private(set) var callsign = ""
    @Published private(set) var items: [APRSMailbox.Item] = []
    @Published private(set) var stations: [APRSMailbox.Station] = []
    @Published var errorMessage: String?

    /// Off each time the app opens, so nothing is sent until it is asked for.
    @Published var mayTransmit = false {
        didSet {
            mailbox?.mayTransmit = mayTransmit
            if !mayTransmit { mailbox?.stopAll() }
            publish()
        }
    }

    private var mailbox: APRSMailbox?
    private var session: KISSSession?
    private var timer: Timer?
    private var finished: DispatchSemaphore?

    /// The route set up for this home station: two digipeater hops.
    private static let path = [APRSAddress("WIDE2-2")!]
    private static let numberKey = "aprsMessageNumber"

    private let makePort: (String) -> any RadioByteStream

    init(makePort: @escaping (String) -> any RadioByteStream = { path in
        THD75BluetoothLink.address(fromPseudoPath: path).map { BluetoothLinkStream(address: $0) } ?? SerialPort(path: path)
    }) {
        self.makePort = makePort
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopBeforeQuitting() }
        }
    }

    // MARK: - Starting and stopping

    func start(portPath: String) {
        guard phase == .off else { return }
        phase = .starting
        status = SerialPort.isBluetoothPort(portPath) ? "Starting. Over Bluetooth this can take half a minute." : "Starting. This takes a few seconds."
        let session = KISSSession(port: makePort(portPath))
        let done = DispatchSemaphore(value: 0)
        self.session = session
        finished = done

        // Its own thread, because it blocks for as long as messages are on.
        Thread.detachNewThread { [weak self] in
            var failure: Error?
            do {
                let me = try session.start(), band = session.bandName
                Task { @MainActor in self?.started(as: me, on: band) }
                try session.run { frame in
                    guard let packet = APRSPacket(ax25: frame) else { return }
                    Task { @MainActor in self?.receive(packet) }
                }
            } catch {
                failure = error
            }
            done.signal()
            let problem = failure?.localizedDescription
            Task { @MainActor in self?.ended(problem) }
        }
    }

    func stop() {
        guard phase == .on || phase == .starting else { return }
        phase = .stopping
        status = "Stopping, and putting the APRS band back."
        session?.stop()
    }

    private func started(as me: APRSAddress, on band: String) {
        guard phase == .starting else { return }
        // Keep the list when stopping and starting again.
        if mailbox?.me != me { mailbox = APRSMailbox(me: me, path: Self.path) }
        mailbox?.mayTransmit = mayTransmit
        callsign = me.description
        phase = .on
        status = "Receiving on band \(band), 144.390, as \(me)."
        announce(status)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func ended(_ problem: String?) {
        timer?.invalidate(); timer = nil
        session = nil; finished = nil
        mailbox?.stopAll()
        publish()
        phase = .off
        status = problem == nil ? "Not receiving. The APRS band is back where it was." : "Not receiving."
        if let problem { errorMessage = problem } else { announce(status) }
    }

    /// The radio would otherwise be left in packet mode, ignoring commands.
    private func stopBeforeQuitting() {
        guard let session, let finished else { return }
        session.stop()
        _ = finished.wait(timeout: .now() + 8)
    }

    // MARK: - Messages

    /// True when the message was handed to the radio.
    func send(_ text: String, to station: String) -> Bool {
        guard phase == .on, mayTransmit, mailbox != nil else { return false }
        guard let address = APRSAddress(station) else {
            errorMessage = "“\(station)” is not a callsign. Use a callsign with an optional number, such as W5KA-7."
            return false
        }
        if let problem = APRSMessage.problem(with: text) { errorMessage = problem; return false }
        let packets = mailbox!.send(text, to: address, number: nextNumber(), at: Date())
        session?.send(packets)
        publish()
        announce("Sent to \(address). Waiting for confirmation.")
        return !packets.isEmpty
    }

    func stopTrying(_ item: APRSMailbox.Item) {
        mailbox?.stopTrying(item.id)
        publish()
        announce("Stopped trying.")
    }

    /// Kept between runs: a repeated number would look like an old message.
    private func nextNumber() -> String {
        let next = UserDefaults.standard.integer(forKey: Self.numberKey) % 999 + 1
        UserDefaults.standard.set(next, forKey: Self.numberKey)
        return String(next)
    }

    private func receive(_ packet: APRSPacket) {
        guard let result = mailbox?.receive(packet, at: Date()) else { return }
        finish(result)
    }

    private func tick() {
        guard phase == .on, let result = mailbox?.tick(at: Date()), !(result.events.isEmpty && result.outgoing.isEmpty) else { return }
        finish(result)
    }

    private func finish(_ result: (events: [APRSMailbox.Event], outgoing: [Data])) {
        session?.send(result.outgoing)
        publish()
        for event in result.events {
            switch event {
            case .message(let from, let text): announce("Message from \(from): \(text)")
            case .confirmed(let by): announce("\(by) got your message.")
            case .rejected(let by): announce("\(by) refused your message.")
            case .noAnswer(let from): announce("No confirmation from \(from).")
            }
        }
    }

    private func publish() {
        items = mailbox?.items ?? []
        stations = mailbox?.stations ?? []
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }
}
