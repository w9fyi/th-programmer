// HandheldModel.swift — Telling TH-D74 and TH-D75 files apart

import Foundation

/// The two handhelds share one image layout, but each has its own file ending
/// and its own label at the start of the file.
enum HandheldModel: String, Sendable {
    case d74 = "TH-D74"
    case d75 = "TH-D75"

    static let headerSize = 256

    /// From the name a radio gives over USB or Bluetooth.
    init?(radioName: String) {
        let name = radioName.uppercased().replacingOccurrences(of: "-", with: "")
        if name.contains("THD75") { self = .d75 } else if name.contains("THD74") { self = .d74 } else { return nil }
    }

    /// From a file. This app used to label TH-D75 files as TH-D74, so a TH-D74
    /// label counts only when the file name agrees.
    init?(header: Data, fileExtension: String) {
        if header.starts(with: Data("MCP-D75".utf8)) || fileExtension.lowercased() == "d75" {
            self = .d75
        } else if fileExtension.lowercased() == "d74" {
            self = .d74
        } else {
            return nil
        }
    }

    var fileExtension: String { self == .d74 ? "d74" : "d75" }

    private var label: Data { Data((self == .d74 ? "MCP-D74" : "MCP-D75").utf8) }

    func matches(header: Data) -> Bool { header.starts(with: label) }

    /// The start of a file for this radio.
    var header: Data {
        var d = label
        d.append(0xFF)
        d += Data((self == .d74 ? "V1.03" : "V1.00").utf8)
        d.append(contentsOf: [0xFF, 0xFF, 0xFF])
        d += Data(rawValue.utf8)
        d.append(contentsOf: Array(repeating: 0xFF, count: 10))
        d.append(0x00)
        d.append(contentsOf: Array(repeating: 0xFF, count: 15 + 5 * 16))
        d += Data("K2".utf8)
        d.append(contentsOf: Array(repeating: 0xFF, count: Self.headerSize - d.count))
        return d
    }
}
