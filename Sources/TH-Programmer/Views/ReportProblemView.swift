// ReportProblemView.swift — Help > Report a Problem

import AppKit
import SwiftUI

struct ReportProblemView: View {
    @EnvironmentObject var store: RadioStore
    @EnvironmentObject var reflectorStore: ReflectorStore
    /// Shown instead of a new report, in tests.
    var given: ProblemReport?
    @State private var report: ProblemReport?
    @State private var happened = ""
    @FocusState private var typing: Bool

    var body: some View {
        Form {
            Section {
                TextField("What happened?", text: $happened, prompt: Text("What did you do, and what went wrong?"), axis: .vertical)
                    .lineLimit(4...8)
                    .focused($typing)
                    .accessibilityLabel("What happened?")
                    .accessibilityHint("Say what you did, what you expected, and what happened instead")
            }
            if let report {
                Section("Collected for You") {
                    LabeledContent("Radio", value: report.radio)
                    LabeledContent("Radio firmware", value: report.firmware.isEmpty ? "Not known" : report.firmware)
                    LabeledContent("Connection", value: report.connection)
                    LabeledContent("TH-Programmer version", value: report.appVersion.isEmpty ? "Not known" : report.appVersion)
                    LabeledContent("Mac", value: report.mac)
                }
                Section("Messages and Log") {
                    TextField("Messages and log", text: Binding(get: { self.report?.details ?? "" }, set: { self.report?.details = $0 }), axis: .vertical)
                        .labelsHidden()
                        .font(.callout.monospaced())
                        .lineLimit(3...14)
                        .accessibilityHint("Callsigns, addresses and radio data were taken out. Delete anything else you do not want to share.")
                }
            }
            Section {
                Text("Nothing is sent from here. Open GitHub Form fills in a form in your browser. You can change it there, and it is sent only when you submit it. Reports on GitHub are public, and you need a free GitHub account.")
                    .font(.callout)
                HStack {
                    Button("Copy Report", action: copy)
                    Spacer()
                    Button("Open GitHub Form", action: open)
                        .buttonStyle(.borderedProminent)
                }
                .disabled(report == nil)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 520, minHeight: 560)
        .onAppear {
            // Again each time the window opens, so the log is up to date.
            if let given { report = given } else { collect() }
            typing = true
        }
    }

    private func collect() {
        report = ProblemReport.collect(
            radio: store.selectedRadio,
            messages: [store.lastError.map { "Last error: \($0)" } ?? "", "Status: \(store.statusMessage)",
                       "Radio: \(reflectorStore.radioStatus)", "Reflector: \(reflectorStore.statusMessage)"],
            callsign: reflectorStore.myCallsign).fitting()
    }

    private var finished: ProblemReport? {
        var finished = report
        finished?.happened = happened
        return finished
    }

    private func copy() {
        guard let finished else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(finished.text, forType: .string)
        store.announceAccessibility("Report copied.")
    }

    private func open() {
        guard let finished else { return }
        let form = finished.form()
        if form.leftOutDetails {
            copy()
            store.announceAccessibility("The report is too long for the form. It is on the clipboard. Paste it into the form.")
        }
        NSWorkspace.shared.open(form.url)
    }
}

struct ReportProblemCommand: View {
    static let windowID = "report-problem"
    @Environment(\.openWindow) private var openWindow

    var body: some View { Button("Report a Problem…") { openWindow(id: Self.windowID) } }
}
