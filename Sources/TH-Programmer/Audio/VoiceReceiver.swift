// VoiceReceiver.swift — Turns received D-STAR voice frames into sound to play

import Foundation

/// Decodes the voice of one station after another and evens out its loudness.
/// Use it from one queue only.
final class VoiceReceiver: @unchecked Sendable {

    nonisolated deinit {}

    private let codec = AMBECodec()
    private var level = AutomaticLevel()
    private var streamID: UInt16?

    /// The sound that is ready to play after this frame.
    func receive(_ frame: DVFrame) -> [Int16] {
        var output: [Int16] = []
        if frame.streamID != streamID {
            // The end of the station before may have been lost on the way.
            output = level.finish()
            codec.resetDecoder()
            streamID = frame.streamID
        }
        if let decoded = codec.decodeFloat(ambeBytes: frame.ambeData) {
            output += level.process(decoded)
        }
        if frame.isLastFrame {
            output += level.finish()
            streamID = nil
        }
        return output
    }

    /// Forget the station that was heard last.
    func reset() {
        _ = level.finish()
        codec.resetDecoder()
        streamID = nil
    }
}
