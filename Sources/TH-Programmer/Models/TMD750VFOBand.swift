// TMD750VFOBand.swift — What a TM-D750 keeps for each band of its VFOs
//
// Each VFO band has a record laid out like a memory channel. The radio works
// with a copy of the record in use, one for each side, and stores that copy
// over the record later. So a change goes into the copy too. Compared with 13
// copies of a real TM-D750's memory, firmware 1.03.

import Foundation

struct TMD750VFOBand {
    let name: String
    /// The number the radio gives the band: 0 to 3 on band A, 4 to 9 on band B.
    let index: Int
    /// Of PM Off, as in the menu tables.
    let record: Int

    /// The record a side works with, in any mode: VFO, memory, CALL or DR.
    static let copyA = 0x50100, copyB = 0x50128

    /// The bands a TM-D750A transmits FM on.
    static let transmitting = [
        TMD750VFOBand(name: "A Band, 144 MHz", index: 1, record: 0x50230),
        TMD750VFOBand(name: "A Band, 220 MHz", index: 2, record: 0x50260),
        TMD750VFOBand(name: "A Band, 430 MHz", index: 3, record: 0x50290),
        TMD750VFOBand(name: "B Band, 144 MHz", index: 5, record: 0x50330),
        TMD750VFOBand(name: "B Band, 200 and 300 MHz", index: 7, record: 0x50390),
        TMD750VFOBand(name: "B Band, 430 MHz", index: 8, record: 0x503C0),
    ]

    /// Where the copy is, if the side is in VFO mode on this band. The
    /// frequency tells VFO mode from CALL mode, which the radio marks alike.
    func copy(in image: Data, profile: Int) -> Int? {
        let shift = profile * TMD750Settings.profileStride
        let copy = (index < 4 ? Self.copyA : Self.copyB) + shift
        let state = (index < 4 ? 0x50150 : 0x50160) + shift
        guard image.uint8(at: state + 3) == 0, image.uint8(at: state + 4) == UInt8(index),
              image.uint32LE(at: copy) == image.uint32LE(at: record + shift) else { return nil }
        return copy
    }

    // MARK: Narrow FM, in byte 9 of a record

    static let narrowBit: UInt8 = 0x08

    /// The byte with FM or NFM as its mode, whichever goes with the narrow
    /// bit. Other modes stay.
    static func withMatchingMode(_ byte: UInt8) -> UInt8 {
        let isNarrow = byte & narrowBit != 0, mode = byte >> 4 & 0x07
        if isNarrow, mode == 0 { return byte | 0x30 }
        if !isNarrow, mode == 3 { return byte & ~0x70 }
        return byte
    }
}
