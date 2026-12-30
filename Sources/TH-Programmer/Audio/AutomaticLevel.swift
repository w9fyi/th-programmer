// AutomaticLevel.swift — Brings each station's voice to about the same loudness

import Foundation

/// Evens out the loudness of decoded speech and keeps the loudest peaks from
/// being cut off. It holds back one frame (20 ms), so it can turn a loud sound
/// down just before it starts.
struct AutomaticLevel {

    /// The gain the decoder's output is made for.
    static let normalGain: Float = 7

    /// Average loudness of the result, -14 dB below full scale.
    private static let target: Float = 0.19953
    /// The gain moves up to 12 dB either way from normal.
    private static let gainRange = (normalGain * 0.25119)...(normalGain * 3.98107)
    /// Frames softer than -45 dB are pauses and don't change the gain.
    private static let pauseLevel: Float = 0.0056234
    /// No peak goes above 89% of full scale.
    private static let ceiling: Float = 0.89
    private static let fullScale = Float(Int16.max)

    private var loudness: Float?
    private var gain = normalGain
    private var lastGain = normalGain
    private var held: [Float]?

    /// Takes the next frame and returns the one before it, or nothing for the
    /// first frame.
    mutating func process(_ frame: [Float]) -> [Int16] {
        let output = held.map { finish($0, nextPeak: Self.peak(of: frame)) } ?? []
        held = frame
        return output
    }

    /// Returns the frame held back, and starts over for the next station.
    mutating func finish() -> [Int16] {
        let output = held.map { finish($0, nextPeak: 0) } ?? []
        self = AutomaticLevel()
        return output
    }

    private mutating func finish(_ frame: [Float], nextPeak: Float) -> [Int16] {
        guard !frame.isEmpty else { return [] }
        let power = frame.reduce(Float(0)) { $0 + $1 * $1 } / Float(frame.count)
        let rms = power.squareRoot() / Self.fullScale
        if rms * Self.normalGain > Self.pauseLevel {
            // Follow a louder voice quickly and a softer one slowly.
            let before = loudness ?? rms
            let now = before + (rms - before) * (rms > before ? 0.25 : 0.02)
            loudness = now
            gain = min(max(Self.target / now, Self.gainRange.lowerBound), Self.gainRange.upperBound)
        }
        let peak = Self.peak(of: frame)
        let start = min(lastGain, Self.ceiling / max(peak, 1e-9))
        let end = min(gain, Self.ceiling / max(peak, nextPeak, 1e-9))
        lastGain = end
        let step = (end - start) / Float(max(frame.count - 1, 1))
        return frame.enumerated().map { index, sample in
            Int16(clamping: Int(sample * (start + step * Float(index))))
        }
    }

    private static func peak(of frame: [Float]) -> Float {
        frame.reduce(0) { max($0, abs($1)) } / fullScale
    }
}
