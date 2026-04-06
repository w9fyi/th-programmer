// AMBEDiagnostics.swift — Parameter-level inspection of the AMBE 2400 codec.
//
// This module is the bridge between our encoder's internal state and the
// parameter-level fields that the mbelib decoder extracts from real frames.
// It lets us compare what our open-source encoder picks for b0..b8 versus
// what a real hardware encoder would produce for the same acoustic content.

import Foundation
#if canImport(ambe_encoder)
import ambe_encoder
#endif
#if canImport(mbelib)
import mbelib
#endif

/// Parameter-level snapshot of a single AMBE 3600x2400 frame.
struct AMBEParameters: Equatable, CustomStringConvertible {
    /// Pitch index 0..125 (126/127 = tone frames).
    var b0: Int
    /// V/UV pattern index 0..15.
    var b1: Int
    /// Gain delta index 0..63.
    var b2: Int
    /// PRBA24 codebook index 0..511.
    var b3: Int
    /// PRBA58 codebook index 0..127.
    var b4: Int
    /// HOC5 codebook index 0..15.
    var b5: Int
    /// HOC6 codebook index 0..15.
    var b6: Int
    /// HOC7 codebook index 0..15.
    var b7: Int
    /// HOC8 codebook index — even-only 0,2,4,...,14 (LSB forced to 0 per patent).
    var b8: Int

    var description: String {
        return String(format: "b0=%3d b1=%2d b2=%2d b3=%3d b4=%3d b5=%2d b6=%2d b7=%2d b8=%2d",
                      b0, b1, b2, b3, b4, b5, b6, b7, b8)
    }

    /// Per-parameter absolute differences to another snapshot.
    /// Useful for finding WHICH parameter is drifting most between a reference
    /// frame and our encoder's output.
    func diff(_ other: AMBEParameters) -> [(name: String, ours: Int, ref: Int, delta: Int)] {
        return [
            ("b0", b0, other.b0, abs(b0 - other.b0)),
            ("b1", b1, other.b1, abs(b1 - other.b1)),
            ("b2", b2, other.b2, abs(b2 - other.b2)),
            ("b3", b3, other.b3, abs(b3 - other.b3)),
            ("b4", b4, other.b4, abs(b4 - other.b4)),
            ("b5", b5, other.b5, abs(b5 - other.b5)),
            ("b6", b6, other.b6, abs(b6 - other.b6)),
            ("b7", b7, other.b7, abs(b7 - other.b7)),
            ("b8", b8, other.b8, abs(b8 - other.b8)),
        ]
    }
}

/// Extended snapshot with floating-point intermediates captured during encode.
struct AMBEEncoderSnapshot: CustomStringConvertible {
    let params: AMBEParameters
    let w0: Float        // pitch in radians/sample
    let L: Int           // number of harmonics
    let f0: Float        // fundamental in cycles/sample
    let gamma: Float     // gain
    let Ml: [Float]      // 57-element spectral amplitudes
    let log2Ml: [Float]  // 57-element log2 amplitudes
    let Vl: [Int]        // 57-element per-harmonic voicing (0/1)

    var description: String {
        var lines = [String]()
        lines.append("params: \(params)")
        lines.append(String(format: "w0=%.6f L=%d f0=%.6f gamma=%.3f", w0, L, f0, gamma))
        var voicing = ""
        for i in 1...min(L, 56) {
            voicing += Vl[i] == 1 ? "V" : "U"
        }
        lines.append("voicing: \(voicing)")
        var mlStr = ""
        for i in 1...min(L, 8) {
            mlStr += String(format: " %7.1f", Ml[i])
        }
        lines.append("Ml[1..\(min(L,8))]:\(mlStr)")
        return lines.joined(separator: "\n")
    }
}

/// Diagnostic helpers for the AMBE encoder.
enum AMBEDiagnostics {

    /// Run the encoder on a single PCM frame and return BOTH the 9-byte
    /// output and a full parameter snapshot (what the encoder picked internally).
    ///
    /// - Parameters:
    ///   - pcm: 160 Int16 samples (20 ms @ 8 kHz)
    ///   - state: mutable encoder state (carries inter-frame prediction)
    /// - Returns: nil if `pcm.count != 160`
    static func encodeWithSnapshot(
        pcm: [Int16],
        state: inout ambe_encoder_state
    ) -> (ambe: Data, snapshot: AMBEEncoderSnapshot)? {
        guard pcm.count == 160 else { return nil }
        var ambe = [UInt8](repeating: 0, count: 9)
        var snap = ambe_encoder_snapshot()
        pcm.withUnsafeBufferPointer { pcmPtr in
            ambe.withUnsafeMutableBufferPointer { ambePtr in
                ambe_encode_frame_with_snapshot(&state, pcmPtr.baseAddress!, ambePtr.baseAddress!, &snap)
            }
        }

        let params = AMBEParameters(
            b0: Int(snap.b0),
            b1: Int(snap.b1),
            b2: Int(snap.b2),
            b3: Int(snap.b3),
            b4: Int(snap.b4),
            b5: Int(snap.b5),
            b6: Int(snap.b6),
            b7: Int(snap.b7),
            b8: Int(snap.b8)
        )

        // Copy the C float arrays into Swift arrays.
        let mlTuple = snap.Ml
        let log2Tuple = snap.log2Ml
        let vlTuple = snap.Vl
        var mlArray = [Float](repeating: 0, count: 57)
        var log2Array = [Float](repeating: 0, count: 57)
        var vlArray = [Int](repeating: 0, count: 57)
        withUnsafeBytes(of: mlTuple) { ptr in
            let floats = ptr.bindMemory(to: Float.self)
            for i in 0..<57 { mlArray[i] = floats[i] }
        }
        withUnsafeBytes(of: log2Tuple) { ptr in
            let floats = ptr.bindMemory(to: Float.self)
            for i in 0..<57 { log2Array[i] = floats[i] }
        }
        withUnsafeBytes(of: vlTuple) { ptr in
            let ints = ptr.bindMemory(to: Int32.self)
            for i in 0..<57 { vlArray[i] = Int(ints[i]) }
        }

        let snapshot = AMBEEncoderSnapshot(
            params: params,
            w0: snap.w0,
            L: Int(snap.L),
            f0: snap.f0,
            gamma: snap.gamma,
            Ml: mlArray,
            log2Ml: log2Array,
            Vl: vlArray
        )

        return (ambe: Data(ambe), snapshot: snapshot)
    }

    /// Extract the b0..b8 parameters from raw AMBE bytes by running the full
    /// decoder front end (deinterleave → Golay → PRNG → Golay → bit layout).
    /// Use this on REAL frames captured from the air to get ground-truth
    /// parameter values for comparison with our encoder output.
    ///
    /// - Returns: nil if ambeBytes is not 9 bytes
    static func extractParameters(from ambeBytes: Data) -> (params: AMBEParameters, c0Errs: Int, c1Errs: Int, isTone: Bool)? {
        guard ambeBytes.count == 9 else { return nil }
        var out = ambe_extracted_params()
        let ok = ambeBytes.withUnsafeBytes { (buf: UnsafeRawBufferPointer) -> Int32 in
            let u8 = buf.bindMemory(to: UInt8.self).baseAddress!
            return ambe_extract_params(u8, &out)
        }
        guard ok == 0 else { return nil }
        let params = AMBEParameters(
            b0: Int(out.b0), b1: Int(out.b1), b2: Int(out.b2),
            b3: Int(out.b3), b4: Int(out.b4), b5: Int(out.b5),
            b6: Int(out.b6), b7: Int(out.b7), b8: Int(out.b8)
        )
        return (params: params,
                c0Errs: Int(out.golay_errs_c0),
                c1Errs: Int(out.golay_errs_c1),
                isTone: out.is_tone != 0)
    }

    /// Decode a real AMBE frame to PCM (via mbelib), then feed that PCM back
    /// through our encoder and compare the parameter choices. This is the
    /// key diagnostic: for the same acoustic content, do we pick the same
    /// quantization indices as whatever produced the original frame?
    ///
    /// Prints a per-parameter diff to stdout.
    ///
    /// - Parameter realFrames: a sequence of 9-byte AMBE frames captured from
    ///   the air (e.g. from a reflector RX session).
    static func compareAgainstReference(realFrames: [Data]) {
        print("=== AMBE Parameter Comparison ===")
        print("reference frame count: \(realFrames.count)")
        print()

        let codec = AMBECodec()
        var encState = ambe_encoder_state()
        ambe_encoder_init(&encState)

        var frameIdx = 0
        var deltaTotals = [Int](repeating: 0, count: 9)
        let paramNames = ["b0", "b1", "b2", "b3", "b4", "b5", "b6", "b7", "b8"]

        for frame in realFrames {
            frameIdx += 1
            guard let ref = extractParameters(from: frame) else {
                print("[frame \(frameIdx)] extraction failed")
                continue
            }
            if ref.isTone {
                print("[frame \(frameIdx)] TONE frame — skipping")
                continue
            }
            guard let pcm = codec.decode(ambeBytes: frame) else {
                print("[frame \(frameIdx)] mbelib decode failed")
                continue
            }
            guard let ourResult = encodeWithSnapshot(pcm: pcm, state: &encState) else {
                print("[frame \(frameIdx)] our encode failed")
                continue
            }

            let diffs = ourResult.snapshot.params.diff(ref.params)
            var line = String(format: "[frame %3d] ref: %@", frameIdx, ref.params.description)
            print(line)
            line = String(format: "           our: %@", ourResult.snapshot.params.description)
            print(line)
            var deltaStr = "           diff:"
            for (i, d) in diffs.enumerated() {
                deltaStr += String(format: " %@=%+d", d.name, ourResult.snapshot.params[keyPath: \.b0] == 0 ? 0 : (d.ours - d.ref))
                deltaTotals[i] += d.delta
                _ = deltaTotals
            }
            print(deltaStr)
        }

        print()
        print("=== Parameter drift summary ===")
        for (i, name) in paramNames.enumerated() {
            print(String(format: "  %@ total abs delta across frames: %d", name, deltaTotals[i]))
        }
    }
}
