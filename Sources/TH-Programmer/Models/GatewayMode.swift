// GatewayMode.swift — Gateway operating mode for the reflector tab

import Foundation

/// Operating mode for the D-STAR reflector gateway.
enum GatewayMode: String, CaseIterable, Identifiable, Sendable {
    case software = "Mac Audio"
    case terminalMode = "Terminal Mode"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .software:
            return "Talk and listen on the Mac. No radio needed."
        case .terminalMode:
            return "Talk and listen on a radio that is in Terminal Mode."
        }
    }
}
