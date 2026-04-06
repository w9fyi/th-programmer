// AMBECodec.swift — Swift wrapper around mbelib for AMBE 3600x2450 (D-STAR) codec

import Foundation
#if canImport(mbelib)
import mbelib
#endif
#if canImport(ambe_encoder)
import ambe_encoder
#endif

/// Decodes and encodes AMBE 3600x2450 voice frames used by D-STAR.
/// Each frame is 9 bytes (72 bits) of AMBE data → 160 PCM samples (20ms @ 8kHz).
final class AMBECodec: @unchecked Sendable {

    nonisolated deinit {}

    private var curMp = mbe_parms()
    private var prevMp = mbe_parms()
    private var prevMpEnhanced = mbe_parms()
    private var encoderState = ambe_encoder_state()

    /// Quality setting for mbelib synthesis (3 = best, 1 = fastest).
    private let uvQuality: Int32 = 3

    init() {
        mbe_initMbeParms(&curMp, &prevMp, &prevMpEnhanced)
        ambe_encoder_init(&encoderState)
    }

    /// Reset codec state (call between transmissions).
    func reset() {
        mbe_initMbeParms(&curMp, &prevMp, &prevMpEnhanced)
        ambe_encoder_init(&encoderState)
    }

    // MARK: - Decode (AMBE → PCM)

    /// Decode a 9-byte AMBE 3600x2450 frame into 160 Int16 PCM samples (20ms @ 8kHz).
    /// Returns nil if the input is not exactly 9 bytes.
    func decode(ambeBytes: Data) -> [Int16]? {
        guard ambeBytes.count == 9 else { return nil }

        // Convert 9 bytes (72 bits) into the ambe_fr[4][24] bit matrix
        var ambe_fr = Array(repeating: Array(repeating: CChar(0), count: 24), count: 4)
        var ambe_d = Array(repeating: CChar(0), count: 49)

        // Deinterleave 72 bits into the 4x24 frame matrix
        let bytes = Array(ambeBytes)
        deinterleaveAmbe3600x2450(bytes: bytes, ambe_fr: &ambe_fr)

        // Decode using mbelib
        var aout_buf = [Int16](repeating: 0, count: 160)
        var errs: Int32 = 0
        var errs2: Int32 = 0
        var err_str = [CChar](repeating: 0, count: 64)

        // Flatten ambe_fr[4][24] into contiguous char[96] for mbelib
        var flatFr = [CChar](repeating: 0, count: 96)
        for i in 0..<4 {
            for j in 0..<24 {
                flatFr[i * 24 + j] = ambe_fr[i][j]
            }
        }

        flatFr.withUnsafeMutableBufferPointer { frPtr in
            ambe_d.withUnsafeMutableBufferPointer { dPtr in
                aout_buf.withUnsafeMutableBufferPointer { outPtr in
                    err_str.withUnsafeMutableBufferPointer { errPtr in
                        // Cast flat array to the expected char(*)[24] type
                        let fr2d = UnsafeMutableRawPointer(frPtr.baseAddress!)
                            .bindMemory(to: (CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
                                             CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
                                             CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar).self,
                                        capacity: 4)
                        // D-STAR uses AMBE 3600x2400, NOT 3600x2450 (which is DMR)
                        mbe_processAmbe3600x2400Frame(
                            outPtr.baseAddress!, &errs, &errs2,
                            errPtr.baseAddress!,
                            fr2d, dPtr.baseAddress!,
                            &curMp, &prevMp, &prevMpEnhanced,
                            uvQuality
                        )
                    }
                }
            }
        }

        return aout_buf
    }

    /// Generate 160 samples of silence.
    func decodeSilence() -> [Int16] {
        var aout_buf = [Int16](repeating: 0, count: 160)
        aout_buf.withUnsafeMutableBufferPointer { ptr in
            mbe_synthesizeSilence(ptr.baseAddress!)
        }
        return aout_buf
    }

    // MARK: - Bit Deinterleaving

    /// DSD dW table — row assignments for each of the 72 input bits.
    /// From szechyjs/dsd include/dstar_const.h (canonical D-STAR AMBE 3600x2450 deinterleave).
    /// Populates all 4 rows: C0(24 bits), C1(23 bits), C2(11 bits), C3(14 bits).
    private static let dW: [Int] = [
        0, 0, 3, 2, 1, 1, 0, 0, 1, 1, 0, 0,
        3, 2, 1, 1, 3, 2, 1, 1, 0, 0, 3, 2,
        0, 0, 3, 2, 1, 1, 0, 0, 1, 1, 0, 0,
        3, 2, 1, 1, 3, 2, 1, 1, 0, 0, 3, 2,
        0, 0, 3, 2, 1, 1, 0, 0, 1, 1, 0, 0,
        3, 2, 1, 1, 3, 3, 2, 1, 0, 0, 3, 3
    ]

    /// DSD dX table — column assignments for each of the 72 input bits.
    private static let dX: [Int] = [
        10, 22, 11,  9, 10, 22, 11, 23,  8, 20,  9, 21,
        10,  8,  9, 21,  8,  6,  7, 19,  8, 20,  9,  7,
         6, 18,  7,  5,  6, 18,  7, 19,  4, 16,  5, 17,
         6,  4,  5, 17,  4,  2,  3, 15,  4, 16,  5,  3,
         2, 14,  3,  1,  2, 14,  3, 15,  0, 12,  1, 13,
         2,  0,  1, 13,  0, 12, 10, 11,  0, 12,  1, 13
    ]

    /// Deinterleave 9 bytes (72 bits) of AMBE data into the ambe_fr[4][24] bit matrix.
    /// Uses the DSD/DroidStar dW/dX tables with LSB-first bit extraction.
    /// D-STAR AMBE uses LSB-first: bit 0 = LSB of byte 0 (confirmed by DroidStar process_2400x1200).
    /// Note: DMR/P25 AMBE+2 uses MSB-first — these are different!
    private func deinterleaveAmbe3600x2450(bytes: [UInt8], ambe_fr: inout [[CChar]]) {
        for bitIndex in 0..<72 {
            let byteIndex = bitIndex / 8
            let bitOffset = bitIndex % 8  // LSB-first (D-STAR bit ordering, per DroidStar)
            let bit = CChar((bytes[byteIndex] >> bitOffset) & 1)
            let row = Self.dW[bitIndex]
            let col = Self.dX[bitIndex]
            ambe_fr[row][col] = bit
        }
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
