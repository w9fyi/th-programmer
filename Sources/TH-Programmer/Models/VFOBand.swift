// VFOBand.swift — What a TH-D75 keeps for each band of its VFOs
//
// Each band of each VFO has a record laid out like a memory channel: the
// frequency, the offset at byte 4, and the mode and the narrow switch in
// byte 9. The radio also keeps a copy of the record in use, so a change goes
// into that copy too. Found on a TH-D75, 27 December 2026.

import Foundation

struct VFOBand {
    let name: String
    private let record: Int
    private let isBandB: Bool
    /// Megahertz the record can be tuned to.
    private let range: Range<UInt32>

    /// Menu 100, on band A only.
    static let limits: [(name: String, range: ClosedRange<Int>)] =
        [("144 MHz", 136...173), ("220 MHz", 216...259), ("430 MHz", 410...469)]

    private static let a144 = VFOBand(name: "A Band, 144 MHz", record: 0x400, isBandB: false, range: 136..<174)
    private static let a220 = VFOBand(name: "A Band, 220 MHz", record: 0x430, isBandB: false, range: 216..<260)
    private static let a430 = VFOBand(name: "A Band, 430 MHz", record: 0x460, isBandB: false, range: 410..<470)
    private static let bHF = VFOBand(name: "B Band, HF", record: 0x4C0, isBandB: true, range: 2..<30)
    private static let b144 = VFOBand(name: "B Band, 144 MHz", record: 0x590, isBandB: true, range: 136..<174)
    private static let b430 = VFOBand(name: "B Band, 430 MHz", record: 0x630, isBandB: true, range: 410..<470)

    /// Menu 140: the bands that can transmit.
    static let offsets = [a144, a220, a430, b144, b430]
    /// Menu 103: the bands Kenwood's manual names.
    static let narrow = [a144, a430, bHF, b144, b430]

    func offset(in image: Data) -> [UInt8] { (4..<8).map { image.uint8(at: record + $0) } }

    func setOffset(_ bytes: [UInt8], in image: inout Data) {
        for start in records(in: image) {
            for (i, byte) in bytes.prefix(4).enumerated() { image.setUInt8(byte, at: start + 4 + i) }
        }
    }

    func isNarrow(in image: Data) -> Bool { image.uint8(at: record + 9) & 0x08 != 0 }

    /// Also turns FM into NFM or back, as the radio does. Other modes stay.
    func setNarrow(_ narrow: Bool, in image: inout Data) {
        for start in records(in: image) {
            var byte = image.uint8(at: start + 9)
            byte = narrow ? byte | 0x08 : byte & ~0x08
            let mode = (byte >> 4) & 0x07
            if narrow, mode == 0 { byte |= 0x60 }
            if !narrow, mode == 6 { byte &= ~0x70 }
            image.setUInt8(byte, at: start + 9)
        }
    }

    /// The band's own record, and the copy in use if the VFO is on this band.
    private func records(in image: Data) -> [Int] {
        let copy = isBandB ? 0x328 : 0x300, selection = isBandB ? 0x363 : 0x353
        let isInUse = image.uint8(at: selection) == 0 && range.contains(image.uint32LE(at: copy) / 1_000_000)
        return isInUse ? [record, copy] : [record]
    }
}
