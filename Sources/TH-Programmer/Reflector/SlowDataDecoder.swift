// SlowDataDecoder.swift — The text and position a station sends along with its voice

import Foundation

/// Follows one transmission after another and reports text as it arrives.
/// Safe to call from any thread.
final class SlowDataDecoder: @unchecked Sendable {

    nonisolated deinit {}

    struct DecodedData: Equatable, Sendable {
        var textMessage: String = ""
        var gpsPosition: String = ""
    }

    private let lock = NSLock()
    private var streamID: UInt16?
    private var reader = G2TextReader()
    private var last = DecodedData()

    /// What this transmission has carried so far, if the frame added to it.
    /// A message is reported only when all of it has arrived.
    func feed(_ frame: DVFrame) -> DecodedData? {
        lock.withLock {
            if frame.streamID != streamID {
                streamID = frame.streamID
                reader = G2TextReader()
                last = DecodedData()
            }
            reader.feed(frame)
            let now = DecodedData(textMessage: reader.isComplete ? reader.text : last.textMessage, gpsPosition: reader.gps)
            guard now != last else { return nil }
            last = now
            return now
        }
    }
}
