// TMD750Memory.swift — TM-D750 channel layout (firmware 1.03)
//
// Flags, records and names sit at the same addresses as on the TH-D75, but
// steps, modes, band codes and padding differ. Regular channels 0–999 and the
// six CALL channels are handled: the special channels after 1100 are numbered
// one higher than on the TH-D75, so the app's TH-D75 tables must not be used
// for them.

import Foundation

enum TMD750 {
    static let imageSize = 0x5BE00

    /// Firmware this layout was checked against on a real radio.
    static let testedFirmware = ["1.03"]

    static let tuningSteps: [Double] = [
        1, 2.5, 5, 6.25, 8.33, 10, 12.5, 15, 20, 25, 30, 50, 100
    ]

    /// Index in this array is the value the radio stores. No SSB or CW.
    static let modes: [RadioMode] = [.fm, .dv, .am, .nfm, .dr]

    static let recordSize = MEMORY_STRUCT_SIZE

    /// Bytes 15–39 of a record that carries no D-STAR callsigns.
    static let defaultCalls = Data("CQCQCQ\0\0DIRECT\0\0DIRECT\0\0\0".utf8)

    // MARK: CALL channels (Menu 204)

    static let callChannels = 1132..<1138
    /// The names of the CALL channels are four places after their records.
    private static let callNameShift = 4
    private static let callBands: [(name: String, range: Range<UInt32>)] = [
        ("VHF", 136_000_000..<174_000_000), ("220 MHz", 216_000_000..<260_000_000), ("UHF", 410_000_000..<470_000_000),
    ]

    /// "VHF Call (FM)", or the number of a regular channel.
    static func channelName(_ number: Int) -> String {
        guard callChannels.contains(number) else { return "\(number)" }
        let place = number - callChannels.lowerBound
        return "\(callBands[place / 2].name) Call (\(place % 2 == 0 ? "FM" : "DV"))"
    }

    /// Whether the image holds the CALL channels. Files saved by earlier
    /// versions of the app don't.
    static func hasCallChannels(_ image: Data) -> Bool {
        callChannels.allSatisfy {
            image.uint8(at: FLAGS_OFFSET + $0 * FLAG_STRUCT_SIZE) == UInt8(($0 - callChannels.lowerBound) / 2 + 1)
        }
    }

    /// What is wrong with an edited CALL channel, or nil.
    static func callProblem(_ channel: ChannelMemory) -> String? {
        guard callChannels.contains(channel.number) else { return nil }
        let place = channel.number - callChannels.lowerBound, band = callBands[place / 2]
        guard band.range.contains(channel.freq) else {
            return "Enter a frequency from \(band.range.lowerBound / 1_000_000) to below \(band.range.upperBound / 1_000_000) megahertz for this CALL channel."
        }
        guard !channel.empty, channel.mode == (place % 2 == 0 ? .fm : .dv) else {
            return "This CALL channel can’t be empty or use another mode."
        }
        return nil
    }

    /// Page ranges that hold these channels and group names. Nothing outside
    /// these is read: the radio refuses some addresses and then stops
    /// answering until it is switched off and on.
    static let readRanges: [Range<Int>] = [
        0x2000..<0x3000, 0x3100..<0x3200, 0x4000..<0xE700, 0xFC00..<0xFE00, 0x10000..<0x14A00,
    ]

    static func bandCode(forHz hz: UInt32) -> UInt8 {
        switch hz {
        case ..<136_000_000: return 4
        case ..<174_000_000: return 5
        case ..<216_000_000: return 6
        case ..<260_000_000: return 2
        case ..<410_000_000: return 7
        case ..<470_000_000: return 8
        default:             return 9
        }
    }

    /// The requested step if the frequency lies on it, else a step that fits.
    /// (8.33 kHz is an airband label rather than an exact raster.)
    static func step(_ wanted: Double, fitting hz: UInt32) -> Double {
        func fits(_ khz: Double) -> Bool { hz % UInt32((khz * 1000).rounded()) == 0 }
        if wanted == 8.33 || (tuningSteps.contains(wanted) && fits(wanted)) { return wanted }
        return [5, 12.5, 6.25, 2.5, 1].first(where: fits) ?? 5
    }

    /// The three pieces of the image that make up one channel.
    static func slotRanges(_ number: Int) -> [Range<Int>] {
        let flag = FLAGS_OFFSET + number * FLAG_STRUCT_SIZE
        let record = MEMORIES_OFFSET + number / 6 * MEMORY_GROUP_SIZE + number % 6 * recordSize
        let name = NAMES_OFFSET + (number + (callChannels.contains(number) ? callNameShift : 0)) * NAME_LENGTH
        return [flag..<flag + FLAG_STRUCT_SIZE, record..<record + recordSize, name..<name + NAME_LENGTH]
    }

    static func slot(_ number: Int, in image: Data) -> Data {
        slotRanges(number).reduce(into: Data()) { $0.append(image.subdata(in: $1)) }
    }

    static func changedSlots(from old: Data, to new: Data) -> [Int] {
        let calls = hasCallChannels(old) && hasCallChannels(new) ? Array(callChannels) : []
        return (Array(0..<CHANNEL_COUNT) + calls).filter { slot($0, in: old) != slot($0, in: new) }
    }
}

// MARK: - Files

enum TMD750File {
    private static let magic = Data("THPROG-D750-CHANNELS-1".utf8)

    /// This app's own header. The image holds channels only, so it must not
    /// pass itself off as one of Kenwood's full .d750 configuration files.
    static let header: Data = magic + Data(repeating: 0xFF, count: 256 - magic.count)

    /// Returns a TM-D750 image if the file holds one, else nil.
    static func decode(_ file: Data) -> Data? {
        if file.count == TMD750.imageSize { return file }
        let kenwood = [Data("MCP-D750".utf8), Data("TM-D750".utf8)]
        let isOurs = file.starts(with: magic)
        guard isOurs || kenwood.contains(where: { file.starts(with: $0) }),
              file.count >= 256 + TMD750.imageSize else { return nil }
        return file.subdata(in: 256..<256 + TMD750.imageSize)
    }
}

// MARK: - Channel decode / encode

extension MemoryMap {

    func d750Channel(number: Int) -> ChannelMemory {
        var mem = ChannelMemory(number: number)
        let isCall = TMD750.callChannels.contains(number)
        if isCall {
            mem.extdNumber = TMD750.channelName(number)
            mem.immutable = ["empty", "mode", "group"]
            guard TMD750.hasCallChannels(raw) else { return mem }
        }
        guard isCall || (0..<CHANNEL_COUNT).contains(number), !isEmpty(number: number) else { return mem }
        let base = memOffset(for: number)
        mem.empty = false
        mem.freq = raw.uint32LE(at: base)
        mem.offset = raw.uint32LE(at: base + 4)

        let steps = raw.uint8(at: base + 8)
        mem.tuningStep = Self.lookup(TMD750.tuningSteps, Int(steps >> 4), 5)
        mem.splitTuningStep = Self.lookup(TMD750.tuningSteps, Int(steps & 15), 5)

        let modeByte = raw.uint8(at: base + 9)
        mem.mode = Self.lookup(TMD750.modes, Int(modeByte >> 4 & 7), .fm)
        mem.narrow = modeByte & 0x08 != 0
        mem.fineMode = modeByte & 0x04 != 0
        mem.fineStep = Int(modeByte & 3)

        let toneByte = raw.uint8(at: base + 10)
        mem.toneMode = toneByte & 0x80 != 0 ? .tone : toneByte & 0x40 != 0 ? .tsql
            : toneByte & 0x20 != 0 ? .dtcs : toneByte & 0x10 != 0 ? .cross : .none
        mem.duplex = toneByte & 0x04 != 0 ? .split : DuplexMode(rawValue: Int(toneByte & 3)) ?? .simplex

        mem.rtone = Self.lookup(CTCSS_TONES, Int(raw.uint8(at: base + 11)), 88.5)
        mem.ctone = Self.lookup(CTCSS_TONES, Int(raw.uint8(at: base + 12) & 0x3F), 88.5)
        mem.dtcs = Self.lookup(DTCS_CODES, Int(raw.uint8(at: base + 13) & 0x7F), 23)

        let routeByte = raw.uint8(at: base + 14)
        mem.crossMode = CrossMode(rawValue: Int(routeByte >> 4 & 3)) ?? .dtcsToDtcs
        mem.digSquelch = Int(routeByte & 3)

        if mem.mode.isDigital {
            mem.dvURCall = decodeCall(raw, at: base + 15)
            mem.dvRPT1Call = decodeCall(raw, at: base + 23)
            mem.dvRPT2Call = decodeCall(raw, at: base + 31)
            mem.dvCode = Int(raw.uint8(at: base + 39) & 0x7F)
            mem.dvRepeaterMode = mem.mode == .dr
        }
        mem.name = decodeName(raw, at: TMD750.slotRanges(number)[2].lowerBound, length: NAME_LENGTH)
        if isCall { return mem }   // its flags are not those of a regular channel
        mem.skip = isLockedOut(number: number)
        mem.group = group(for: number)
        return mem
    }

    func setD750Channel(_ mem: ChannelMemory) {
        let number = mem.number
        let isCall = TMD750.callChannels.contains(number)
        if isCall { guard TMD750.hasCallChannels(raw), TMD750.callProblem(mem) == nil else { return } }
        guard isCall || (0..<CHANNEL_COUNT).contains(number) else { return }
        let old = d750Channel(number: number)
        // Writing back what is already there must not disturb a single byte.
        if old == mem { return }

        let ranges = TMD750.slotRanges(number)
        if mem.empty {
            raw.replaceSubrange(ranges[0], with: [0xFF, 0, UInt8(number / 100), 0xFF])
            raw.replaceSubrange(ranges[1], with: Data(repeating: 0xFF, count: 15) + TMD750.defaultCalls)
            raw.replaceSubrange(ranges[2], with: Data(count: NAME_LENGTH))
            return
        }

        // Edit the existing record so bits the app does not model survive.
        var rec = old.empty ? Data(count: 15) + TMD750.defaultCalls : raw.subdata(in: ranges[1])
        let modeChanged = old.empty || old.mode != mem.mode

        rec.setUInt32LE(mem.freq, at: 0)
        rec.setUInt32LE(mem.offset, at: 4)

        if old.empty || old.freq != mem.freq || old.tuningStep != mem.tuningStep || old.duplex != mem.duplex {
            let step = TMD750.step(mem.tuningStep, fitting: mem.freq)
            let other = mem.duplex == .split ? TMD750.step(mem.splitTuningStep, fitting: mem.offset) : step
            rec.setUInt8(Self.index(TMD750.tuningSteps, step) << 4 | Self.index(TMD750.tuningSteps, other), at: 8)
        }

        let narrow = modeChanged ? (mem.mode == .dv || mem.mode == .am) : mem.narrow
        rec.setUInt8(Self.index(TMD750.modes, mem.mode) << 4 | (narrow ? 0x08 : 0)
                     | (mem.fineMode ? 0x04 : 0) | UInt8(mem.fineStep & 3), at: 9)

        var toneByte = rec.uint8(at: 10) & 0x08   // reverse
        switch mem.toneMode {
        case .none:  break
        case .tone:  toneByte |= 0x80
        case .tsql:  toneByte |= 0x40
        case .dtcs:  toneByte |= 0x20
        case .cross: toneByte |= 0x10
        }
        toneByte |= mem.duplex == .split ? 0x04 : UInt8(mem.duplex.rawValue)
        rec.setUInt8(toneByte, at: 10)

        rec.setUInt8(Self.index(CTCSS_TONES, mem.rtone), at: 11)
        rec.setUInt8(rec.uint8(at: 12) & 0xC0 | Self.index(CTCSS_TONES, mem.ctone), at: 12)
        rec.setUInt8(rec.uint8(at: 13) & 0x80 | Self.index(DTCS_CODES, mem.dtcs), at: 13)

        let route = modeChanged ? (mem.mode == .dr ? 0x08 : 0x0C) : rec.uint8(at: 14) & 0x0C
        rec.setUInt8(rec.uint8(at: 14) & 0xC0 | UInt8(mem.crossMode.rawValue) << 4
                     | route | UInt8(mem.digSquelch & 3), at: 14)

        if mem.mode.isDigital {
            for (call, at) in [(mem.dvURCall, 15), (mem.dvRPT1Call, 23), (mem.dvRPT2Call, 31)] {
                rec.replaceSubrange(at..<at + 8, with: Self.nulPadded(call, 8))
            }
            rec.setUInt8(rec.uint8(at: 39) & 0x80 | UInt8(mem.dvCode & 0x7F), at: 39)
        }

        if !isCall {
            let sameBand = !old.empty && old.freq == mem.freq
            let band = sameBand ? usedByte(for: number) : TMD750.bandCode(forHz: mem.freq)
            let flag1 = old.empty ? 0 : raw.uint8(at: ranges[0].lowerBound + 1) & 0xFE
            let flag3 = old.empty ? 0 : raw.uint8(at: ranges[0].lowerBound + 3)
            raw.replaceSubrange(ranges[0], with: [band, flag1 | (mem.skip ? 1 : 0), UInt8(mem.group & 0xFF), flag3])
        }
        raw.replaceSubrange(ranges[1], with: rec)
        if old.empty || old.name != mem.name {
            raw.replaceSubrange(ranges[2], with: Self.nulPadded(mem.name, NAME_LENGTH))
        }
    }

    private static func lookup<T>(_ table: [T], _ index: Int, _ fallback: T) -> T {
        table.indices.contains(index) ? table[index] : fallback
    }

    private static func index<T: Equatable>(_ table: [T], _ value: T) -> UInt8 {
        UInt8(table.firstIndex(of: value) ?? 0)
    }

    private static func nulPadded(_ text: String, _ length: Int) -> Data {
        var bytes = Data(text.utf8.filter { (0x20..<0x7F).contains($0) }.prefix(length))
        while bytes.last == 0x20 { bytes.removeLast() }
        return bytes + Data(count: length - bytes.count)
    }
}

// MARK: - Copying channels from a TH-D74/D75 image

struct ChannelCopyResult: Equatable {
    var copied: [Int] = []
    var alreadyThere = 0
    var slotInUse: [Int] = []
    var unsupportedMode: [Int] = []
}

extension MemoryMap {
    /// Copy regular channels into the same slot numbers of this TM-D750 image.
    /// A slot that already holds something else is left alone.
    func copyChannels(fromHandheld source: MemoryMap) -> ChannelCopyResult {
        precondition(model == .tmd750 && source.model == .handheld)
        var result = ChannelCopyResult()
        for number in 0..<CHANNEL_COUNT {
            var channel = source.channel(number: number)
            guard !channel.empty else { continue }
            if !channel.fineMode { channel.fineStep = 0 }   // leftover value with fine tuning off
            guard TMD750.modes.contains(channel.mode) else {
                result.unsupportedMode.append(number)
                continue
            }
            if isEmpty(number: number) {
                setD750Channel(channel)
                result.copied.append(number)
                continue
            }
            let probe = MemoryMap(data: Data(repeating: 0xFF, count: TMD750.imageSize), model: .tmd750)
            probe.setD750Channel(channel)
            if TMD750.slot(number, in: probe.raw) == TMD750.slot(number, in: raw) {
                result.alreadyThere += 1
            } else {
                result.slotInUse.append(number)
            }
        }
        return result
    }
}
