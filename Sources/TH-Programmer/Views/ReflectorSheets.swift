// ReflectorSheets.swift — Keyboard entry of a reflector, to connect or to keep

import SwiftUI

/// Type a reflector or a QuadNet group and press Return.
struct ConnectReflectorSheet: View {
    private static let help = "Type a reflector and its module, such as REF030 C, or a QuadNet group, such as DSTAR1."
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
                .accessibilityLabel("Reflector and module, or QuadNet group")
                .accessibilityHint("For example REF030 C or DSTAR1. Works with REF, XRF, DCS and XLX.")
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
        if let group = QuadNetGroup.typed(text) {
            reflectorStore.showConnect = false
            reflectorStore.join(group)
            return
        }
        guard let target = ReflectorTarget(text) else {
            problem = Self.help
            reflectorStore.announceAccessibility(Self.help)
            return
        }
        reflectorStore.showConnect = false
        reflectorStore.link(to: target)
    }
}

/// Shown when more than one radio could be used. Return takes the last one
/// used, and the number keys pick any of them.
struct ChooseRadioSheet: View {
    @EnvironmentObject var reflectorStore: ReflectorStore
    /// Kept, so that the list does not empty while the sheet closes.
    @State private var choices: RadioChoices?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Which Radio?")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let choices = choices ?? reflectorStore.radioChoices {
                ForEach(Array(choices.radios.enumerated()), id: \.element.path) { index, radio in
                    Button { reflectorStore.chooseRadio(radio) } label: {
                        Text("\(index + 1). \(choices.title(of: radio))")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .controlSize(.large)
                    .keyboardShortcut(index < 9 ? KeyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: []) : nil)
                }
                Text("Press a number, or Return for \(choices.title(of: choices.usual)). The radio must be in Terminal Mode.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Cancel", role: .cancel) { reflectorStore.chooseRadio(nil) }
                        .keyboardShortcut(.cancelAction)
                    Button("Use \(choices.title(of: choices.usual))") { reflectorStore.chooseRadio(choices.usual) }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding()
        .frame(width: 380)
        .onAppear {
            choices = reflectorStore.radioChoices
            guard let choices else { return }
            let list = choices.radios.enumerated().map { "\($0.offset + 1), \($0.element.name)" }.joined(separator: ". ")
            reflectorStore.announceAccessibility("Which radio? \(list). Return for \(choices.usual.name).")
        }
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
