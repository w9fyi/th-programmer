// AMBECodec.swift — Swift wrapper around mbelib-neo for the AMBE 3600x2400 (D-STAR) codec

import Foundation
#if canImport(mbelib)
import mbelib
#endif
#if canImport(ambe_encoder)
import ambe_encoder
#endif

/// Decodes and encodes AMBE 3600x2400 voice frames used by D-STAR.
/// Each frame is 9 bytes (72 bits) of AMBE data → 160 PCM samples (20ms @ 8kHz).
final class AMBECodec: @unchecked Sendable {

    nonisolated deinit {}

    private var curMp = mbe_parms()
    private var prevMp = mbe_parms()
    private var prevMpEnhanced = mbe_parms()
    private var encoderState = ambe_encoder_state()

    init() {
        mbe_initMbeParms(&curMp, &prevMp, &prevMpEnhanced)
        ambe_encoder_init(&encoderState)
    }

    /// Reset codec state (call between transmissions).
    func reset() {
        resetDecoder()
        ambe_encoder_init(&encoderState)
    }

    /// Forget the voice decoded last, and leave a transmission alone.
    func resetDecoder() {
        mbe_initMbeParms(&curMp, &prevMp, &prevMpEnhanced)
    }

    // MARK: - Decode (AMBE → PCM)

    /// Decode a 9-byte AMBE 3600x2400 frame into 160 Int16 PCM samples (20ms @ 8kHz).
    /// Returns nil if the input is not exactly 9 bytes.
    func decode(ambeBytes: Data) -> [Int16]? {
        decodeFloat(ambeBytes: ambeBytes)?.map {
            Int16(clamping: Int(($0 * AutomaticLevel.normalGain).rounded()))
        }
    }

    /// Decode a frame without rounding it or cutting off its peaks. The samples
    /// still need a gain, normally `AutomaticLevel.normalGain`.
    func decodeFloat(ambeBytes: Data) -> [Float]? {
        guard ambeBytes.count == 9 else { return nil }
        var frame = [FrameRow](repeating: Self.emptyRow, count: 4)
        var parameters = [CChar](repeating: 0, count: 49)
        var samples = [Float](repeating: 0, count: 160)
        var result = mbe_process_result()
        guard mbe_decodeDStarDVData([UInt8](ambeBytes), &frame) == 0,
              mbe_processAmbe3600x2400Framef(&samples, &result, frame, &parameters,
                                             &curMp, &prevMp, &prevMpEnhanced) >= 0
        else { return nil }
        return samples
    }

    /// One of the four rows of 24 bits the decoder splits a frame into.
    private typealias FrameRow = (CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
                                  CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
                                  CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar)
    private static let emptyRow: FrameRow = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

    /// Generate 160 samples of silence.
    func decodeSilence() -> [Int16] {
        var aout_buf = [Int16](repeating: 0, count: 160)
        aout_buf.withUnsafeMutableBufferPointer { ptr in
            mbe_synthesizeSilence(ptr.baseAddress!)
        }
        return aout_buf
    }

    // MARK: - Encode (PCM → AMBE)

    /// Encode 160 Int16 PCM samples into a 9-byte AMBE 3600x2400 (D-STAR) frame.
    /// Uses the open-source AMBE encoder (ambe_encoder C library).
    ///
    /// **Known limitation:** the open-source encoder produces bit-valid D-STAR
    /// voice frames that pass Golay FEC and decode through mbelib to full-volume
    /// audio in round-trip tests, but real hardware AMBE decoders (DV3000/DVSI
    /// chips in TH-D75, ID-5100, etc.) cannot turn the output into intelligible
    /// speech. mbelib is a permissive reverse-engineered decoder; hardware chips
    /// use the original patent-protected reference algorithms that our quantizer
    /// only approximates. Packet delivery to reflectors works (callsign appears
    /// in heard lists), but received audio is silent/unintelligible on real
    /// radios. For real D-STAR TX, use MMDVM terminal mode instead, which lets
    /// the TH-D75's hardware AMBE chip encode the voice.
    func encode(pcm: [Int16]) -> Data {
        guard pcm.count == 160 else {
            // Return silence frame for invalid input
            return Data([0x9E, 0x8D, 0x32, 0x88, 0x26, 0x1A, 0x3F, 0x61, 0xE8])
        }
        var ambe = [UInt8](repeating: 0, count: 9)
        pcm.withUnsafeBufferPointer { pcmPtr in
            ambe.withUnsafeMutableBufferPointer { ambePtr in
                ambe_encode_frame(&encoderState, pcmPtr.baseAddress!, ambePtr.baseAddress!)
            }
        }
        return Data(ambe)
    }
}
