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

/// Asks which radio to use. Return takes the highlighted one, and the number
/// keys pick any of them.
struct ChooseRadioSheet: View {
    /// Kept, so that the list does not empty while the sheet closes.
    @State private var choices: RadioChoices?
    let note: String
    let choose: (TerminalRadioCandidate?) -> Void
    let announce: (String) -> Void

    init(choices: RadioChoices?, note: String, announce: @escaping (String) -> Void,
         choose: @escaping (TerminalRadioCandidate?) -> Void) {
        _choices = State(initialValue: choices)
        self.note = note
        self.announce = announce
        self.choose = choose
    }

    var body: some View {
        Group {
            if let choices { RadioChoiceList(choices: choices, note: note, choose: choose) }
        }
        .frame(width: 340)
        .onAppear {
            guard let choices else { return }
            let list = choices.radios.enumerated().map { "\($0.offset + 1), \(choices.title(of: $0.element))" }.joined(separator: ". ")
            announce("Which radio? \(list). Return for \(choices.title(of: choices.usual)).")
        }
    }
}

/// The radios as rows, with the one that Return picks highlighted.
struct RadioChoiceList: View {
    let choices: RadioChoices
    let note: String
    let choose: (TerminalRadioCandidate?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Which Radio?")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 6) {
                ForEach(Array(choices.radios.enumerated()), id: \.element.path) { index, radio in
                    row(radio, number: index + 1)
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { choose(nil) }
                    .keyboardShortcut(.cancelAction)
                Button("Use \(choices.name(of: choices.usual))") { choose(choices.usual) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
    }

    private func row(_ radio: TerminalRadioCandidate, number: Int) -> some View {
        let isUsual = radio == choices.usual
        let shape = RoundedRectangle(cornerRadius: 8)
        return Button { choose(radio) } label: {
            HStack(spacing: 12) {
                Image(systemName: radio.connection == "Bluetooth" ? "antenna.radiowaves.left.and.right" : "cable.connector")
                    .foregroundStyle(isUsual ? Color.accentColor : .secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(choices.name(of: radio)).fontWeight(.medium)
                    Text(radio.connection)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if number < 10 {
                    Text("\(number)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isUsual ? AnyShapeStyle(Color.accentColor.opacity(0.15)) : AnyShapeStyle(.quinary), in: shape)
            .overlay(shape.strokeBorder(isUsual ? Color.accentColor : .clear))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(number < 10 ? KeyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: []) : nil)
        .accessibilityLabel("\(number). \(choices.title(of: radio))")
        .accessibilityHint(isUsual ? "Return also chooses this radio." : "")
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
