// ReflectorSheets.swift — Keyboard entry of a reflector, to connect or to keep

import SwiftUI

/// Type a reflector and press Return.
struct ConnectReflectorSheet: View {
    @EnvironmentObject var reflectorStore: ReflectorStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connect to Reflector")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            TextField("REF030 C", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(connect)
                .accessibilityLabel("Reflector and module")
                .accessibilityHint("For example REF030 C. Works with REF, XRF, DCS and XLX.")
            if let problem {
                Text(problem).font(.callout).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Connect", action: connect)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 340)
        .onAppear {
            text = reflectorStore.lastTarget?.name ?? ""
            focused = true
        }
    }

    private func connect() {
        // Return in the field and the default button can both fire.
        guard reflectorStore.showConnect else { return }
        guard let target = ReflectorTarget(text) else {
            problem = ReflectorTarget.typingHelp
            reflectorStore.announceAccessibility(ReflectorTarget.typingHelp)
            return
        }
        reflectorStore.showConnect = false
        reflectorStore.link(to: target)
    }
}

struct AddFavoriteSheet: View {
    @EnvironmentObject var reflectorStore: ReflectorStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var label = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Favorite")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            TextField("REF030 C", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .accessibilityLabel("Reflector and module")
                .accessibilityHint("For example REF030 C")
            TextField("Name (optional)", text: $label)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Name, optional")
            if let problem {
                Text(problem).font(.callout).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add", action: add)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 340)
        .onAppear {
            text = (reflectorStore.connectedReflector ?? reflectorStore.lastTarget)?.name ?? ""
            focused = true
        }
    }

    private func add() {
        guard let target = ReflectorTarget(text) else {
            problem = ReflectorTarget.typingHelp
            reflectorStore.announceAccessibility(ReflectorTarget.typingHelp)
            return
        }
        reflectorStore.addFavorite(target, label: label)
        dismiss()
    }
}
