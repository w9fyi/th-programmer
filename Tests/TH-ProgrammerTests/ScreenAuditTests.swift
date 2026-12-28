// ScreenAuditTests.swift — Opens each screen and checks what VoiceOver is given

import AppKit
import SwiftUI
import XCTest
@testable import TH_Programmer

/// One thing VoiceOver can land on.
struct SpokenItem: Equatable {
    var role: String
    var name: String
    var value = ""
    var help = ""
    var actions: [String] = []
    var depth = 0

    /// Roles a person operates. Each needs a name.
    static let controls: Set<String> = [
        "AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXTextField", "AXTextArea",
        "AXSlider", "AXIncrementor", "AXComboBox", "AXDisclosureTriangle", "AXLink", "AXSwitch", "AXDateField",
    ]

    var line: String {
        let parts = [name, value, String(role.dropFirst(2)), help].filter { !$0.isEmpty }
        return String(repeating: "  ", count: depth) + parts.joined(separator: ", ")
            + (actions.isEmpty ? "" : " [actions: \(actions.joined(separator: ", "))]")
    }
}

enum ScreenAudit {
    /// SwiftUI builds its accessibility tree only while an assistive app is
    /// asking. This is the switch such an app sets.
    @MainActor
    static func turnOnAccessibility() {
        let set = Selector(("accessibilitySetValue:forAttribute:"))
        NSApplication.shared.perform(set, with: true as NSNumber, with: "AXEnhancedUserInterface" as NSString)
    }

    /// What VoiceOver would find in a view, in order.
    @MainActor
    static func items(in root: NSObject) -> [SpokenItem] {
        var found: [SpokenItem] = []
        // SwiftUI's nodes answer the accessibility methods without declaring
        // the protocol, so a cast would miss them. The rows of a list answer
        // only the older question.
        func ask(_ item: NSObject, _ getter: String) -> Any? {
            if item.responds(to: Selector((getter))) { return item.value(forKey: getter) }
            let older = Selector(("accessibilityAttributeValue:"))
            guard item.responds(to: older) else { return nil }
            return item.perform(older, with: "AX" + getter.dropFirst("accessibility".count))?.takeUnretainedValue()
        }
        func isRead(_ item: NSObject) -> Bool {
            if item.responds(to: Selector(("isAccessibilityElement"))) { return item.value(forKey: "accessibilityElement") as? Bool == true }
            let older = Selector(("accessibilityIsIgnored"))
            return item.responds(to: older) && item.value(forKey: "accessibilityIsIgnored") as? Bool == false
        }
        func text(_ value: Any?) -> String {
            switch value {
            case let string as String: return string
            case let string as NSAttributedString: return string.string
            case let number as NSNumber: return number.stringValue
            default: return ""
            }
        }
        func name(of item: NSObject) -> String {
            for getter in ["accessibilityLabel", "accessibilityTitle"] {
                let name = text(ask(item, getter))
                if !name.isEmpty { return name }
            }
            // The system's search field. VoiceOver calls it that by itself.
            if text(ask(item, "accessibilitySubrole")) == "AXSearchField" {
                let hint = text(ask(item, "accessibilityPlaceholderValue"))
                return hint.isEmpty ? "Search" : hint
            }
            guard let title = ask(item, "accessibilityTitleUIElement") as? NSObject else { return "" }
            return ["accessibilityValue", "accessibilityLabel", "accessibilityTitle"].map { text(ask(title, $0)) }.first { !$0.isEmpty } ?? ""
        }
        func visit(_ item: NSObject, depth: Int) {
            guard depth < 60 else { return }
            var next = depth
            if isRead(item) {
                let actions = ask(item, "accessibilityCustomActions") as? [NSAccessibilityCustomAction] ?? []
                found.append(SpokenItem(role: text(ask(item, "accessibilityRole")), name: name(of: item),
                                        value: text(ask(item, "accessibilityValue")), help: text(ask(item, "accessibilityHelp")),
                                        actions: actions.map(\.name), depth: depth))
                next += 1
            }
            // The arrows of a stepper and the parts of a scroll bar or search
            // field are the system's own. The control around them has the name.
            let role = text(ask(item, "accessibilityRole"))
            guard role != "AXIncrementor", role != "AXScrollBar",
                  text(ask(item, "accessibilitySubrole")) != "AXSearchField" else { return }
            var children = ask(item, "accessibilityChildren") as? [Any] ?? []
            if role == "AXOutline" || role == "AXTable" {
                let rows = ask(item, "accessibilityRows") as? [Any] ?? []
                if !rows.isEmpty { children = rows }
            }
            for child in children {
                if let child = child as? NSObject { visit(child, depth: next) }
            }
        }
        visit(root, depth: 0)
        return found
    }

    static func outline(_ items: [SpokenItem]) -> String { items.map(\.line).joined(separator: "\n") }

    /// Mistakes a program can be sure of.
    static func problems(in items: [SpokenItem]) -> [String] {
        items.compactMap { item in
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if SpokenItem.controls.contains(item.role), name.isEmpty {
                return "A \(item.role.dropFirst(2)) has no name (value “\(item.value)”)."
            }
            if item.role == "AXImage", name.isEmpty { return "A picture has no name. Hide it if it means nothing." }
            // SF Symbols names, such as arrow.down.circle.
            if name.range(of: #"^[a-z0-9]+(\.[a-z0-9]+)+$"#, options: .regularExpression) != nil {
                return "“\(name)” is the name of a symbol, not words."
            }
            return nil
        }
    }
}

final class ScreenAuditTests: XCTestCase {

    nonisolated deinit {}

    @MainActor
    private func open(_ view: some View, width: CGFloat = 900, height: CGFloat = 2400) -> [SpokenItem] {
        ScreenAudit.turnOnAccessibility()
        let host = NSHostingView(rootView: view.frame(width: width, height: height))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        defer { window.contentView = nil }
        return ScreenAudit.items(in: window)
    }

    /// The audit must find mistakes, or its silence means nothing.
    @MainActor
    func testMistakesAreFound() {
        let good = open(VStack {
            Text("Hello")
            Button("Go") {}
            Toggle("Beep", isOn: .constant(true))
            TextField("Callsign", text: .constant("N0CALL")).accessibilityLabel("Callsign")
            Button {} label: { Image(systemName: "gear") }.accessibilityLabel("Settings")
        })
        for name in ["Hello", "Go", "Beep", "Callsign", "Settings"] {
            XCTAssertTrue(good.contains { $0.name == name || $0.value == name }, "\(name) is missing:\n\(ScreenAudit.outline(good))")
        }
        XCTAssertEqual(ScreenAudit.problems(in: good), [])

        XCTAssertFalse(ScreenAudit.problems(in: open(Toggle("", isOn: .constant(true)).labelsHidden())).isEmpty)
        XCTAssertFalse(ScreenAudit.problems(in: open(TextField("", text: .constant("x")))).isEmpty)
        XCTAssertFalse(ScreenAudit.problems(in: open(Button("") {})).isEmpty)
    }

    /// Every screen, with each kind of radio's memory open and with none.
    @MainActor
    func testScreens() throws {
        let store = RadioStore(findsRadios: false)
        let reflector = ReflectorStore(bluetooth: store.bluetooth, loadsHosts: false)
        // The callsign is kept in the user's settings, so put it back.
        let callsign = reflector.myCallsign
        reflector.myCallsign = "N0CALL"
        defer { reflector.myCallsign = callsign }
        let aprs = APRSStore(), directory = ReflectorDirectory()
        directory.isLoading = true  // so that it does not go to the network

        let radios = [TerminalRadioCandidate(name: "TH-D75", path: "/dev/cu.usbmodem1"),
                      TerminalRadioCandidate(name: "TM-D750", path: "/dev/cu.usbmodem2")]
        let forMemory: [(String, AnyView)] = [
            ("Memories", AnyView(ChannelListView())),
            ("Call Channels", AnyView(CallChannelView())),
            ("Scan Edges", AnyView(ScanEdgeView())),
            ("Weather", AnyView(WeatherChannelView())),
            ("Lists", AnyView(HandheldListsView())),
            ("Radio Settings", AnyView(SettingsForRadio(sections: TMD750Settings.radioSections) { RadioSettingsTabContent() })),
            ("APRS Settings", AnyView(SettingsForRadio(sections: TMD750Settings.aprsSections) { APRSSettingsView() })),
            ("D-STAR Settings", AnyView(SettingsForRadio(sections: TMD750Settings.dstarSections) { DSTARSettingsView() })),
        ]
        let withMemory: [(String, AnyView)] = [("Channel Editor", AnyView(ChannelEditSheet(channelNumber: 1)))]
        let always: [(String, AnyView)] = [
            ("Main Window", AnyView(ContentView())),
            ("Reflector", AnyView(ReflectorView())),
            ("Connect to Reflector", AnyView(ConnectReflectorSheet())),
            ("Add Favorite", AnyView(AddFavoriteSheet())),
            ("Choose Radio", AnyView(ChooseRadioSheet(choices: RadioChoices(radios, selected: radios[0].path), note: "Note.",
                                                      announce: { _ in }, choose: { _ in }))),
            ("Browse Reflectors", AnyView(ReflectorDirectorySheet(directory: directory))),
            ("Communication", AnyView(CommunicationSettingsView())),
            ("Repeaters", AnyView(VStack { RepeaterListView() })),
            ("Edit Repeater", AnyView(RepeaterSheet(repeater: ListedRepeater(slot: 1, name: "Test", area: "Town", rpt1: "N0CALL B", rpt2: "N0CALL G",
                                                                             frequency: 442_000_000, offset: 5_000_000)))),
            ("Hotspots", AnyView(VStack { HotspotView() })),
            ("Add Hotspot", AnyView(HotspotSheet(editing: HotspotView.Editing(index: nil, entry: HotspotEntry())))),
            ("Callsigns", AnyView(VStack { CallsignListView() })),
            ("Edit Callsign", AnyView(CallsignSheet(entry: ListedCallsign(slot: 1, name: "Test", callsign: "N0CALL")))),
            ("FM Stations", AnyView(VStack { FMStationsView() })),
            ("Edit FM Station", AnyView(FMStationSheet(station: FMStation(slot: 1, frequency: 90_500_000, name: "Test")))),
            ("RepeaterBook", AnyView(RepeaterBookView())),
            ("Live Control", AnyView(LiveControlSheet())),
            ("My Station", AnyView(StationSettingsView())),
            ("APRS Messages", AnyView(APRSMessagesView(portPath: "/dev/cu.usbmodem2", radioInUse: false))),
            ("Report a Problem", AnyView(ReportProblemView(given: ProblemReport(
                radio: "TH-D75", firmware: "1.03", connection: "USB cable", appVersion: "1.0 (1)", mac: "macOS 26.0.0 on Apple silicon",
                details: "Messages:\nStatus: Download failed.\n\nLog example.log:\nPort opened")))),
            ("TM-D750 Wi-Fi", AnyView(TMD750WiFiForm(portPath: .constant("/dev/cu.usbmodem2"), ports: ["/dev/cu.usbmodem2"],
                                                     networks: [], status: "Ready.", ready: true, read: {},
                                                     write: { _, _, _, _ in true }, remove: { _ in }))),
        ]

        var seen: [(String, [SpokenItem])] = []
        func visit(_ screens: [(String, AnyView)], _ suffix: String = "") {
            for (name, view) in screens {
                let items = open(view.environmentObject(store).environmentObject(reflector)
                    .environmentObject(directory).environmentObject(aprs))
                seen.append((name + suffix, items))
            }
        }
        visit(always)
        visit(forMemory, ", no memory open")
        // A TM-D750 image counts as holding settings only if these are there.
        var d750 = Data(repeating: 0xFF, count: TMD750.imageSize)
        for page in TMD750Settings.pages(profiles: [0]) {
            d750.replaceSubrange(page.address..<page.address + page.count, with: Data(count: page.count))
        }
        d750.setUInt8(0, at: TMD750Settings.profilePlace)
        XCTAssertNotNil(TMD750Settings(image: d750))
        for (model, map) in [("TH-D75", MemoryMap()), ("TM-D750", MemoryMap(data: d750, model: .tmd750))] {
            for (number, name) in [(1, "SIMPLEX"), (2, "REPEATER")] {
                var channel = map.channel(number: number)
                channel.empty = false
                channel.name = name
                channel.freq = 146_520_000
                map.setChannel(channel)
            }
            store.memoryMap = map
            visit(forMemory + withMemory, ", \(model)")
        }

        for (name, items) in seen {
            XCTAssertGreaterThan(items.count, 1, "\(name): nothing for VoiceOver to read")
            for problem in Set(ScreenAudit.problems(in: items)).sorted() { XCTFail("\(name): \(problem)") }
        }
        // The checks compare this between two versions of the app.
        if let folder = ProcessInfo.processInfo.environment["SCREEN_OUTLINES"] {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            for (name, items) in seen {
                try (ScreenAudit.outline(items) + "\n").write(toFile: folder + "/\(name).txt", atomically: true, encoding: .utf8)
            }
        }
    }

    /// A screen that is not in the audit could be unusable without anyone
    /// noticing. So each new one must be added above.
    func testEveryScreenIsAudited() throws {
        // Shown as a part of an audited screen, or a frame around audited ones.
        let parts: Set = ["EditSheet", "ChannelEditView", "RadioSettingsForm", "TMD750WiFiView", "TMD750SettingsView", "TMD750FieldView", "AppSettingsView"]
        // Not shown anywhere in the app.
        let unused: Set = ["RadioSettingsView"]

        let tests = URL(fileURLWithPath: #filePath)
        let audit = try String(contentsOf: tests, encoding: .utf8)
        let sources = tests.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/TH-Programmer")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        var found = 0
        for file in files {
            for match in try String(contentsOf: file, encoding: .utf8)
                .matches(of: #/struct (\w+(?:View|Sheet|Form|Window|Panel|Screen))(?:<[^>]*>)?\s*:\s*(?:some )?View\b/#) {
                let name = String(match.1)
                found += 1
                guard !parts.contains(name), !unused.contains(name) else { continue }
                XCTAssertTrue(audit.contains("\(name)("), "\(name) is not audited. Add it to testScreens in ScreenAuditTests.swift.")
            }
        }
        XCTAssertGreaterThan(found, 25)
    }
}
