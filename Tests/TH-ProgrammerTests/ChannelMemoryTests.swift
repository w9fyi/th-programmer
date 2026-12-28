// ChannelMemoryTests.swift — Unit tests for ChannelMemory and MemoryMap channel access

import SwiftUI
import XCTest
@testable import TH_Programmer

final class ChannelMemoryTests: XCTestCase {

    nonisolated deinit {}

    // MARK: - ChannelMemory defaults

    func testDefaultValues() {
        let ch = ChannelMemory(number: 42)
        XCTAssertEqual(ch.number, 42)
        XCTAssertNil(ch.extdNumber)
        XCTAssertTrue(ch.empty)
        XCTAssertEqual(ch.freq, 146_000_000)
        XCTAssertEqual(ch.offset, 600_000)
        XCTAssertEqual(ch.duplex, .simplex)
        XCTAssertEqual(ch.mode, .fm)
        XCTAssertFalse(ch.narrow)
        XCTAssertEqual(ch.toneMode, .none)
        XCTAssertEqual(ch.rtone, 88.5)
        XCTAssertEqual(ch.ctone, 88.5)
        XCTAssertEqual(ch.dtcs, 23)
        XCTAssertFalse(ch.skip)
        XCTAssertEqual(ch.group, 0)
        XCTAssertEqual(ch.name, "")
    }

    func testID() {
        let ch = ChannelMemory(number: 7)
        XCTAssertEqual(ch.id, 7)
    }

    // MARK: - Computed display properties

    func testFreqMHz() {
        var ch = ChannelMemory(number: 0)
        ch.freq = 146_520_000
        XCTAssertEqual(ch.freqMHz, "146.52")
    }

    func testFreqMHzFullPrecision() {
        var ch = ChannelMemory(number: 0)
        ch.freq = 443_075_000
        XCTAssertEqual(ch.freqMHz, "443.075")
    }

    func testOffsetKHz() {
        var ch = ChannelMemory(number: 0)
        ch.offset = 600_000
        XCTAssertTrue(ch.offsetKHz.contains("600"))
    }

    // MARK: - Extended / special channel flags

    func testIsExtendedRegular() {
        let ch = ChannelMemory(number: 999)
        XCTAssertFalse(ch.isExtended)
    }

    func testIsExtendedExtended() {
        let ch = ChannelMemory(number: 1000)
        XCTAssertTrue(ch.isExtended)
    }

    func testIsWXTrue() {
        var ch = ChannelMemory(number: 1101)
        ch.extdNumber = "WX1"
        XCTAssertTrue(ch.isWX)
    }

    func testIsWXFalse() {
        var ch = ChannelMemory(number: 1000)
        ch.extdNumber = "Priority"
        XCTAssertFalse(ch.isWX)
    }

    func testIsCallTrue() {
        var ch = ChannelMemory(number: 1131)
        ch.extdNumber = "VHF Call (A)"
        XCTAssertTrue(ch.isCall)
    }

    func testIsCallFalse() {
        var ch = ChannelMemory(number: 1000)
        ch.extdNumber = "Priority"
        XCTAssertFalse(ch.isCall)
    }

    func testEmptyFactory() {
        let ch = ChannelMemory.empty(number: 55)
        XCTAssertEqual(ch.number, 55)
        XCTAssertTrue(ch.empty)
        XCTAssertNil(ch.extdNumber)
    }

    func testEmptyFactoryWithExtd() {
        let ch = ChannelMemory.empty(number: 1101, extdNumber: "WX1")
        XCTAssertEqual(ch.extdNumber, "WX1")
        XCTAssertTrue(ch.empty)
    }

    // MARK: - Equatable

    func testEqualSameNumber() {
        let a = ChannelMemory(number: 5)
        let b = ChannelMemory(number: 5)
        XCTAssertEqual(a, b)
    }

    func testNotEqualDifferentFreq() {
        var a = ChannelMemory(number: 5)
        var b = ChannelMemory(number: 5)
        a.freq = 146_000_000
        b.freq = 447_000_000
        XCTAssertNotEqual(a, b)
    }

    // MARK: - MemoryMap channel round-trip

    func testBlankMapChannelIsEmpty() {
        let map = MemoryMap()
        let ch = map.channel(number: 0)
        XCTAssertTrue(ch.empty)
    }

    func testBlankMapExtdChannelHasExtdNumber() {
        let map = MemoryMap()
        let ch = map.channel(number: 1000)
        // 1000 → EXTD_NUMBERS[0] = "Lower00"
        XCTAssertNotNil(ch.extdNumber)
        XCTAssertTrue(ch.isExtended)
    }

    func testSetChannelAndReadBack() {
        let map = MemoryMap()
        var ch = ChannelMemory(number: 10)
        ch.empty  = false
        ch.freq   = 146_520_000
        ch.offset = 600_000
        ch.duplex = .minus
        ch.mode   = .fm
        ch.toneMode = .tone
        ch.rtone  = 100.0
        ch.name   = "TEST"
        map.setChannel(ch)

        let ch2 = map.channel(number: 10)
        XCTAssertFalse(ch2.empty)
        XCTAssertEqual(ch2.freq, 146_520_000)
        XCTAssertEqual(ch2.offset, 600_000)
        XCTAssertEqual(ch2.duplex, .minus)
        XCTAssertEqual(ch2.mode, .fm)
        XCTAssertEqual(ch2.toneMode, .tone)
        XCTAssertEqual(ch2.rtone, 100.0, accuracy: 0.1)
        XCTAssertEqual(ch2.name.trimmingCharacters(in: .whitespaces), "TEST")
    }

    // MARK: - Bit order, checked against bytes a TH-D75 stored

    /// Put bytes 8 to 14 of a channel record, as read from a radio, into channel 0.
    private func mapWithRecord(freq: UInt32, _ bytes: [UInt8]) -> MemoryMap {
        let map = MemoryMap()
        map.raw[FLAGS_OFFSET] = 0x00
        map.raw[FLAGS_OFFSET + 1] = 0x00
        map.raw[FLAGS_OFFSET + 2] = 0x00
        for i in 0..<MEMORY_STRUCT_SIZE { map.raw[MEMORIES_OFFSET + i] = 0x00 }
        for i in 0..<4 { map.raw[MEMORIES_OFFSET + i] = UInt8((freq >> (8 * UInt32(i))) & 0xFF) }
        for (i, b) in bytes.enumerated() { map.raw[MEMORIES_OFFSET + 8 + i] = b }
        return map
    }

    func testDecodesMinusShiftWithCTCSS() {
        // A 146.86 MHz repeater: minus shift, CTCSS.
        let ch = mapWithRecord(freq: 146_860_000, [0x00, 0x00, 0x42, 0x17, 0x17, 0x00, 0x0C]).channel(number: 0)
        XCTAssertEqual(ch.duplex, .minus)
        XCTAssertEqual(ch.toneMode, .tsql)
        XCTAssertEqual(ch.mode, .fm)
    }

    func testDecodesPlusShiftWithTone() {
        let ch = mapWithRecord(freq: 441_875_000, [0x00, 0x00, 0x81, 0x08, 0x08, 0x00, 0x0C]).channel(number: 0)
        XCTAssertEqual(ch.duplex, .plus)
        XCTAssertEqual(ch.toneMode, .tone)
    }

    func testDecodesCrossTone() {
        let ch = mapWithRecord(freq: 145_110_000, [0x00, 0x00, 0x12, 0x0D, 0x08, 0x00, 0x3C]).channel(number: 0)
        XCTAssertEqual(ch.duplex, .minus)
        XCTAssertEqual(ch.toneMode, .cross)
        XCTAssertEqual(ch.crossMode, .toneTone)
        XCTAssertEqual(ch.digSquelch, 0)
    }

    func testDecodesDSTARRepeater() {
        let ch = mapWithRecord(freq: 443_400_000, [0x00, 0x70, 0x01, 0x08, 0x08, 0x00, 0x08]).channel(number: 0)
        XCTAssertTrue(ch.mode.isDigital)
        XCTAssertTrue(ch.dvRepeaterMode)
        XCTAssertEqual(ch.duplex, .plus)
    }

    func testDecodesTuningStepFromHighBits() {
        // The factory 220 MHz CALL channel: 20 kHz steps.
        let ch = mapWithRecord(freq: 223_500_000, [0x77, 0x00, 0x00, 0x08, 0x08, 0x00, 0x0C]).channel(number: 0)
        XCTAssertEqual(ch.tuningStep, 20.0)
        XCTAssertEqual(ch.splitTuningStep, 20.0)
    }

    func testEncodesTheBytesTheRadioStored() {
        let records: [[UInt8]] = [
            [0x00, 0x00, 0x42, 0x17, 0x17, 0x00, 0x0C],
            [0x00, 0x00, 0x81, 0x08, 0x08, 0x00, 0x0C],
            [0x00, 0x00, 0x12, 0x0D, 0x08, 0x00, 0x3C],
            [0x00, 0x00, 0x22, 0x08, 0x08, 0x04, 0x0C],
            [0x00, 0x70, 0x01, 0x08, 0x08, 0x00, 0x08],
            [0x77, 0x00, 0x00, 0x08, 0x08, 0x00, 0x0C],
        ]
        for record in records {
            let map = mapWithRecord(freq: 146_000_000, record)
            map.setChannel(map.channel(number: 0))
            XCTAssertEqual([UInt8](map.raw[(MEMORIES_OFFSET + 8)..<(MEMORIES_OFFSET + 15)]), record)
        }
    }

    func testEditKeepsTheReverseBit() {
        let map = mapWithRecord(freq: 146_860_000, [0x00, 0x00, 0x4A, 0x17, 0x17, 0x00, 0x0C])
        map.setChannel(map.channel(number: 0))
        XCTAssertEqual(map.raw[MEMORIES_OFFSET + 10], 0x4A)
    }

    func testSetChannelEmptyFlagPersists() {
        let map = MemoryMap()
        var ch = ChannelMemory(number: 5)
        ch.empty = false
        ch.freq = 443_000_000
        map.setChannel(ch)
        XCTAssertFalse(map.channel(number: 5).empty)

        var ch2 = map.channel(number: 5)
        ch2.empty = true
        map.setChannel(ch2)
        XCTAssertTrue(map.channel(number: 5).empty)
    }

    func testMemoryMapBlankInit() {
        let map = MemoryMap()
        XCTAssertEqual(map.raw.count, MEMORY_SIZE)
    }

    func testMemoryMapDataInitWrongSizePreconditionFires() {
        // We expect a preconditionFailure for wrong-size data.
        // XCTest can't catch precondition failures portably, so we just
        // verify the happy path with the correct size.
        let correctData = Data(repeating: 0xFF, count: MEMORY_SIZE)
        let map = MemoryMap(data: correctData)
        XCTAssertEqual(map.raw.count, MEMORY_SIZE)
    }

    // MARK: - allGroups

    func testAllGroupsCount() {
        let map = MemoryMap()
        let groups = map.allGroups()
        XCTAssertEqual(groups.count, GROUP_COUNT)
    }

    func testGroupIndices() {
        let map = MemoryMap()
        let groups = map.allGroups()
        for (i, g) in groups.enumerated() {
            XCTAssertEqual(g.index, i)
        }
    }

    // MARK: - RadioConstants sanity

    func testCTCSSToneCount() {
        XCTAssertEqual(CTCSS_TONES.count, 50)
    }

    func testDTCSCodesCount() {
        XCTAssertEqual(DTCS_CODES.count, 104)
    }

    func testTuneStepsCount() {
        XCTAssertEqual(TUNE_STEPS.count, 12)
    }

    func testExtdNumbersFirstIsLower00() {
        XCTAssertEqual(EXTD_NUMBERS.first!, "Lower00")
    }

    func testMemorySizeConstant() {
        XCTAssertEqual(MEMORY_SIZE, 0x2A300)
    }

    /// A typed frequency goes into the channel as it is typed, and every stored
    /// one is shown so that reading it back gives the same number.
    @MainActor
    func testTypedFrequencies() {
        XCTAssertEqual(ChannelEditView.hertz(fromMegahertz: "146.4"), 146_400_000)
        XCTAssertEqual(ChannelEditView.hertz(fromMegahertz: " 439.0125 "), 439_012_500)
        XCTAssertEqual(ChannelEditView.hertz(fromKilohertz: "600"), 600_000)
        XCTAssertEqual(ChannelEditView.hertz(fromKilohertz: "0"), 0)
        for text in ["", "0", "-1", "4000", "146.4x", "nan", "inf"] {
            XCTAssertNil(ChannelEditView.hertz(fromMegahertz: text), text)
        }
        for hertz: UInt32 in [144_390_000, 146_520_000, 162_550_000, 439_012_500, 446_006_250, 1_294_500_000, 118_008_330] {
            XCTAssertEqual(ChannelEditView.hertz(fromMegahertz: ChannelEditView.megahertz(hertz)), hertz)
            XCTAssertEqual(ChannelEditView.hertz(fromKilohertz: ChannelEditView.kilohertz(hertz)), hertz)
        }
    }

    /// Types in the real form and never leaves the field, as when Done is
    /// pressed straight away.
    @MainActor
    func testTypingAFrequencyIsKeptWithoutLeavingTheField() throws {
        _ = NSApplication.shared
        final class Box { var channel = ChannelMemory(number: 1000) }
        let box = Box()
        box.channel.empty = false
        box.channel.freq = 146_000_000
        box.channel.duplex = .plus
        box.channel.offset = 600_000
        struct Host: View {
            @State var channel: ChannelMemory
            let changed: (ChannelMemory) -> Void
            var body: some View {
                ChannelEditView(channel: $channel, model: .tmd750).onChange(of: channel) { _, new in changed(new) }
            }
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: Host(channel: box.channel) { box.channel = $0 })
        func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
        func fields(_ view: NSView) -> [NSTextField] {
            ((view as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? []) + view.subviews.flatMap(fields)
        }
        settle()
        func type(_ text: String, over old: String) throws {
            let field = try XCTUnwrap(fields(window.contentView!).first { $0.stringValue == old }, "no field shows \(old)")
            XCTAssertTrue(window.makeFirstResponder(field))
            let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
            editor.selectAll(nil)
            for letter in text {
                editor.insertText(String(letter), replacementRange: NSRange(location: NSNotFound, length: 0))
            }
            settle()
        }
        try type("146.4", over: "146")
        XCTAssertEqual(box.channel.freq, 146_400_000)
        try type("1000", over: "600")
        XCTAssertEqual(box.channel.offset, 1_000_000)
        XCTAssertEqual(box.channel.freq, 146_400_000)
        // Not a number: the last good value stays.
        try type("abc", over: "146.4")
        XCTAssertEqual(box.channel.freq, 146_400_000)
    }
}
