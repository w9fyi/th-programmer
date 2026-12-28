// HandheldOnly.swift — Stands in for screens that don't support a radio yet

import SwiftUI

/// Shows its content for a TH-D74/D75 image, and a plain explanation when the
/// loaded image is from a radio that keeps these settings in other places.
struct HandheldOnly<Content: View>: View {
    @EnvironmentObject var store: RadioStore
    let feature: String
    /// The places are known for the TH-D75 only.
    var thd75Only = false
    @ViewBuilder let content: Content

    var body: some View {
        if let reason = Self.reason(feature: feature, thd75Only: thd75Only, map: store.memoryMap) {
            Text(reason)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(40)
        } else {
            content
        }
    }
}

extension HandheldOnly {
    /// Why the screen is not available for this image, or nil if it is.
    static func reason(feature: String, thd75Only: Bool, map: MemoryMap?) -> String? {
        guard let map, map.model == .tmd750 || (thd75Only && map.handheld == .d74) else { return nil }
        return "\(feature) can’t be edited for the \(map.radioName) yet. Its memories are on the Memories tab."
    }
}
