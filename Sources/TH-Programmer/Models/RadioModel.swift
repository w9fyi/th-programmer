// RadioModel.swift — Which radio family an image, file or port belongs to

import Foundation

enum RadioModel: Equatable, Sendable {
    /// TH-D74 and TH-D75, which share one image layout and clone protocol.
    case handheld
    /// TM-D750 mobile.
    case tmd750

    var imageSize: Int {
        switch self {
        case .handheld: return MEMORY_SIZE
        case .tmd750:   return TMD750.imageSize
        }
    }

    var displayName: String {
        switch self {
        case .handheld: return "TH-D74/D75"
        case .tmd750:   return "TM-D750"
        }
    }

    var modes: [RadioMode] {
        switch self {
        case .handheld: return RadioMode.allCases
        case .tmd750:   return TMD750.modes
        }
    }

    var tuningSteps: [Double] {
        switch self {
        case .handheld: return TUNE_STEPS
        case .tmd750:   return TMD750.tuningSteps
        }
    }

    /// Match the name a radio gives over Bluetooth. A TM-D750 can also appear
    /// under the name of its processor board.
    init?(bluetoothName: String) {
        let name = bluetoothName.uppercased()
        if name.contains("TM-D750") || name.contains("STM32MP1-EX5240") {
            self = .tmd750
        } else if ["TH-D75", "THD75", "TH-D74", "THD74"].contains(where: name.contains) {
            self = .handheld
        } else {
            return nil
        }
    }

    /// Find the model in a reply to the CAT `ID` command. Nil when the bytes
    /// name no supported radio, which callers must treat as "do not proceed".
    init?(idReply: String) {
        if idReply.contains("TM-D750") {
            self = .tmd750
        } else if idReply.contains("TH-D75") || idReply.contains("TH-D74") {
            self = .handheld
        } else {
            return nil
        }
    }
}
