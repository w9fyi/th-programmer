// HandheldOnly.swift — Stands in for screens that don't support the TM-D750 yet

import SwiftUI

/// Shows its content for a TH-D74/D75 image, and a plain explanation when a
/// TM-D750 image is loaded, whose settings are stored in different places.
struct HandheldOnly<Content: View>: View {
    @EnvironmentObject var store: RadioStore
    let feature: String
    @ViewBuilder let content: Content

    var body: some View {
        if store.model == .tmd750 {
            Text("\(feature) can’t be edited for the TM-D750 yet. Its memories are on the Memories tab.")
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(40)
        } else {
            content
        }
    }
}
