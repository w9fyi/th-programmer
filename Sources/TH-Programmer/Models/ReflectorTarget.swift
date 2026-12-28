// ReflectorTarget.swift — D-STAR reflector connection model

import Foundation

/// Represents a D-STAR reflector connection target.
struct ReflectorTarget: Equatable, Sendable {

    enum ReflectorType: String, CaseIterable, Identifiable, Codable, Sendable {
        case ref = "REF"
        case xrf = "XRF"
        case dcs = "DCS"
        case xlx = "XLX"

        var id: String { rawValue }
    }

    var type: ReflectorType = .ref
    var number: Int = 1          // 1–999
    var module: Character = "A"  // A–Z

    /// Such as "REF030 C".
    var name: String { "\(type.rawValue)\(String(format: "%03d", number)) \(module)" }

    static let typingHelp = "Type a reflector and its module, such as REF030 C. REF, XRF, DCS and XLX work."

    /// Read what someone typed: "REF030 C", "ref30c" and "xlx-757-a" all work.
    init?(_ text: String) {
        let compact = text.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard let match = compact.wholeMatch(of: /(REF|XRF|DCS|XLX)([0-9]{1,3})([A-Z])/),
              let type = ReflectorType(rawValue: String(match.1)), let number = Int(match.2), let module = match.3.first else { return nil }
        self.init(type: type, number: number, module: module)
        guard isValid else { return nil }
    }

    init(type: ReflectorType = .ref, number: Int = 1, module: Character = "A") {
        (self.type, self.number, self.module) = (type, number, module)
    }

    /// The 8-character UR call string for a link request.
    /// Format: "REFnnnML" where nnn=3-digit number, M=module, L=literal 'L'.
    var urCallString: String {
        let prefix = type.rawValue
        let num = String(format: "%03d", max(1, min(999, number)))
        return "\(prefix)\(num)\(module)L"
    }

    /// 8-char UR call to unlink from any reflector (7 spaces + U).
    static let unlinkCall = "       U"

    /// 8-char UR call to query reflector info (7 spaces + I).
    static let infoCall   = "       I"

    /// Validate that number is 1–999 and module is A–Z.
    var isValid: Bool {
        number >= 1 && number <= 999 &&
        module.isLetter && module.isUppercase
    }
}
