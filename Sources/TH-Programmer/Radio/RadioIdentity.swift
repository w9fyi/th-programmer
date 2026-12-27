// RadioIdentity.swift — Ask the radio what it is before touching its memory

import Foundation

enum RadioIdentityError: Error, LocalizedError, Equatable {
    case otherRadioSelected
    case noIdentity(String)
    case notAccepting
    case wrongRadio(connected: RadioModel, expected: RadioModel)
    case wrongHandheld(connected: HandheldModel, file: HandheldModel)
    case unknownHandheldFile

    var errorDescription: String? {
        switch self {
        case .otherRadioSelected:
            return "These are TM-D750 channels, but a different radio is selected. "
                + "Choose the TM-D750 under Communication in Settings, then try again. Nothing was read or written."
        case .noIdentity(let got):
            let detail = got.isEmpty ? "It did not answer." : "It answered “\(got)”."
            return "Could not confirm which radio is connected. \(detail) Nothing was read or written. "
                + "Check that the radio is on and the right port is selected, then try again."
        case .notAccepting:
            return LinkError.notAccepting.localizedDescription + " Nothing was read or written."
        case .wrongRadio(let connected, let expected):
            return "The connected radio is a \(connected.displayName), but this needs a "
                + "\(expected.displayName). Nothing was read or written."
        case .wrongHandheld(let connected, let file):
            return "These memories and settings are from a \(file.rawValue), but the connected radio is a "
                + "\(connected.rawValue). The two keep many settings in different places, so nothing was written."
        case .unknownHandheldFile:
            return "This file does not say whether it is from a TH-D74 or a TH-D75, so nothing was written. "
                + "If you know, change the end of its name to .d74 or .d75 in Finder, then open it again."
        }
    }
}

enum RadioIdentity {

    /// Send `ID` until a supported radio names itself. GPS sentences and other
    /// unsolicited lines can arrive in between, so the reply is searched for.
    static func read(from port: any RadioByteStream, attempts: Int = 3, timeout: TimeInterval = 1.0) throws -> RadioModel {
        try readReply(from: port, attempts: attempts, timeout: timeout).model
    }

    /// The radio's whole reply too, which tells a TH-D74 from a TH-D75.
    private static func readReply(from port: any RadioByteStream, attempts: Int,
                                  timeout: TimeInterval) throws -> (model: RadioModel, reply: String) {
        var heard = ""
        for _ in 0..<attempts {
            do {
                try port.write(Data("ID\r".utf8))
            } catch LinkError.notAccepting {
                throw RadioIdentityError.notAccepting
            }
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                let line = try port.readLine(timeout: max(0.05, deadline.timeIntervalSinceNow))
                if line.isEmpty { continue }
                heard = line
                if let model = RadioModel(idReply: line) { return (model, line) }
            }
        }
        throw RadioIdentityError.noIdentity(String(heard.prefix(40)))
    }

    /// - Returns: which handheld it is, or nil for a TM-D750.
    @discardableResult
    static func require(_ expected: RadioModel, on port: any RadioByteStream,
                        attempts: Int = 3, timeout: TimeInterval = 1.0) throws -> HandheldModel? {
        let (connected, reply) = try readReply(from: port, attempts: attempts, timeout: timeout)
        guard connected == expected else {
            throw RadioIdentityError.wrongRadio(connected: connected, expected: expected)
        }
        return HandheldModel(radioName: reply)
    }

    /// Identify the radio on a port. Over Bluetooth the paired name is enough
    /// here, because every session checks the radio's own answer before going
    /// further, and closing and reopening the link can leave a radio silent.
    ///
    /// - Parameter patience: how long to keep trying a radio that is restarting.
    static func detect(portPath: String, patience: TimeInterval = 0) async throws -> RadioModel {
        if SerialPort.isBluetoothPort(portPath) { return THD75BluetoothLink.model(forPseudoPath: portPath) }
        let deadline = Date().addingTimeInterval(patience)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: portPath),
               let model = try? await detectOnce(portPath: portPath) { return model }
            try await Task.sleep(for: .seconds(1))
        }
        return try await detectOnce(portPath: portPath)
    }

    private static func detectOnce(portPath: String) async throws -> RadioModel {
        return try await Task.detached(priority: .userInitiated) { try readOnce(portPath: portPath) }.value
    }

    private static func readOnce(portPath: String) throws -> RadioModel {
        let port = SerialPort(path: portPath)
        try port.open(baudRate: 9600, hardwareFlowControl: false, twoStopBits: false)
        defer { port.close() }
        Thread.sleep(forTimeInterval: 0.3)
        port.flushInput()
        return try read(from: port)
    }
}
