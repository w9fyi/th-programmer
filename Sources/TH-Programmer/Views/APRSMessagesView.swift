// APRSMessagesView.swift — Read and send APRS messages through a TM-D750

import SwiftUI

struct APRSMessagesView: View {
    let portPath: String
    /// True while something else in the app is using the radio.
    let radioInUse: Bool
    @EnvironmentObject var aprs: APRSStore

    @State private var recipient = ""
    @State private var text = ""
    @FocusState private var focus: Field?

    private enum Field { case recipient, text }

    private var canSend: Bool {
        aprs.phase == .on && aprs.mayTransmit && !recipient.isEmpty && !text.isEmpty
    }

    private var remaining: Int { APRSMessage.maximumLength - text.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            controls
            composer
            messageList
            stationList
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(20)
        .alert("APRS", isPresented: Binding(get: { aprs.errorMessage != nil }, set: { if !$0 { aprs.errorMessage = nil } })) {
            Button("OK", role: .cancel) { aprs.errorMessage = nil }
        } message: {
            Text(aprs.errorMessage ?? "")
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                if aprs.phase == .on || aprs.phase == .stopping {
                    Button("Stop Receiving") { aprs.stop() }
                        .disabled(aprs.phase == .stopping)
                        .accessibilityHint("Puts the APRS band back where it was")
                } else {
                    Button("Start Receiving") { aprs.start(portPath: portPath) }
                        .disabled(aprs.phase == .starting || portPath.isEmpty || radioInUse)
                        .accessibilityHint("Puts the TM-D750’s APRS band, chosen in its Menu 506, on 144.390. This does not transmit.")
                }
                Text(aprs.status)
                    .foregroundStyle(.secondary)
            }
            Toggle("Allow transmitting", isOn: $aprs.mayTransmit)
                .accessibilityHint("Needed to send messages. While this is on, messages to you are also confirmed over the air automatically.")
            Text("While this is on, messages to you are confirmed over the air automatically.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("New Message")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            HStack {
                TextField("To callsign", text: $recipient)
                    .frame(width: 140)
                    .focused($focus, equals: .recipient)
                    .accessibilityLabel("To callsign")
                    .accessibilityHint("A callsign with an optional number, such as W5KA-7")
                TextField("Message", text: $text)
                    .focused($focus, equals: .text)
                    .accessibilityLabel("Message")
                    .accessibilityHint("Up to \(APRSMessage.maximumLength) characters")
                Text(remaining >= 0 ? "\(remaining) left" : "\(-remaining) too many")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(remaining >= 0 ? Color.secondary : Color.red)
                    .accessibilityLabel(remaining >= 0 ? "\(remaining) characters left" : "\(-remaining) characters too many")
                Button("Send") { send() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canSend)
                    .accessibilityHint(sendHint)
            }
            .textFieldStyle(.roundedBorder)
        }
    }

    private var sendHint: String {
        if aprs.phase != .on { return "Start receiving first" }
        if !aprs.mayTransmit { return "Turn on Allow transmitting first" }
        return "Transmits the message"
    }

    private var messageList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Messages")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if aprs.items.isEmpty {
                Text("No messages yet. They are kept until you quit the app.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
            } else {
                List(aprs.items) { item in
                    APRSMessageRow(item: item, reply: { reply(to: item.station) }, stopTrying: { aprs.stopTrying(item) })
                }
                .accessibilityLabel("Messages, newest first")
                .frame(minHeight: 120)
            }
        }
    }

    private var stationList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Stations Heard")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if aprs.stations.isEmpty {
                Text("No stations heard yet.")
                    .foregroundStyle(.secondary)
            } else {
                List(aprs.stations) { station in
                    HStack {
                        Text(station.call)
                        Spacer()
                        Text("\(station.kind), \(station.time.formatted(date: .omitted, time: .shortened))")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(station.call), \(station.kind), \(station.time.formatted(date: .omitted, time: .shortened)), heard \(station.count) time\(station.count == 1 ? "" : "s")")
                    .accessibilityAction(named: "Write Message") { reply(to: station.call) }
                    .contextMenu { Button("Write Message") { reply(to: station.call) } }
                }
                .accessibilityLabel("Stations heard, latest first")
                .frame(minHeight: 100)
            }
        }
    }

    private func reply(to station: String) {
        recipient = station
        focus = .text
    }

    private func send() {
        guard canSend, aprs.send(text, to: recipient) else { return }
        text = ""
        focus = .text
    }
}

/// Opens the messages window from the Radio menu. The window can be closed
/// while receiving; new messages are still announced.
struct APRSMessagesCommand: View {
    static let windowID = "aprs-messages"
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("APRS Messages") { openWindow(id: Self.windowID) }
            .keyboardShortcut("m", modifiers: [.command, .shift])
    }
}

private struct APRSMessageRow: View {
    let item: APRSMailbox.Item
    let reply: () -> Void
    let stopTrying: () -> Void

    private var time: String { item.time.formatted(date: .omitted, time: .shortened) }
    private var who: String { item.isIncoming ? "From \(item.station)" : "To \(item.station)" }

    private var state: String? {
        switch item.state {
        case .received: return nil
        case .waiting(let tries): return tries == 1 ? "waiting for confirmation" : "waiting for confirmation, sent \(tries) times"
        case .confirmed: return "confirmed"
        case .rejected: return "refused"
        case .noAnswer: return "no confirmation"
        case .stopped: return "stopped before it was confirmed"
        }
    }

    private var detail: String { [time, state].compactMap { $0 }.joined(separator: ", ") }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(who): \(item.text)")
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(who): \(item.text). \(detail)")
        .accessibilityActions {
            Button("Reply", action: reply)
            if item.isWaiting { Button("Stop Trying", action: stopTrying) }
        }
        .contextMenu {
            Button("Reply", action: reply)
            if item.isWaiting { Button("Stop Trying", action: stopTrying) }
        }
    }
}
