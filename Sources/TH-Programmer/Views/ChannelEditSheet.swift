// ChannelEditSheet.swift — Sheet wrapper for ChannelEditView with Done/Cancel

import SwiftUI

struct ChannelEditSheet: View {
    let channelNumber: Int
    @EnvironmentObject var store: RadioStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft:    ChannelMemory = ChannelMemory(number: 0)
    @State private var original: ChannelMemory = ChannelMemory(number: 0)
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            ChannelEditView(channel: $draft, model: store.model)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            // Restore original data — modifiedChannels badge may linger but data is correct
                            store.memoryMap?.setChannel(original)
                            dismiss()
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            if store.model == .tmd750, let found = TMD750.callProblem(draft) {
                                problem = found
                                return
                            }
                            store.commitChannelEdit(draft)
                            dismiss()
                        }
                    }
                }
        }
        .frame(minWidth: 480, minHeight: 540)
        .alert("This channel can’t be saved", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        } message: { Text(problem ?? "") }
        .onAppear {
            if let ch = store.memoryMap?.channel(number: channelNumber) {
                draft    = ch
                original = ch
            }
        }
    }
}
