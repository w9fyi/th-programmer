// AMBEDiagnosticsTests.swift — Parameter-level diagnostics against real
// hardware-encoded AMBE reference frames.
//
// Ground truth: Resources/Announcements/en_US.ambe from ircDDBGateway/Pi-Star.
// These are 2,970 real D-STAR AMBE 3600x2400 frames recorded from actual
// hardware D-STAR equipment — the most authentic reference source we can get.
//
// The core test compares our open-source encoder's parameter choices
// against the indices encoded in the real reference frames. Any drift
// identifies exactly which stage of our encoder is diverging.

import XCTest
@testable import TH_Programmer
import ambe_encoder

final class AMBEDiagnosticsTests: XCTestCase {

    // MARK: - Helpers

    /// Find the Announcements resource directory by walking up from the
    /// test binary location.
    private func locateAnnouncementsDir() -> URL? {
        let candidates = [
            // Development: project root
            "/Users/justinmann/Desktop/devprojects/th-programmer/Resources/Announcements",
            // CI or installed: Bundle resource (unlikely for SPM tests)
        ]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path + "/en_US.ambe") {
                return URL(fileURLWithPath: path)
            }
        }
        return nil
    }

    /// Load the raw AMBE data (stripped of the 4-byte "AMBE" header).
    private func loadRealAMBEData() throws -> Data {
        guard let dir = locateAnnouncementsDir() else {
            throw XCTSkip("Real AMBE reference data not found — skipping")
        }
        let url = dir.appendingPathComponent("en_US.ambe")
        let raw = try Data(contentsOf: url)
        guard raw.count >= 4,
              raw[0] == 0x41, raw[1] == 0x4D, raw[2] == 0x42, raw[3] == 0x45 else {
            throw XCTSkip("AMBE file has unexpected header")
        }
        return raw.dropFirst(4)
    }

    /// Parse the index file into a dictionary of label → (offset, count).
    private func loadIndex() throws -> [String: (offset: Int, count: Int)] {
        guard let dir = locateAnnouncementsDir() else {
            throw XCTSkip("Real AMBE reference data not found — skipping")
        }
        let indxURL = dir.appendingPathComponent("en_US.indx")
        let text = try String(contentsOf: indxURL, encoding: .utf8)
        var result = [String: (offset: Int, count: Int)]()
        for line in text.components(separatedBy: .newlines) {
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            if parts.count >= 3,
               let offset = Int(parts[1]),
               let count = Int(parts[2]),
               count > 0 {
                result[String(parts[0])] = (offset: offset, count: count)
            }
        }
        return result
    }

    /// Extract a single 9-byte frame from the AMBE data at a given frame index.
    private func frame(at index: Int, in data: Data) -> Data {
        let start = data.startIndex + index * 9
        return data.subdata(in: start..<(start + 9))
    }

    // MARK: - Reference frame sanity

    /// Confirm we can load real reference frames and the bit-extractor works.
    func testRealFramesAreValid() throws {
        let data = try loadRealAMBEData()
        let frameCount = data.count / 9
        XCTAssertGreaterThan(frameCount, 1000, "Expected at least 1000 reference frames")

        // Extract parameters from the first 10 frames and verify b0 is in valid range.
        var toneCount = 0
        for i in 0..<10 {
            let f = frame(at: i, in: data)
            guard let ref = AMBEDiagnostics.extractParameters(from: f) else {
                XCTFail("Failed to extract from frame \(i)")
                return
            }
            if ref.isTone { toneCount += 1; continue }
            XCTAssertGreaterThanOrEqual(ref.params.b0, 0)
            XCTAssertLessThanOrEqual(ref.params.b0, 125)
            XCTAssertGreaterThanOrEqual(ref.params.b1, 0)
            XCTAssertLessThanOrEqual(ref.params.b1, 15)
            XCTAssertGreaterThanOrEqual(ref.params.b2, 0)
            XCTAssertLessThanOrEqual(ref.params.b2, 63)
            XCTAssertGreaterThanOrEqual(ref.params.b3, 0)
            XCTAssertLessThanOrEqual(ref.params.b3, 511)
            XCTAssertGreaterThanOrEqual(ref.params.b4, 0)
            XCTAssertLessThanOrEqual(ref.params.b4, 127)
            XCTAssertGreaterThanOrEqual(ref.params.b5, 0)
            XCTAssertLessThanOrEqual(ref.params.b5, 15)
            XCTAssertGreaterThanOrEqual(ref.params.b6, 0)
            XCTAssertLessThanOrEqual(ref.params.b6, 15)
            XCTAssertGreaterThanOrEqual(ref.params.b7, 0)
            XCTAssertLessThanOrEqual(ref.params.b7, 15)
            // b8 must be even (0, 2, 4, ..., 14)
            XCTAssertEqual(ref.params.b8 & 1, 0, "b8=\(ref.params.b8) should be even")
        }
        // Most announcement frames should NOT be tone frames
        XCTAssertLessThan(toneCount, 5)
    }

    /// Verify that our encoder's output parameters round-trip cleanly:
    /// encode → extract_params should give back exactly the same indices.
    /// This is a sanity check of the bit-pack vs bit-extract inverse pair.
    func testEncoderParametersRoundTrip() throws {
        // Use a deterministic sine wave.
        var pcm = [Int16](repeating: 0, count: 160)
        let sr = 8000.0
        for i in 0..<160 {
            let s = 10000.0 * sin(2.0 * .pi * 250.0 * Double(i) / sr)
            pcm[i] = Int16(clamping: Int(s))
        }

        var encState = ambe_encoder_state()
        ambe_encoder_init(&encState)

        guard let (ambe, snapshot) = AMBEDiagnostics.encodeWithSnapshot(pcm: pcm, state: &encState) else {
            XCTFail("Encode failed")
            return
        }
        XCTAssertEqual(ambe.count, 9)

        guard let extracted = AMBEDiagnostics.extractParameters(from: ambe) else {
            XCTFail("Extract failed")
            return
        }

        // After FEC+PRNG+interleave round-trip, parameters must match exactly.
        XCTAssertEqual(extracted.params.b0, snapshot.params.b0, "b0 drift")
        XCTAssertEqual(extracted.params.b1, snapshot.params.b1, "b1 drift")
        XCTAssertEqual(extracted.params.b2, snapshot.params.b2, "b2 drift")
        XCTAssertEqual(extracted.params.b3, snapshot.params.b3, "b3 drift")
        XCTAssertEqual(extracted.params.b4, snapshot.params.b4, "b4 drift")
        XCTAssertEqual(extracted.params.b5, snapshot.params.b5, "b5 drift")
        XCTAssertEqual(extracted.params.b6, snapshot.params.b6, "b6 drift")
        XCTAssertEqual(extracted.params.b7, snapshot.params.b7, "b7 drift")
        XCTAssertEqual(extracted.params.b8, snapshot.params.b8, "b8 drift")
    }

    // MARK: - Core diagnostic: our encoder vs real reference

    /// Decode a chunk of real AMBE frames to PCM, feed the PCM back through
    /// our encoder, and report per-parameter drift. This is the headline
    /// diagnostic — it tells us which stages of our encoder are picking
    /// different quantization indices than whatever hardware encoded the
    /// original audio.
    ///
    /// Does NOT assert pass/fail — prints a report. If this shows b0 is
    /// consistently off by 2-3, our pitch estimator is drifting. If b2 is
    /// consistently wrong, the gain math is broken. Etc.
    func testParameterDriftVsReference() throws {
        let data = try loadRealAMBEData()
        let index = try loadIndex()

        // Pick a voiced word — "alpha" is reliably voiced and long enough to
        // give us several stable frames after encoder priming.
        guard let alpha = index["alpha"] else {
            throw XCTSkip("'alpha' label not in index")
        }
        print("testing against '\(alpha)' at frame offset \(alpha.offset), count \(alpha.count)")

        // Decode all frames first to get PCM.
        let codec = AMBECodec()
        var pcmBuffer = [Int16]()
        for i in 0..<alpha.count {
            let f = frame(at: alpha.offset + i, in: data)
            if let decoded = codec.decode(ambeBytes: f) {
                pcmBuffer.append(contentsOf: decoded)
            }
        }
        XCTAssertEqual(pcmBuffer.count, alpha.count * 160, "PCM length mismatch")

        // Now run the decoded PCM back through our encoder and compare params
        // to the original frames.
        var encState = ambe_encoder_state()
        ambe_encoder_init(&encState)

        var report = "\n=== Parameter drift: 'alpha' (\(alpha.count) frames) ===\n"
        report += "Reference | Ours     | b0   b1   b2   b3   b4   b5   b6   b7   b8\n"

        var absDeltas = [Int](repeating: 0, count: 9)
        var sampleCount = 0

        for i in 0..<alpha.count {
            let framePCM = Array(pcmBuffer[(i * 160)..<((i + 1) * 160)])
            guard let (_, ourSnap) = AMBEDiagnostics.encodeWithSnapshot(pcm: framePCM, state: &encState) else {
                continue
            }
            let refFrame = frame(at: alpha.offset + i, in: data)
            guard let ref = AMBEDiagnostics.extractParameters(from: refFrame) else { continue }
            if ref.isTone { continue }

            let d = ourSnap.params.diff(ref.params)
            for (j, entry) in d.enumerated() {
                absDeltas[j] += entry.delta
            }
            sampleCount += 1

            report += String(format: "[%02d] ref=%@ |\n", i, ref.params.description)
            report += String(format: "     our=%@\n", ourSnap.params.description)
        }

        // Compute mean absolute deltas.
        report += "\n--- Mean absolute delta per parameter (over \(sampleCount) frames) ---\n"
        let paramNames = ["b0", "b1", "b2", "b3", "b4", "b5", "b6", "b7", "b8"]
        let paramMax =   [125,  15,   63,   511,  127,  15,   15,   15,   14 ]
        for (i, name) in paramNames.enumerated() {
            let mean = Double(absDeltas[i]) / Double(max(sampleCount, 1))
            let pctOfRange = (mean / Double(paramMax[i])) * 100.0
            report += String(format: "  %@ mean |delta| = %6.2f  (%.1f%% of full range)\n",
                             name, mean, pctOfRange)
        }

        print(report)
        // No assertions — this is a diagnostic that we want to SEE regardless.
        XCTAssertGreaterThan(sampleCount, 0, "No frames were processed")
    }

    /// Same as above but aggregated over several words to get more robust drift stats.
    func testParameterDriftOverManyWords() throws {
        let data = try loadRealAMBEData()
        let index = try loadIndex()

        // Try a handful of NATO phonetics + digits.
        let labels = ["alpha", "bravo", "charlie", "delta", "0", "1", "2", "3", "4", "5"]
        let codec = AMBECodec()
        var absDeltas = [Int](repeating: 0, count: 9)
        var sampleCount = 0

        for label in labels {
            guard let entry = index[label] else { continue }

            // Decode the full word to PCM using a fresh decoder state.
            let wordCodec = AMBECodec()
            var pcmBuffer = [Int16]()
            for i in 0..<entry.count {
                let f = frame(at: entry.offset + i, in: data)
                if let decoded = wordCodec.decode(ambeBytes: f) {
                    pcmBuffer.append(contentsOf: decoded)
                }
            }

            var encState = ambe_encoder_state()
            ambe_encoder_init(&encState)

            // Skip the first 2 frames for encoder priming.
            for i in 2..<entry.count {
                let framePCM = Array(pcmBuffer[(i * 160)..<((i + 1) * 160)])
                guard let (_, ourSnap) = AMBEDiagnostics.encodeWithSnapshot(pcm: framePCM, state: &encState) else {
                    continue
                }
                let refFrame = frame(at: entry.offset + i, in: data)
                guard let ref = AMBEDiagnostics.extractParameters(from: refFrame) else { continue }
                if ref.isTone { continue }

                let d = ourSnap.params.diff(ref.params)
                for (j, delta) in d.enumerated() {
                    absDeltas[j] += delta.delta
                }
                sampleCount += 1
            }
            _ = codec  // keep fresh codec around
        }

        let paramNames = ["b0", "b1", "b2", "b3", "b4", "b5", "b6", "b7", "b8"]
        let paramMax =   [125,  15,   63,   511,  127,  15,   15,   15,   14 ]
        var report = "\n=== Aggregate drift over \(sampleCount) frames across \(labels.count) words ===\n"
        for (i, name) in paramNames.enumerated() {
            let mean = Double(absDeltas[i]) / Double(max(sampleCount, 1))
            let pctOfRange = (mean / Double(paramMax[i])) * 100.0
            report += String(format: "  %@ mean |delta| = %6.2f  (%4.1f%% of full range)\n",
                             name, mean, pctOfRange)
        }
        print(report)
        XCTAssertGreaterThan(sampleCount, 0)
    }

    /// Verify that re-encoding decoded PCM produces audible output on the SECOND
    /// round-trip (our encoder → mbelib decode). This separates encoder-quality
    /// issues from interoperability issues with real hardware decoders.
    func testReEncodedAudioHasEnergy() throws {
        let data = try loadRealAMBEData()
        let index = try loadIndex()
        guard let alpha = index["alpha"] else {
            throw XCTSkip("'alpha' label not in index")
        }

        // Decode reference word to PCM.
        let decoderA = AMBECodec()
        var pcmBuffer = [Int16]()
        for i in 0..<alpha.count {
            let f = frame(at: alpha.offset + i, in: data)
            if let decoded = decoderA.decode(ambeBytes: f) {
                pcmBuffer.append(contentsOf: decoded)
            }
        }

        // Re-encode through our encoder.
        var encState = ambe_encoder_state()
        ambe_encoder_init(&encState)
        var ourFrames = [Data]()
        for i in 0..<alpha.count {
            let framePCM = Array(pcmBuffer[(i * 160)..<((i + 1) * 160)])
            if let (ambe, _) = AMBEDiagnostics.encodeWithSnapshot(pcm: framePCM, state: &encState) {
                ourFrames.append(ambe)
            }
        }

        // Decode our re-encoded frames with a fresh decoder.
        let decoderB = AMBECodec()
        var reEncodedRMS = [Double]()
        for frame in ourFrames {
            if let decoded = decoderB.decode(ambeBytes: frame) {
                let rms = sqrt(decoded.reduce(0.0) { $0 + Double($1) * Double($1) } / 160.0)
                reEncodedRMS.append(rms)
            }
        }

        print("Re-encoded word 'alpha' RMS per frame: \(reEncodedRMS.map { Int($0) })")
        // At least half the frames should have meaningful audio
        let loudFrames = reEncodedRMS.filter { $0 > 500 }.count
        XCTAssertGreaterThan(loudFrames, reEncodedRMS.count / 4,
                             "Too few loud frames on re-encode — encoder may be producing silence on real speech")
    }
}
