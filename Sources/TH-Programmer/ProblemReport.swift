// ProblemReport.swift — Collects what is needed to look into a problem, for GitHub's form

import AppKit
import Foundation

/// The last firmware each radio reported. The connections note it as they
/// identify a radio, so a report can name it after the radio is gone.
enum RadioFirmware {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var versions: [String: String] = [:]

    static func note(_ version: String, for radio: String) {
        let clean = version.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.first?.isNumber == true else { return }
        lock.withLock { versions[radio] = String(clean.prefix(12)) }
    }

    static func last(for radio: String) -> String? { lock.withLock { versions[radio] } }
}

struct ProblemReport: Equatable {
    var happened = ""
    var radio: String
    var firmware: String
    var connection: String
    var appVersion: String
    var mac: String
    /// The app's messages, its log and its last crash, without private details.
    var details: String

    // MARK: - Collecting

    static let logPath = NSHomeDirectory() + "/Desktop/rfcomm_connect.log"

    /// `messages` are the app's own latest words, such as an error.
    static func collect(radio: TerminalRadioCandidate?, messages: [String], callsign: String,
                        logs: [String] = [logPath, THD75Log.path],
                        crashFolder: String = NSHomeDirectory() + "/Library/Logs/DiagnosticReports",
                        now: Date = Date()) -> ProblemReport {
        let name = radio?.name.replacingOccurrences(of: "the radio on ", with: "") ?? "No radio connected"
        let said = messages.filter { !$0.isEmpty }
        var parts: [String] = []
        if !said.isEmpty { parts.append("Messages:\n" + said.joined(separator: "\n")) }
        if let crash = lastCrash(in: crashFolder, now: now) { parts.append("Last crash:\n" + crash) }
        for path in logs {
            let lines = recentLines(of: path, now: now)
            if !lines.isEmpty {
                parts.append("Log \((path as NSString).lastPathComponent):\n" + lines.joined(separator: "\n"))
            }
        }
        let version = Bundle.main.infoDictionary
        let system = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let chip = "Apple silicon"
        #else
        let chip = "Intel"
        #endif
        return ProblemReport(
            radio: name,
            firmware: radio.flatMap { RadioFirmware.last(for: $0.model == .tmd750 ? "TM-D750" : "TH-D75") } ?? "",
            connection: radio?.connection ?? "Not connected",
            appVersion: [version?["CFBundleShortVersionString"] as? String, (version?["CFBundleVersion"] as? String).map { "(\($0))" }]
                .compactMap { $0 }.joined(separator: " "),
            mac: "macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion) on \(chip)",
            details: withoutPrivateDetails(parts.joined(separator: "\n\n"), callsign: callsign))
    }

    /// The end of a log, if it was written to in the last day. Bytes sent to
    /// and from the radio are left out: they can hold anything in its memory.
    static func recentLines(of path: String, now: Date = Date(), limit: Int = 40) -> [String] {
        guard let changed = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date,
              now.timeIntervalSince(changed) < 86_400,
              let file = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? file.close() }
        let length = (try? file.seekToEnd()) ?? 0, start = length > 200_000 ? length - 200_000 : 0
        try? file.seek(toOffset: start)
        var lines = String(decoding: (try? file.readToEnd()) ?? Data(), as: UTF8.self).components(separatedBy: "\n")
        if start > 0 { lines.removeFirst() }
        var kept: [String] = []
        for line in lines {
            let line = line.trimmingCharacters(in: .whitespaces)
            // A byte line of the serial log ends with the same bytes as text.
            guard !line.isEmpty, !line.contains("VOICE #"), !line.hasSuffix("|") else { continue }
            // The same thing many times over says nothing more.
            func text(_ line: String) -> Substring { line.drop { !$0.isWhitespace }.drop(while: \.isWhitespace) }
            if let last = kept.last, text(last) == text(line) { continue }
            kept.append(String(line.prefix(240)))
        }
        return Array(kept.suffix(limit))
    }

    /// The kind and place of the app's last crash, if it was in the last week.
    static func lastCrash(in folder: String, now: Date = Date()) -> String? {
        let files = (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder),
                                                                 includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func date(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        guard let file = files.filter({ $0.lastPathComponent.hasPrefix("TH-Programmer") && $0.pathExtension == "ips" })
                .max(by: { date($0) < date($1) }),
              now.timeIntervalSince(date(file)) < 7 * 86_400,
              let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        // The file is one line about the report, then the report, and
        // sometimes more after it.
        guard let first = text.firstIndex(of: "\n") else { return nil }
        var body = String(text[text.index(after: first)...])
        if let end = body.range(of: "\n}\n") { body = String(body[..<end.lowerBound]) + "\n}" }
        guard let crash = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any] else { return nil }

        var lines = [(crash["captureTime"] as? String).map { "Time: \($0)" }].compactMap { $0 }
        if let kind = crash["exception"] as? [String: Any] {
            lines.append("Kind: " + ["type", "signal", "subtype"].compactMap { kind[$0] as? String }.joined(separator: ", "))
        }
        if let why = (crash["termination"] as? [String: Any])?["indicator"] as? String { lines.append("Reason: \(why)") }
        let images = crash["usedImages"] as? [[String: Any]] ?? []
        if let index = crash["faultingThread"] as? Int, let threads = crash["threads"] as? [[String: Any]], threads.indices.contains(index) {
            for frame in (threads[index]["frames"] as? [[String: Any]] ?? []).prefix(12) {
                let image = (frame["imageIndex"] as? Int).flatMap { images.indices.contains($0) ? images[$0]["name"] as? String : nil } ?? "?"
                let place = frame["symbol"] as? String ?? (frame["imageOffset"] as? Int).map { "offset \($0)" } ?? "?"
                lines.append("\(image): \(place.prefix(120))")
            }
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    // MARK: - Privacy

    /// Takes out callsigns, addresses, positions, names of people's folders
    /// and raw bytes, which can hold any of those.
    static func withoutPrivateDetails(_ text: String, callsign: String) -> String {
        var text = text.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        let own = callsign.trimmingCharacters(in: .whitespaces)
        if own.count > 2 { text = text.replacingOccurrences(of: own, with: "[callsign]", options: .caseInsensitive) }
        let rules: [(String, String)] = [
            (#"/Users/[^/\s]+"#, "~"),
            (#"(?i)\b(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b"#, "[Bluetooth address]"),
            (#"(?i)\b(?:[0-9a-f]{2} ){3,}[0-9a-f]{1,2}\b"#, "[bytes]"),
            (#"\$G[PN][A-Z]{3},\S*"#, "[position]"),
            (#"-?\b\d{1,3}\.\d{3,}°?\s*[NSEW]?,\s*-?\d{1,3}\.\d{3,}°?\s*[NSEW]?"#, "[position]"),
            (#"\b\d{1,3}(?:\.\d{1,3}){3}\b"#, "[network address]"),
            (#"(?i)\b(?:[0-9a-f]{1,4}:){4,}[0-9a-f:]*"#, "[network address]"),
            (#"(?i)\b(password|passcode|passphrase|serial number|serial)\b(\s*[:=]\s*)\S+"#, "$1$2[removed]"),
            (#"\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b"#, "[email address]"),
            (#"\b(?:[A-Z]{1,2}|[0-9][A-Z])[0-9][A-Z]{1,4}\b"#, "[callsign]"),
        ]
        for (pattern, replacement) in rules {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return text
    }

    // MARK: - Sending

    /// The report as text, for people without a GitHub account.
    var text: String {
        """
        What happened: \(happened)
        Radio: \(radio)
        Radio firmware: \(firmware.isEmpty ? "not known" : firmware)
        Connection: \(connection)
        TH-Programmer version: \(appVersion)
        Mac: \(mac)

        \(details)
        """
    }

    /// GitHub refuses longer addresses.
    static let longestAddress = 7_500

    /// GitHub's form with everything filled in, and whether the details had to
    /// be left out because the address would be too long.
    func form() -> (url: URL, leftOutDetails: Bool) {
        func address(_ fields: [(String, String)]) -> URL {
            // URLQueryItem leaves + alone, and a form reads that as a space.
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            let query = (([("template", "problem.yml")] + fields).filter { !$0.1.isEmpty })
                .map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }.joined(separator: "&")
            return URL(string: "https://github.com/w9fyi/th-programmer/issues/new?" + query)!
        }
        let known = [("radio", radio), ("firmware", firmware), ("connection", connection), ("app-version", appVersion), ("mac", mac)]
        let whole = address([("happened", happened)] + known + [("details", details)])
        if whole.absoluteString.utf8.count <= Self.longestAddress { return (whole, false) }
        let paste = "Paste the report here. It is on the clipboard."
        let short = address([("happened", happened)] + known + [("details", paste)])
        if short.absoluteString.utf8.count <= Self.longestAddress { return (short, true) }
        return (address([("happened", paste)] + known), true)
    }

    /// Drop the oldest details until the form's address fits, with room for
    /// the user's own description.
    func fitting(room: Int = 2_500) -> ProblemReport {
        var report = self
        var lines = report.details.components(separatedBy: "\n")
        while report.form().leftOutDetails || report.form().url.absoluteString.utf8.count > Self.longestAddress - room, lines.count > 1 {
            // The first lines say what the app told the user. Cut the log.
            let log = lines.firstIndex { $0.hasPrefix("Log ") }.map { $0 + 1 } ?? 0
            lines.remove(at: min(log, lines.count - 1))
            report.details = lines.joined(separator: "\n")
        }
        return report
    }
}
