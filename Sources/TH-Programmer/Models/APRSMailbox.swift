// APRSMailbox.swift — What to show and what to send as APRS packets arrive
//
// No radio access and no clock of its own: every call is given the time.
// `outgoing` packets are only produced while `mayTransmit` is true.

import Foundation

struct APRSMailbox: Sendable {

    struct Item: Identifiable, Equatable, Sendable {
        enum State: Equatable, Sendable {
            case received
            case waiting(tries: Int)
            case confirmed, rejected, noAnswer, stopped
        }
        let id: UUID
        let station: String
        let text: String
        let number: String?
        let time: Date
        var state: State
        fileprivate var nextTry: Date?

        var isIncoming: Bool { state == .received }
        var isWaiting: Bool { if case .waiting = state { return true } else { return false } }
    }

    struct Station: Identifiable, Equatable, Sendable {
        var id: String { call }
        let call: String
        var kind: String
        var time: Date
        var count: Int
    }

    enum Event: Equatable, Sendable {
        case message(from: String, text: String)
        case confirmed(by: String)
        case rejected(by: String)
        case noAnswer(from: String)
    }

    /// APZ marks software without an assigned identifier.
    static let destination = APRSAddress("APZTHP")!
    /// Seconds to wait after each try. Five tries, then give up.
    static let waits: [TimeInterval] = [30, 60, 120, 240, 120]

    let me: APRSAddress
    var path: [APRSAddress]
    var mayTransmit = false
    private(set) var items: [Item] = []
    private(set) var stations: [Station] = []
    private var seen: [String: Date] = [:]
    private var lastAck: [String: Date] = [:]

    init(me: APRSAddress, path: [APRSAddress]) {
        self.me = me
        self.path = path
    }

    // MARK: - Receiving

    mutating func receive(_ packet: APRSPacket, at now: Date) -> (events: [Event], outgoing: [Data]) {
        let packet = packet.unwrapped
        // A digipeater repeating us is not another station.
        guard packet.source != me.description else { return ([], []) }
        note(packet, at: now)
        guard let message = APRSMessage(info: packet.info) else { return ([], []) }

        switch message {
        case .ack(let to, let number):
            guard isMe(to) else { return ([], []) }
            return (settle(number, from: packet.source, as: .confirmed), [])
        case .reject(let to, let number):
            guard isMe(to) else { return ([], []) }
            return (settle(number, from: packet.source, as: .rejected), [])
        case .text(let to, let body, let number, let replyAck):
            guard isMe(to) else { return ([], []) }
            var events = replyAck.map { settle($0, from: packet.source, as: .confirmed) } ?? []
            let key = "\(packet.source)|\(number ?? "")|\(body)"
            // Digipeated copies and repeats would otherwise be listed again.
            // Without a number the same words may be sent again on purpose.
            let window: TimeInterval = number == nil ? 60 : 24 * 3600
            let isNew = seen[key].map { now.timeIntervalSince($0) > window } ?? true
            if isNew {
                seen[key] = now
                items.insert(Item(id: UUID(), station: packet.source, text: body, number: number,
                                  time: now, state: .received, nextTry: nil), at: 0)
                events.append(.message(from: packet.source, text: body))
            }
            guard mayTransmit, let number else { return (events, []) }
            // Confirm repeats too, since our last confirmation may have been
            // lost, but not every digipeated copy of the same transmission.
            if let last = lastAck[key], now.timeIntervalSince(last) < 15 { return (events, []) }
            lastAck[key] = now
            return (events, [encode(.ack(to: packet.source, number: number))])
        }
    }

    private func isMe(_ to: String) -> Bool { APRSAddress(to) == me }

    private mutating func note(_ packet: APRSPacket, at now: Date) {
        var station = Station(call: packet.source, kind: packet.kind, time: now, count: 1)
        if let index = stations.firstIndex(where: { $0.call == packet.source }) {
            station.count += stations.remove(at: index).count
        }
        stations.insert(station, at: 0)
        if stations.count > 200 { stations.removeLast() }
    }

    private mutating func settle(_ number: String, from station: String, as state: Item.State) -> [Event] {
        // An answer can arrive after we gave up, so look past waiting ones.
        guard let index = items.firstIndex(where: {
            $0.number == number && $0.station == station && !$0.isIncoming && $0.state != .confirmed && $0.state != .rejected
        }) else { return [] }
        items[index].state = state
        items[index].nextTry = nil
        return [state == .confirmed ? .confirmed(by: station) : .rejected(by: station)]
    }

    // MARK: - Sending

    mutating func send(_ text: String, to station: APRSAddress, number: String, at now: Date) -> [Data] {
        guard mayTransmit, APRSMessage.problem(with: text) == nil else { return [] }
        items.insert(Item(id: UUID(), station: station.description, text: text, number: number, time: now,
                          state: .waiting(tries: 1), nextTry: now + Self.waits[0]), at: 0)
        return [encode(.text(to: station.description, body: text, number: number, replyAck: nil))]
    }

    mutating func stopTrying(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].isWaiting else { return }
        items[index].state = .stopped
        items[index].nextTry = nil
    }

    mutating func stopAll() {
        for item in items where item.isWaiting { stopTrying(item.id) }
    }

    /// Send again what is due, and give up on what has had every try.
    mutating func tick(at now: Date) -> (events: [Event], outgoing: [Data]) {
        guard mayTransmit else { return ([], []) }
        var events: [Event] = [], outgoing: [Data] = []
        for index in items.indices {
            guard case .waiting(let tries) = items[index].state, let due = items[index].nextTry, due <= now else { continue }
            if tries >= Self.waits.count {
                items[index].state = .noAnswer
                items[index].nextTry = nil
                events.append(.noAnswer(from: items[index].station))
            } else {
                items[index].state = .waiting(tries: tries + 1)
                items[index].nextTry = now + Self.waits[tries]
                outgoing.append(encode(.text(to: items[index].station, body: items[index].text,
                                             number: items[index].number, replyAck: nil)))
            }
        }
        return (events, outgoing)
    }

    private func encode(_ message: APRSMessage) -> Data {
        APRSPacket.encode(source: me, destination: Self.destination, path: path, info: message.info)
    }
}
