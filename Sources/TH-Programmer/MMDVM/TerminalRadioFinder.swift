// TerminalRadioFinder.swift — Find whichever radio is in Terminal Mode
//
// A Kenwood in Terminal Mode speaks MMDVM on the port its menu names, and stops
// taking commands there. So a USB port that answers `ID` is not the voice link,
// and one that stays silent may be. Nothing here changes a radio's settings.

import Foundation

struct TerminalRadioCandidate: Equatable, Sendable {
    let name: String
    /// A /dev path, or the pseudo path of a direct Bluetooth link.
    let path: String
    /// The radio itself said that it is in Terminal Mode.
    var confirmed = false

    var isBluetooth: Bool { THD75BluetoothLink.isPseudoPath(path) }

    /// Which kind of radio it is, if its name says so.
    var model: RadioModel? { RadioModel(bluetoothName: name) }

    /// How it is reached, for the user.
    var connection: String { isBluetooth || SerialPort.isBluetoothPort(path) ? "Bluetooth" : "USB cable" }

    /// How long to wait for the modem to answer. Over Bluetooth a TM-D750 can
    /// hold its first answer for 20 seconds or more after a restart.
    var patience: TimeInterval {
        guard isBluetooth, name.contains("TM-D750") else { return 10 }
        return confirmed ? 75 : 30
    }
}

/// The radios to choose from, and the one that Return picks.
struct RadioChoices: Equatable, Sendable {
    let radios: [TerminalRadioCandidate]
    let usual: TerminalRadioCandidate

    /// Every radio in a fixed order, so that each keeps its number from one
    /// time to the next. Nil if there is none.
    init?(_ radios: [TerminalRadioCandidate], selected: String?) {
        guard let first = radios.first else { return nil }
        self.radios = radios.sorted { ($0.name.lowercased(), $0.path) < ($1.name.lowercased(), $1.path) }
        usual = radios.first { $0.path == selected } ?? first
    }

    /// The name alone, with the end of the address if two radios share it.
    func name(of radio: TerminalRadioCandidate) -> String {
        guard radio.isBluetooth else { return radio.name.hasPrefix("the ") ? "Radio on USB" : radio.name }
        let twins = radios.filter { $0.name == radio.name && $0.isBluetooth }.count > 1
        return radio.name + (twins ? " (\(radio.path.suffix(5)))" : "")
    }

    func title(of radio: TerminalRadioCandidate) -> String {
        let name = name(of: radio)
        return name.hasSuffix("USB") ? name : "\(name), \(radio.connection)"
    }
}

enum TerminalRadioFinder {

    enum USBAnswer: Equatable, Sendable {
        /// No answer to commands, as in Terminal Mode.
        case silent
        /// Answers commands. `gateway` is its Menu 650, where it can be asked.
        case commands(RadioModel, gateway: Int?)
        /// The port could not be opened.
        case unavailable
    }

    struct Plan: Equatable {
        var candidates: [TerminalRadioCandidate] = []
        var problems: [String] = []
    }

    static let terminalMode = 2

    static func plan(usb: [(port: String, answer: USBAnswer)], bluetooth: [BluetoothRadio], lastUsed: String?) -> Plan {
        var plan = Plan()
        var confirmed = false, excluded = false
        for (port, answer) in usb {
            switch answer {
            case .silent:
                plan.candidates.append(TerminalRadioCandidate(name: "the radio on USB", path: port))
            case .commands(.tmd750, gateway: terminalMode?):
                confirmed = true
            case .commands(.tmd750, gateway: _?):
                excluded = true
                plan.problems.append("The TM-D750 is not in Terminal Mode. Set Menu 650 to Terminal Mode on the radio.")
            case .commands:
                break
            case .unavailable:
                plan.problems.append("The radio’s USB port is in use. Stop Live Control or any download first.")
            }
        }

        var radios: [TerminalRadioCandidate] = []
        var connected = Set<String>()
        for radio in bluetooth {
            let isD750 = RadioModel(bluetoothName: radio.name) == .tmd750
            if isD750, excluded { continue }
            let path: String
            if radio.addressString.isEmpty || radio.addressString == "detected-from-dev" {
                guard let port = radio.portPath else { continue }
                path = port
            } else {
                path = THD75BluetoothLink.pseudoPath(for: radio.addressString)
            }
            if radio.isConnected { connected.insert(path) }
            radios.append(TerminalRadioCandidate(name: radio.name, path: path, confirmed: isD750 && confirmed))
        }
        func rank(_ radio: TerminalRadioCandidate) -> Int {
            radio.confirmed ? 0 : radio.path == lastUsed ? 1 : connected.contains(radio.path) ? 2 : 3
        }
        // sorted(by:) is stable, so equal radios keep the Mac's order.
        plan.candidates += radios.sorted { rank($0) < rank($1) }

        if confirmed, !radios.contains(where: \.confirmed) {
            plan.problems.append("The TM-D750 is in Terminal Mode, but it is not paired with this Mac. Pair it in Menu 934.")
        }
        if plan.candidates.isEmpty, plan.problems.isEmpty {
            plan.problems.append("No radio found. Pair one with this Mac by Bluetooth, or connect it by USB.")
        }
        return plan
    }

    // MARK: - Choosing between radios

    /// What to ask when several could be used. Return picks the last used, if it is there.
    static func choices(_ candidates: [TerminalRadioCandidate], lastUsed: String?) -> RadioChoices? {
        candidates.count > 1 ? RadioChoices(candidates, selected: lastUsed) : nil
    }

    /// The candidates that are the radio chosen in the Radio menu, and no
    /// other. One chosen by its USB port may carry its voice over Bluetooth, as
    /// a TM-D750 always does, so there the model decides.
    static func matching(_ chosen: TerminalRadioCandidate, in candidates: [TerminalRadioCandidate]) -> [TerminalRadioCandidate] {
        if let exact = candidates.first(where: { $0.path == chosen.path }) { return [exact] }
        guard !chosen.isBluetooth, let model = chosen.model else { return [] }
        return candidates.filter { $0.isBluetooth && $0.model == model }
    }

    /// What to tell the user when the chosen radio is not among the candidates.
    static func chosenNotFound(_ chosen: TerminalRadioCandidate, problems: [String]) -> String {
        if chosen.model == .tmd750, !problems.isEmpty { return problems.joined(separator: " ") }
        return "\(chosen.name) was not found in Terminal Mode. Check Menu 650 on the radio, or choose another radio with Shift-Command-K."
    }

    /// What to tell the user when a radio could be reached but its modem said nothing.
    static func noAnswer(from radio: TerminalRadioCandidate) -> String {
        if radio.confirmed {
            return "The TM-D750 is in Terminal Mode, but not over Bluetooth. Set Menu 986 to Bluetooth on the radio."
        }
        return "\(sentenceStart(radio.name)) did not answer as a Terminal Mode radio. Check Menu 650 on the radio"
            + (radio.name.contains("TM-D750") ? ", and that Menu 986 is set to Bluetooth." : ".")
    }

    static func notReached(_ radio: TerminalRadioCandidate) -> String {
        radio.isBluetooth
            ? "\(sentenceStart(radio.name)) could not be reached by Bluetooth. Check that it is on, nearby and paired."
            : "\(sentenceStart(radio.name)) could not be opened."
    }

    private static func sentenceStart(_ name: String) -> String {
        name.hasPrefix("the ") ? "T" + name.dropFirst() : "The " + name
    }

    // MARK: - Asking over USB

    static func ask(port path: String) async -> USBAnswer {
        await Task.detached(priority: .userInitiated) { askOnce(port: path) }.value
    }

    private static func askOnce(port path: String) -> USBAnswer {
        let port = SerialPort(path: path)
        guard (try? port.open(baudRate: 9600, hardwareFlowControl: false, twoStopBits: false)) != nil else { return .unavailable }
        defer { port.close() }
        Thread.sleep(forTimeInterval: 0.3)
        port.flushInput()
        return ask(port)
    }

    static func ask(_ port: any RadioByteStream, timeout: TimeInterval = 1) -> USBAnswer {
        guard let model = try? RadioIdentity.read(from: port, attempts: 2, timeout: timeout) else { return .silent }
        // Only the TM-D750: some TH-D75 firmware uses GW for something else.
        guard model == .tmd750, (try? port.write(Data("GW\r".utf8))) != nil else { return .commands(model, gateway: nil) }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            guard let line = try? port.readLine(timeout: max(0.05, deadline.timeIntervalSinceNow)) else { break }
            if line.hasPrefix("GW ") { return .commands(model, gateway: Int(line.dropFirst(3))) }
        }
        return .commands(model, gateway: nil)
    }
}
