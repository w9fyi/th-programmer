// ProblemReportTests.swift — What a problem report holds, and what it must not

import SwiftUI
import XCTest
@testable import TH_Programmer

final class ProblemReportTests: XCTestCase {

    nonisolated deinit {}

    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func write(_ text: String, _ name: String) throws -> String {
        let file = folder.appendingPathComponent(name)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file.path
    }

    func testPrivateDetailsAreTakenOut() {
        let home = NSHomeDirectory()
        for (text, secret) in [
            ("TX HEADER: MY=N0CALL  K", "N0CALL"), ("heard w1aw/p today", "w1aw"), ("RPT1=K5ABC  C", "K5ABC"), ("2E0ABC called", "2E0ABC"),
            ("auth 38 C0 01 00 4E 30 43 41 4C 4C", "4E 30 43"), ("[link 00-11-22-aa-bb-cc] open", "00-11"), ("at 00:11:22:AA:BB:CC", "00:11"),
            ("server 203.0.113.9:20001", "203.0.113"), ("server 2001:db8:0:0:1::7", "2001:db8"),
            ("saved \(home)/Desktop/x", home), ("in /Users/somebody/Music", "somebody"),
            ("$GPRMC,010203,A,3012.34,N,09744.56,W", "3012"), ("at 30.26715, -97.74306", "97.743"),
            ("password: hunter2", "hunter2"), ("serial: A1B20000", "A1B20000"), ("mail ME@EXAMPLE.COM", "EXAMPLE"),
        ] {
            let clean = ProblemReport.withoutPrivateDetails(text, callsign: "W1AW")
            XCTAssertFalse(clean.contains(secret), "\(text) became \(clean)")
        }
        // Words needed to find a problem stay.
        for text in ["REF030 C did not answer after 5 seconds", "TH-D75 on /dev/cu.usbmodem1101", "firmware 1.03", "TM-D750 at 57600 8N1",
                     "Bridge state: running", "2026-12-28T01:35:28Z Connect: CQCQCQ", "=== SESSION 2026-12-28 03:19:24 +0000 port=a ==="] {
            XCTAssertEqual(ProblemReport.withoutPrivateDetails(text, callsign: ""), text)
        }
    }

    func testLogsKeepOnlyRecentUsefulLines() throws {
        let path = try write("""
        2026-12-28T01:00:00Z Bridge: VOICE #12 → radio
        2026-12-28T01:00:01Z Opening failed
        2026-12-28T01:00:02Z Opening failed
        +0.1s  RX FV           46 56 20 31                                       |FV 1|
        +0.2s  NOTE           port opened
        """, "a.log")
        XCTAssertEqual(ProblemReport.recentLines(of: path), ["2026-12-28T01:00:01Z Opening failed", "+0.2s  NOTE           port opened"])
        XCTAssertEqual(ProblemReport.recentLines(of: path, now: Date().addingTimeInterval(2 * 86_400)), [])
        XCTAssertEqual(ProblemReport.recentLines(of: folder.path + "/none.log"), [])
        let long = try write((1...20_000).map { "line \($0) with different words \($0)" }.joined(separator: "\n"), "b.log")
        XCTAssertEqual(ProblemReport.recentLines(of: long).count, 40)
        XCTAssertTrue(ProblemReport.recentLines(of: long).last!.hasPrefix("line 20000"))
    }

    func testLastCrash() throws {
        XCTAssertNil(ProblemReport.lastCrash(in: folder.path))
        _ = try write("""
        {"app_name":"TH-Programmer"}
        {
          "captureTime" : "2026-12-26 18:08:14",
          "userID" : 501,
          "procPath" : "/Users/somebody/TH-Programmer.app",
          "exception" : {"type":"EXC_CRASH","signal":"SIGABRT"},
          "faultingThread" : 1,
          "threads" : [{"frames":[]}, {"frames":[{"imageIndex":0,"symbol":"abort"},{"imageIndex":1,"imageOffset":42}]}],
          "usedImages" : [{"name":"libsystem_c.dylib"},{"name":"TH-Programmer"}]
        }
        More text after the report
        """, "TH-Programmer-2026-12-26-180814.ips")
        XCTAssertEqual(ProblemReport.lastCrash(in: folder.path),
                       "Time: 2026-12-26 18:08:14\nKind: EXC_CRASH, SIGABRT\nlibsystem_c.dylib: abort\nTH-Programmer: offset 42")
        XCTAssertNil(ProblemReport.lastCrash(in: folder.path, now: Date().addingTimeInterval(8 * 86_400)))
    }

    func testCollectingNamesTheRadio() throws {
        RadioFirmware.note("1.03\r", for: "TH-D75")
        RadioFirmware.note("unknown", for: "TH-D75")
        let log = try write("2026-12-28T01:00:01Z Opening failed for N0CALL", "a.log")
        func collect(_ radio: TerminalRadioCandidate?) -> ProblemReport {
            ProblemReport.collect(radio: radio, messages: ["Error: No answer", ""], callsign: "N0CALL", logs: [log], crashFolder: folder.path)
        }
        let report = collect(TerminalRadioCandidate(name: "TH-D75", path: "/dev/cu.usbmodem1"))
        XCTAssertEqual([report.radio, report.firmware, report.connection], ["TH-D75", "1.03", "USB cable"])
        XCTAssertEqual(report.details, "Messages:\nError: No answer\n\nLog a.log:\n2026-12-28T01:00:01Z Opening failed for [callsign]")
        XCTAssertEqual(collect(nil).connection, "Not connected")
        XCTAssertEqual(collect(nil).firmware, "")
    }

    /// The names in the address must be those of the form, or GitHub ignores them.
    func testTheFormIsFilledIn() throws {
        var report = ProblemReport(radio: "TM-D750", firmware: "1.03", connection: "Bluetooth", appVersion: "0.3.0 (3)",
                                   mac: "macOS 26.0.0 on Apple silicon", details: "Line 1 & more = 100% + #2\nLine 2")
        report.happened = "Upload failed; it said “No”"
        let form = report.form()
        XCTAssertFalse(form.leftOutDetails)
        let parts = try XCTUnwrap(URLComponents(url: form.url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(parts.host, "github.com")
        XCTAssertEqual(parts.path, "/w9fyi/th-programmer/issues/new")
        let fields = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(fields["details"], report.details)
        XCTAssertEqual(fields["happened"], report.happened)
        XCTAssertEqual(fields["template"], "problem.yml")
        XCTAssertFalse(form.url.absoluteString.contains("+"), "A form reads + as a space")

        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".github/ISSUE_TEMPLATE/problem.yml")
        let yaml = try String(contentsOf: file, encoding: .utf8)
        for name in fields.keys where name != "template" { XCTAssertTrue(yaml.contains("id: \(name)\n"), name) }
    }

    func testLongReportsFit() {
        var report = ProblemReport(radio: "TH-D75", firmware: "", connection: "USB cable", appVersion: "0.3.0", mac: "macOS",
                                   details: "Messages:\nError: No answer\n\nLog a.log:\n" + (1...400).map { "line \($0) → sent" }.joined(separator: "\n"))
        let short = report.fitting()
        XCTAssertFalse(short.form().leftOutDetails)
        XCTAssertLessThanOrEqual(short.form().url.absoluteString.utf8.count, 5_000)
        XCTAssertTrue(short.details.hasPrefix("Messages:\nError: No answer"))
        XCTAssertTrue(short.details.hasSuffix("line 400 → sent"), "The newest lines matter most")

        report.happened = String(repeating: "word ", count: 3_000)
        XCTAssertTrue(report.form().leftOutDetails)
        XCTAssertLessThanOrEqual(report.form().url.absoluteString.utf8.count, ProblemReport.longestAddress)
    }

    @MainActor
    func testAnErrorIsKeptAfterItsAlert() {
        let store = RadioStore(findsRadios: false)
        store.errorMessage = "No answer"
        store.errorMessage = nil
        XCTAssertEqual(store.lastError, "No answer")
    }

    /// A picture of the window, for a look at its layout.
    @MainActor
    func testWindowPicture() throws {
        guard let file = ProcessInfo.processInfo.environment["REPORT_PICTURE"] else { throw XCTSkip("Set REPORT_PICTURE to a file") }
        let store = RadioStore(findsRadios: false)
        let report = ProblemReport(radio: "TH-D75", firmware: "1.03", connection: "USB cable", appVersion: "0.3.0 (3)", mac: "macOS 27.3.0 on Apple silicon",
                                   details: "Messages:\nStatus: Download failed.\n\nLog a.log:\n" + (1...30).map { "Line \($0) of the log" }.joined(separator: "\n"))
        let host = NSHostingView(rootView: ReportProblemView(given: report).environmentObject(store)
            .environmentObject(ReflectorStore(bluetooth: store.bluetooth, loadsHosts: false)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 680), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        let picture = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file))
    }

    func testTheNewestLogsOnThisMacAreClean() throws {
        // A look at real logs, where there are any.
        let report = ProblemReport.collect(radio: nil, messages: [], callsign: "").fitting()
        XCTAssertNil(report.details.range(of: #"\b[A-Z]{1,2}[0-9][A-Z]{2,3}\b"#, options: .regularExpression))
        if let file = ProcessInfo.processInfo.environment["REPORT_SAMPLE"] { try report.text.write(toFile: file, atomically: true, encoding: .utf8) }
    }
}
