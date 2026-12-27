// TMD750Tests.swift — TM-D750 channel layout, radio check and programming session

import XCTest
@testable import TH_Programmer

/// A TM-D750 (or a radio with another identity) on the end of a byte stream.
private final class FakeRadio: RadioByteStream, @unchecked Sendable {
    var identity = "ID TM-D750"
    var firmware = "FV 1.03"
    var image = Data(repeating: 0xFF, count: TMD750.imageSize)
    var noise = Data()
    var corruptWrites = false
    var failWriteAt: Int?
    var corruptWriteNumbers: Set<Int> = []
    private(set) var writes: [Int] = []
    private(set) var reads: [Int] = []
    private(set) var programmingEntered = 0
    private(set) var exits = 0
    private(set) var bytesAfterFailure = 0
    private var programming = false, dead = false
    private var input = Data(), output = Data()

    var isBluetooth = false
    private(set) var idRequests = 0
    func open(baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func setBaudRate(_ baudRate: Int32, hardwareFlowControl: Bool, twoStopBits: Bool) throws {}
    func close() {}
    func flushInput() { output.removeAll() }
    func isHealthy() -> Bool { true }

    func write(_ data: Data) throws {
        if dead { bytesAfterFailure += data.count; return }
        input.append(data)
        while step() {}
    }

    private func step() -> Bool {
        guard let first = input.first else { return false }
        if !programming {
            guard let end = input.firstIndex(of: 0x0D) else { return false }
            let line = String(decoding: input[input.startIndex..<end], as: UTF8.self)
            input = Data(input[(end + 1)...])
            output += noise
            switch line {
            case "ID": idRequests += 1; if !identity.isEmpty { output += Data((identity + "\r").utf8) }
            case "FV": output += Data((firmware + "\r").utf8)
            case "0M PROGRAM": programming = true; programmingEntered += 1; output += Data("0M\r".utf8)
            default: output += Data("?\r".utf8)
            }
            return true
        }
        switch first {
        case 0x06: input = Data(input.dropFirst()); output.append(0x06); return true
        case UInt8(ascii: "E"):
            input = Data(input.dropFirst()); output.append(0x06); exits += 1; programming = false; return true
        case UInt8(ascii: "R"):
            guard input.count >= 5 else { return false }
            let head = [UInt8](input.prefix(5)); input = Data(input.dropFirst(5))
            let address = Int(head[1]) << 16 | Int(head[2]) << 8 | Int(head[3])
            reads.append(address)
            let size = head[4] == 0 ? 256 : Int(head[4])
            let page = image.subdata(in: address..<address + size)
            if Set(page).count == 1 {
                output += Data([UInt8(ascii: "Z")] + head[1...] + [page.first!])
            } else {
                output += Data([UInt8(ascii: "W")] + head[1...]) + page
            }
            return true
        case UInt8(ascii: "W"):
            guard input.count >= 5 else { return false }
            let head = [UInt8](input.prefix(5)), size = head[4] == 0 ? 256 : Int(head[4])
            guard input.count >= 5 + size else { return false }
            var page = input.subdata(in: 5..<5 + size); input = Data(input.dropFirst(5 + size))
            let address = Int(head[1]) << 16 | Int(head[2]) << 8 | Int(head[3])
            if failWriteAt == writes.count { dead = true; return false }
            writes.append(address)
            if corruptWrites || corruptWriteNumbers.contains(writes.count) { page[0] ^= 0x55 }
            image.replaceSubrange(address..<address + size, with: page)
            output.append(0x06)
            return true
        default: XCTFail("unexpected byte \(first)"); return false
        }
    }

    func read(count: Int, timeout: TimeInterval) throws -> Data {
        guard output.count >= count else { throw SerialError.timeout(output.count, count) }
        defer { output = Data(output.dropFirst(count)) }
        return Data(output.prefix(count))
    }
    func readAvailable(maxCount: Int, timeout: TimeInterval) throws -> Data {
        try read(count: min(maxCount, output.count), timeout: timeout)
    }
    func readLine(timeout: TimeInterval) throws -> String {
        guard let end = output.firstIndex(of: 0x0D) else { Thread.sleep(forTimeInterval: min(timeout, 0.02)); return "" }
        defer { output = Data(output[(end + 1)...]) }
        return String(decoding: output[output.startIndex..<end], as: UTF8.self)
    }
}

final class TMD750Tests: XCTestCase {

    private func blank() -> MemoryMap { MemoryMap(data: Data(repeating: 0xFF, count: TMD750.imageSize), model: .tmd750) }

    private func repeater(_ number: Int, _ name: String = "K5SOC", hz: UInt32 = 146_860_000) -> ChannelMemory {
        var ch = ChannelMemory(number: number)
        ch.empty = false; ch.name = name; ch.freq = hz; ch.offset = 600_000
        ch.duplex = .minus; ch.toneMode = .tone; ch.rtone = 100.0
        return ch
    }

    private func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

    // MARK: Channel layout

    func testAnalogRecordBytes() {
        let map = blank()
        map.setChannel(repeater(7))
        let slot = TMD750.slotRanges(7).map { hex(map.raw.subdata(in: $0)) }
        XCTAssertEqual(slot[0], "05000000")
        // 146.86 MHz, 0.6 offset, 5 kHz steps, FM, tone + minus, tone 12, defaults
        XCTAssertEqual(slot[1], "e0e7c008c02709002200820c0800" + "0c" + hex(TMD750.defaultCalls))
        XCTAssertEqual(slot[2], hex(Data("K5SOC".utf8) + Data(count: 11)))
    }

    func testRoundTripEveryModeAndBand() {
        let map = blank()
        for (i, mode) in TMD750.modes.enumerated() {
            var ch = repeater(i, "CH \(i)", hz: [118_300_000, 146_520_000, 223_500_000, 441_312_500, 475_000_000][i])
            ch.mode = mode
            if mode.isDigital { ch.dvURCall = "CQCQCQ  "; ch.dvRPT1Call = "K5SOC  B"; ch.dvRPT2Call = "K5SOC  G"; ch.dvRepeaterMode = mode == .dr }
            ch.group = i; ch.skip = i % 2 == 1
            map.setChannel(ch)
            var got = map.channel(number: i)
            XCTAssertEqual(got.mode, mode)
            XCTAssertEqual(got.freq % UInt32(got.tuningStep * 1000), 0)
            got.tuningStep = ch.tuningStep; got.splitTuningStep = ch.splitTuningStep; got.narrow = ch.narrow
            XCTAssertEqual(got, ch)
        }
        XCTAssertEqual((0..<5).map { map.usedByte(for: $0) }, [4, 5, 2, 8, 9])
    }

    func testWritingBackAnUnchangedChannelKeepsEveryByte() {
        let map = blank()
        map.setChannel(repeater(3))
        let ranges = TMD750.slotRanges(3)
        map.raw[ranges[0].lowerBound + 3] = 0xAA         // bits the app doesn't model
        map.raw[ranges[1].lowerBound + 12] |= 0xC0
        map.raw[ranges[1].lowerBound + 10] |= 0x08
        let before = map.raw
        map.setChannel(map.channel(number: 3))
        XCTAssertEqual(map.raw, before)

        var renamed = map.channel(number: 3)
        renamed.name = "NEW"
        map.setChannel(renamed)
        XCTAssertEqual(map.raw.subdata(in: ranges[0]), before.subdata(in: ranges[0]))
        XCTAssertEqual(map.raw.subdata(in: ranges[1]), before.subdata(in: ranges[1]))
        XCTAssertEqual(map.channel(number: 3).name, "NEW")
    }

    func testClearingRestoresTheRadiosEmptyPattern() {
        let map = blank()
        map.setChannel(repeater(412))
        map.setChannel(.empty(number: 412))
        XCTAssertTrue(map.channel(number: 412).empty)
        let slot = TMD750.slotRanges(412).map { hex(map.raw.subdata(in: $0)) }
        XCTAssertEqual(slot[0], "ff0004ff")
        XCTAssertEqual(slot[1], String(repeating: "ff", count: 15) + hex(TMD750.defaultCalls))
        XCTAssertEqual(slot[2], String(repeating: "00", count: 16))
    }

    func testSpecialChannelsAreNeverTouched() {
        let map = blank(), before = map.raw
        map.setChannel(repeater(1101))
        XCTAssertEqual(map.raw, before)
        XCTAssertTrue(map.channel(number: 1101).empty)
    }

    /// The CALL channels as a TM-D750 has them after a reset.
    private func withCallChannels(_ map: MemoryMap) -> MemoryMap {
        let records: [(UInt32, UInt32, UInt8, UInt8)] = [
            (146_520_000, 600_000, 0x22, 0x01), (144_000_000, 600_000, 0x22, 0x11), (223_500_000, 1_600_000, 0x88, 0x01),
            (223_000_000, 1_600_000, 0x88, 0x11), (446_000_000, 5_000_000, 0x99, 0x01), (440_000_000, 5_000_000, 0x99, 0x11),
        ]
        for (i, number) in TMD750.callChannels.enumerated() {
            let ranges = TMD750.slotRanges(number), record = records[i]
            map.raw.replaceSubrange(ranges[0], with: [UInt8(i / 2 + 1), 0xFF, 0x22, 0xFF])
            map.raw.replaceSubrange(ranges[1], with: Data(count: 8) + [record.2, record.3, 0, 8, 8, 0, 0] + TMD750.defaultCalls)
            map.raw.setUInt32LE(record.0, at: ranges[1].lowerBound)
            map.raw.setUInt32LE(record.1, at: ranges[1].lowerBound + 4)
            map.raw.replaceSubrange(ranges[2], with: Data("Call \(i)".utf8) + Data(count: 10))
        }
        return map
    }

    func testCallChannelsAreEditedInTheirOwnPlaces() throws {
        XCTAssertEqual(TMD750.slotRanges(1132).map(\.lowerBound), [0x31B0, 0xFCA0, 0x14700])
        let map = withCallChannels(blank())
        XCTAssertEqual(TMD750.callChannels.map { map.channel(number: $0).extdNumber },
                       ["VHF Call (FM)", "VHF Call (DV)", "220 MHz Call (FM)", "220 MHz Call (DV)", "UHF Call (FM)", "UHF Call (DV)"])
        let before = map.raw
        for number in TMD750.callChannels { map.setChannel(map.channel(number: number)) }
        XCTAssertEqual(map.raw, before)

        var call = map.channel(number: 1132)
        XCTAssertEqual(call.freq, 146_520_000); XCTAssertEqual(call.name, "Call 0"); XCTAssertEqual(call.mode, .fm)
        call.freq = 146_550_000; call.name = "Simplex"
        map.setChannel(call)
        XCTAssertEqual(map.channel(number: 1132), call)
        XCTAssertEqual(map.raw.subdata(in: 0x31B0..<0x31C8), before.subdata(in: 0x31B0..<0x31C8), "the flags stay")
        XCTAssertEqual(TMD750.changedSlots(from: before, to: map.raw), [1132])

        let after = map.raw
        for change in [{ $0.freq = 440_000_000 }, { $0.mode = .dv }, { $0.empty = true }] as [(inout ChannelMemory) -> Void] {
            var bad = call
            change(&bad)
            XCTAssertNotNil(TMD750.callProblem(bad))
            map.setChannel(bad)
            XCTAssertEqual(map.raw, after)
        }
        XCTAssertNil(TMD750.callProblem(repeater(3)))
    }

    func testCallChannelsAreUploadedUnlessTheFileHasNone() throws {
        let radio = FakeRadio()
        radio.image = withCallChannels(blank()).raw
        let map = try TMD750Connection(port: radio).download()
        XCTAssertTrue(TMD750.hasCallChannels(map.raw))
        var call = map.channel(number: 1137)
        call.freq = 445_000_000
        let baseline = map.raw
        map.setChannel(call)
        XCTAssertEqual(try TMD750Connection(port: radio).upload(map, baseline: baseline, backup: { _ in }).channels, [1137])
        XCTAssertEqual(MemoryMap(data: radio.image, model: .tmd750).channel(number: 1137).freq, 445_000_000)
        XCTAssertThrowsError(try TMD750Connection(port: radio).upload({ call.freq = 444_000_000; map.setChannel(call); return map }(),
                                                                      baseline: baseline, backup: { _ in })) {
            XCTAssertEqual($0.localizedDescription.contains("UHF Call (DV)"), true)
        }
        // A file from an earlier version of the app.
        XCTAssertTrue(try TMD750Connection(port: radio).upload(blank(), baseline: nil, backup: { _ in }).isEmpty)
    }

    func testStepIsChosenToFitTheFrequency() {
        XCTAssertEqual(TMD750.step(5, fitting: 146_520_000), 5)
        XCTAssertEqual(TMD750.step(5, fitting: 441_312_500), 12.5)
        XCTAssertEqual(TMD750.step(5, fitting: 441_306_250), 6.25)
        XCTAssertEqual(TMD750.step(8.33, fitting: 118_300_000), 8.33)
        XCTAssertEqual(TMD750.step(9, fitting: 146_520_000), 5)
    }

    // MARK: Files

    func testFileRoundTripAndModelDetection() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let map = blank()
        map.setChannel(repeater(1))
        let url = try ChannelBackups.save(map, in: dir)
        let loaded = try MemoryMap.load(from: url)
        XCTAssertEqual(loaded.model, .tmd750)
        XCTAssertEqual(loaded.raw, map.raw)

        let handheld = dir.appending(path: "a.d75")
        try MemoryMap().save(to: handheld)
        XCTAssertEqual(try MemoryMap.load(from: handheld).model, .handheld)
    }

    // MARK: Copying from a handheld

    func testCopySkipsUsedSlotsAndSideband() {
        let source = MemoryMap()
        source.setChannel(repeater(0)); source.setChannel(repeater(1)); source.setChannel(repeater(2))
        var leftover = repeater(2); leftover.fineStep = 2; source.setChannel(leftover)   // fine tuning is off
        var ssb = repeater(3); ssb.mode = .usb; source.setChannel(ssb)
        let map = blank()
        map.setChannel(repeater(1, "MINE", hz: 147_000_000))
        map.setChannel(repeater(2))
        let result = map.copyChannels(fromHandheld: source)
        XCTAssertEqual(result, ChannelCopyResult(copied: [0], alreadyThere: 1, slotInUse: [1], unsupportedMode: [3]))
        XCTAssertEqual(map.channel(number: 1).name, "MINE")
        XCTAssertEqual(map.channel(number: 0).freq, 146_860_000)
    }

    // MARK: Port choice

    @MainActor
    func testRadioOnUSBIsChosenOverAPairedHandheld() {
        let direct = THD75BluetoothLink.pseudoPath(for: "00-11-22-33-44-55")
        let ports = ["/dev/cu.TH-D75", "/dev/cu.usbmodem0x001", "/dev/cu.usbmodem9", direct]
        XCTAssertEqual(RadioStore.preferredPort(from: ports, usbRadios: ["/dev/cu.usbmodem9"]), "/dev/cu.usbmodem9")
        XCTAssertEqual(RadioStore.preferredPort(from: ports), direct, "an unknown USB device is not chosen")
        XCTAssertEqual(RadioStore.preferredPort(from: ports, usbRadios: ["/dev/cu.gone"]), direct)
    }

    // MARK: Bluetooth

    @MainActor
    func testAnnouncingBeforeTheAppHasStartedDoesNotCrash() throws {
        try XCTSkipIf(NSApp != nil, "an earlier test drew a window: run this test by itself")
        RadioStore.announce("TM-D750 detected")
    }

    func testBluetoothNamesAndPortsKnowTheirModel() {
        XCTAssertEqual(RadioModel(bluetoothName: "TM-D750"), .tmd750)
        XCTAssertEqual(RadioModel(bluetoothName: "stm32mp1-ex5240"), .tmd750)
        XCTAssertEqual(RadioModel(bluetoothName: "TH-D75"), .handheld)
        XCTAssertNil(RadioModel(bluetoothName: "AirPods Pro"))

        let d750 = THD75BluetoothLink.pseudoPath(for: "AA:00:00:00:00:01")
        THD75BluetoothLink.setModel(.tmd750, for: "aa-00-00-00-00-01")
        XCTAssertEqual(THD75BluetoothLink.model(forPseudoPath: d750), .tmd750)
        XCTAssertEqual(THD75BluetoothLink.displayName(forPortPath: d750), "TM-D750 Bluetooth")
        XCTAssertEqual(THD75BluetoothLink.model(forPseudoPath: "rfcomm://aa-00-00-00-00-02"), .handheld)
        XCTAssertTrue(SerialPort.isBluetoothPort("/dev/cu.TM-D750"))
    }

    func testBluetoothAsksForIdentityOnlyOnce() {
        let radio = FakeRadio()
        radio.isBluetooth = true
        radio.identity = "ID TH-D75"
        XCTAssertThrowsError(try TMD750Connection(port: radio).download())
        XCTAssertEqual(radio.idRequests, 1)
        XCTAssertEqual(radio.programmingEntered, 0)
    }

    // MARK: Radio check

    func testIdentityIsFoundAmongOtherLines() throws {
        let radio = FakeRadio()
        radio.noise = Data("$GPRMC,1\r\n".utf8)
        XCTAssertEqual(try RadioIdentity.read(from: radio), .tmd750)
        radio.identity = "ID TH-D75"
        XCTAssertEqual(try RadioIdentity.read(from: radio), .handheld)
    }

    func testUnknownOrSilentRadioIsRefused() {
        let radio = FakeRadio()
        for identity in ["", "ID TS-890S"] {
            radio.identity = identity
            XCTAssertThrowsError(try RadioIdentity.read(from: radio, attempts: 2, timeout: 0.05)) {
                XCTAssertEqual($0 as? RadioIdentityError, .noIdentity(identity))
            }
        }
    }

    func testWrongRadioIsRefusedBeforeProgrammingMode() {
        let radio = FakeRadio()
        radio.identity = "ID TH-D75"
        XCTAssertThrowsError(try TMD750Connection(port: radio).download()) {
            XCTAssertEqual($0 as? RadioIdentityError, .wrongRadio(connected: .handheld, expected: .tmd750))
        }
        XCTAssertEqual(radio.programmingEntered, 0)
        XCTAssertThrowsError(try RadioIdentity.require(.handheld, on: FakeRadio()))
    }

    func testUntestedFirmwareIsRefused() {
        let radio = FakeRadio()
        radio.firmware = "FV 2.00"
        XCTAssertThrowsError(try TMD750Connection(port: radio).download()) {
            XCTAssertEqual($0 as? TMD750Error, .untestedFirmware("2.00"))
        }
        XCTAssertEqual(radio.programmingEntered, 0)
    }

    // MARK: Session

    func testDownloadReadsOnlyTheChannelAreaAndExits() throws {
        let radio = FakeRadio(), source = blank()
        source.setChannel(repeater(500)); radio.image = source.raw
        let map = try TMD750Connection(port: radio).download()
        XCTAssertEqual(map.channel(number: 500), source.channel(number: 500))
        let settings = TMD750Settings.pages(profiles: [0]).map(\.address)
        XCTAssertTrue(radio.reads.allSatisfy { a in settings.contains(a) || TMD750.readRanges.contains { $0.contains(a) } })
        XCTAssertEqual(radio.exits, 1)
        XCTAssertTrue(radio.writes.isEmpty)
    }

    func testUploadWritesOnlyTheEditedChannel() throws {
        let radio = FakeRadio()
        radio.image = Data((0..<TMD750.imageSize).map { UInt8(truncatingIfNeeded: $0 &* 7 &+ $0 >> 8) })
        let original = radio.image
        let map = try TMD750Connection(port: radio).download()
        let baseline = map.raw
        map.setChannel(repeater(20))
        var saved: Data?
        let written = try TMD750Connection(port: radio).upload(map, baseline: baseline, backup: { saved = $0.raw })
        XCTAssertEqual(written.channels, [20])
        XCTAssertEqual(saved, baseline)
        var expected = original
        for range in TMD750.slotRanges(20) { expected.replaceSubrange(range, with: map.raw.subdata(in: range)) }
        XCTAssertEqual(radio.image, expected)
        XCTAssertEqual(radio.writes.last, 0x2000, "the used flag goes last")
        XCTAssertEqual(radio.exits, 2)
    }

    /// A radio with settings in the set it is using.
    private func radioWithSettings(profile: Int = 1) -> FakeRadio {
        let radio = FakeRadio()
        for page in TMD750Settings.pages(profiles: [0, profile]) {
            radio.image.replaceSubrange(page.address..<page.address + page.count, with: Data(count: page.count))
        }
        radio.image.setUInt8(UInt8(profile), at: TMD750Settings.profilePlace)
        return radio
    }

    private func beep() -> TMD750Field { TMD750Settings.allMenus.first { $0.number == "920" }!.fields[0] }

    private func turnOnBeep(in map: MemoryMap) throws {
        let original = try XCTUnwrap(TMD750Settings(image: map.raw))
        var edited = original
        edited[isOn: beep()] = true
        edited.merge(since: original, into: &map.raw)
    }

    func testUploadWritesOnlyTheEditedSettingInTheSetInUse() throws {
        let radio = radioWithSettings(), original = radio.image
        let map = try TMD750Connection(port: radio).download()
        let baseline = map.raw
        try turnOnBeep(in: map)
        map.setChannel(repeater(20))
        let written = try TMD750Connection(port: radio).upload(map, baseline: baseline, backup: { _ in })
        XCTAssertEqual(written, TMD750UploadResult(channels: [20], menus: ["920"]))
        var expected = original
        expected.setUInt8(1, at: 0x5252F)   // PM 1
        for range in TMD750.slotRanges(20) { expected.replaceSubrange(range, with: map.raw.subdata(in: range)) }
        XCTAssertEqual(radio.image, expected)
        XCTAssertEqual(radio.writes.first, 0x52500)
    }

    func testChannelsOnlyLeavesTheSettingsAlone() throws {
        let radio = radioWithSettings(), original = radio.image
        let map = try TMD750Connection(port: radio).download()
        try turnOnBeep(in: map)
        let written = try TMD750Connection(port: radio).upload(map, baseline: nil, includeSettings: false, backup: { _ in })
        XCTAssertTrue(written.isEmpty)
        XCTAssertEqual(radio.image, original)
    }

    func testAFileFromAnotherSetIsWrittenToThatSetAndBothAreBackedUp() throws {
        let map = try TMD750Connection(port: radioWithSettings(profile: 2)).download()
        try turnOnBeep(in: map)
        let radio = radioWithSettings(profile: 1)
        for page in TMD750Settings.pages(profiles: [2]) where page.address >= 0x50000 {
            radio.image.replaceSubrange(page.address..<page.address + page.count, with: Data(count: page.count))
        }
        var saved: MemoryMap?
        let written = try TMD750Connection(port: radio).upload(map, baseline: nil, backup: { saved = $0 })
        XCTAssertEqual(written.menus, ["920"])
        XCTAssertEqual(radio.image.uint8(at: 0x5452F), 1)
        XCTAssertEqual(radio.image.uint8(at: 0x5252F), 0)
        XCTAssertEqual(radio.image.uint8(at: TMD750Settings.profilePlace), 1, "the radio stays on its own set")
        XCTAssertEqual(TMD750Settings(image: try XCTUnwrap(saved).raw)?.profile, 1)
        XCTAssertEqual(saved?.raw.uint8(at: 0x5452F), 0)
    }

    func testSettingsStoredInAnotherWayAreNotWritten() throws {
        let radio = radioWithSettings()
        let map = try TMD750Connection(port: radio).download()
        try turnOnBeep(in: map)
        radio.image.setUInt8(1, at: 0x0A)
        XCTAssertThrowsError(try TMD750Connection(port: radio).upload(map, baseline: nil, backup: { _ in })) {
            XCTAssertEqual($0 as? TMD750Error, .unfamiliarSettings)
        }
        XCTAssertTrue(radio.writes.isEmpty)
    }

    func testUploadWithNoChangesWritesNothing() throws {
        let radio = FakeRadio()
        let map = try TMD750Connection(port: radio).download()
        let written = try TMD750Connection(port: radio).upload(map, baseline: map.raw, backup: { _ in XCTFail("no backup needed") })
        XCTAssertTrue(written.isEmpty)
        XCTAssertTrue(radio.writes.isEmpty)
    }

    func testChangeMadeOnTheRadioIsNotOverwritten() throws {
        let radio = FakeRadio()
        let map = try TMD750Connection(port: radio).download()
        let baseline = map.raw
        let onRadio = MemoryMap(data: radio.image, model: .tmd750)
        onRadio.setChannel(repeater(5, "RADIO")); onRadio.setChannel(repeater(6, "RADIO"))
        radio.image = onRadio.raw

        map.setChannel(repeater(5, "MAC"))
        XCTAssertThrowsError(try TMD750Connection(port: radio).upload(map, baseline: baseline, backup: { _ in })) {
            XCTAssertEqual($0 as? TMD750Error, .changedOnRadio([5]))
        }
        XCTAssertTrue(radio.writes.isEmpty)

        // An unrelated edit goes through and leaves the radio's own change alone.
        map.raw = baseline
        map.setChannel(repeater(8, "MAC"))
        XCTAssertEqual(try TMD750Connection(port: radio).upload(map, baseline: baseline, backup: { _ in }).channels, [8])
        XCTAssertEqual(MemoryMap(data: radio.image, model: .tmd750).channel(number: 6).name, "RADIO")
    }

    func testNothingIsWrittenIfTheBackupFailsOrAFrequencyIsOutOfRange() throws {
        struct Full: Error {}
        let radio = FakeRadio()
        let map = blank()
        map.setChannel(repeater(0))
        XCTAssertThrowsError(try TMD750Connection(port: radio).upload(map, baseline: nil, backup: { _ in throw Full() }))
        map.setChannel(repeater(0, hz: 927_000_000))
        XCTAssertThrowsError(try TMD750Connection(port: radio).upload(map, baseline: nil, backup: { _ in })) {
            XCTAssertEqual($0 as? TMD750Error, .frequencyOutOfRange([0]))
        }
        XCTAssertTrue(radio.writes.isEmpty)
        XCTAssertEqual(radio.exits, 2)
    }

    func testBadStoreIsReportedAndTheSessionStillEnds() {
        let radio = FakeRadio()
        radio.corruptWrites = true
        let map = blank()
        map.setChannel(repeater(0))
        XCTAssertThrowsError(try TMD750Connection(port: radio).upload(map, baseline: nil, backup: { _ in })) {
            guard case .verifyFailed = $0 as? TMD750Error else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(radio.exits, 1)
    }

    func testLostContactSendsNothingMoreAndLeavesTheSlotUnused() {
        let radio = FakeRadio()
        radio.failWriteAt = 1
        let map = blank()
        map.setChannel(repeater(0))
        XCTAssertThrowsError(try TMD750Connection(port: radio).upload(map, baseline: nil, backup: { _ in })) {
            guard case .lostSync = $0 as? TMD750Error else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(radio.bytesAfterFailure, 0)
        XCTAssertTrue(MemoryMap(data: radio.image, model: .tmd750).channel(number: 0).empty)
    }

    // MARK: - Bluetooth list

    func testBluetoothListShowsEachRadioOnce() {
        let d75 = BluetoothRadio(name: "TH-D75", addressString: "00-00-00-00-00-01", isConnected: true)
        let d750 = BluetoothRadio(name: "TM-D750", addressString: "00-00-00-00-00-0a", isConnected: true)
        let again = BluetoothRadio(name: "TM-D750", addressString: "00-00-00-00-00-0A", isConnected: true)
        XCTAssertEqual(BluetoothManager.withoutRepeats([d75, d750, again]), [d75, d750])
    }

    func testAnIdleD750IsNeverGivenTheD75SerialPort() {
        XCTAssertTrue(BluetoothManager.usesDirectLink(name: "TM-D750", isConnected: false))
        XCTAssertTrue(BluetoothManager.usesDirectLink(name: "stm32mp1-ex5240", isConnected: false))
        XCTAssertFalse(BluetoothManager.usesDirectLink(name: "TH-D75", isConnected: false))
        XCTAssertTrue(BluetoothManager.usesDirectLink(name: "TH-D75", isConnected: true))
    }

    // MARK: - Hotspots

    private static let emptyRecord: Data = {
        var record = Data(repeating: 0, count: 48)
        record += Data(repeating: 0xFF, count: 8)
        record += Data(repeating: 0, count: 8)
        record += Data([0xFB]) + Data(repeating: 0xFF, count: 9)
        record += Data([0x00, 0xF0, 0xFF, 0xFF, 0xFF, 0xFF])
        return record
    }()

    private func hotspotPages(_ records: [Int: Data] = [:], first: UInt8 = 0xFF, last: UInt8 = 0xFF) -> Data {
        var pages = Data(repeating: 0xFF, count: 0xA00)
        for slot in 0..<30 {
            let start = slot / 3 * 256 + slot % 3 * 80
            pages.replaceSubrange(start..<start + 80, with: records[slot] ?? Self.emptyRecord)
        }
        if first != 0xFF { pages.replaceSubrange(0x9F0..<0x9F4, with: [first, 0, last, 0]) }
        return pages
    }

    /// Laid out as a TH-D75 stored it.
    private func hotspotRecord(_ name: String, hz: UInt32 = 439_025_000, previous: UInt16 = 0xFFFF, next: UInt16 = 0xFFFF) -> Data {
        var record = Data()
        let texts: [(String, Int)] = [(name, 16), ("home", 16), ("N0CALL", 8), ("N0CALL G", 8)]
        for (text, size) in texts {
            record += Data(text.utf8)
            record += Data(repeating: 0, count: size - text.utf8.count)
        }
        withUnsafeBytes(of: hz.littleEndian) { record.append(contentsOf: $0) }
        record.append(Data(repeating: 0, count: 4))
        record.append(Data(repeating: 0xFF, count: 8))
        let tail: [UInt8] = [0, 0, 0x24, 0, 0, 0, 0, 0, 0, 0, 0, 0x0E]
        record.append(contentsOf: tail)
        withUnsafeBytes(of: previous.littleEndian) { record.append(contentsOf: $0) }
        withUnsafeBytes(of: next.littleEndian) { record.append(contentsOf: $0) }
        return record
    }

    private func fakeRadio(hotspots: Data) -> FakeRadio {
        let radio = FakeRadio()
        radio.image.replaceSubrange(HotspotList.addresses, with: hotspots)
        return radio
    }

    func testAHotspotIsReadAndAddedToAnEmptyTMD750() throws {
        let source = try HotspotList(pages: hotspotPages([0: hotspotRecord("shed")], first: 0, last: 0))
        XCTAssertEqual(source.hotspots.map(\.name), ["shed"])
        XCTAssertEqual(source.hotspots[0].subName, "home")
        XCTAssertEqual(source.hotspots[0].rpt1, "N0CALL")
        XCTAssertEqual(source.hotspots[0].rpt2, "N0CALL G")
        XCTAssertEqual(source.hotspots[0].frequency, 439_025_000)

        let radio = fakeRadio(hotspots: hotspotPages())
        let before = radio.image
        var saved: Data?
        let added = try TMD750Connection(port: radio).addHotspots(source.hotspots, backup: { saved = $0 })
        XCTAssertEqual(added.count, 1)
        XCTAssertEqual(saved, hotspotPages())
        XCTAssertEqual(radio.writes, [0x49400, 0x49D00], "the record goes in before the list points at it")
        XCTAssertEqual(radio.image.subdata(in: HotspotList.addresses), source.pages)
        XCTAssertEqual(radio.image.prefix(0x49400), before.prefix(0x49400))
        XCTAssertEqual(radio.image.suffix(from: 0x49E00), before.suffix(from: 0x49E00))
        XCTAssertEqual(radio.exits, 1)
    }

    func testHotspotsAreEditedInPlace() throws {
        let pages = hotspotPages([4: hotspotRecord("a", next: 0), 0: hotspotRecord("b", previous: 4)], first: 4, last: 0)
        let stored = try HotspotList(pages: pages)
        func changes(_ list: HotspotList) -> [Int] { (0..<pages.count).filter { pages[$0] != list.pages[$0] } }

        var list = stored
        var entry = list.hotspots[0].entry
        XCTAssertEqual(entry, HotspotEntry(name: "a", subName: "home", rpt1: "N0CALL", rpt2: "N0CALL G", frequency: 439_025_000))
        try list.update(at: 0, to: entry)
        XCTAssertEqual(list, stored)
        entry.subName = "work"
        entry.frequency = 439_050_000
        try list.update(at: 0, to: entry)
        let start = 256 + 80
        XCTAssertEqual(changes(list), [start + 16, start + 18, start + 19, start + 48, start + 49, start + 50], "slot 4 only")
        XCTAssertEqual(list.hotspots[0].entry, entry)
        XCTAssertEqual(stored.changed(in: list).map(\.name), ["a"])
        for bad in [HotspotEntry(name: "", rpt1: "X", frequency: 439_025_000), HotspotEntry(name: "x", rpt1: "", frequency: 439_025_000),
                    HotspotEntry(name: "x", rpt1: "X", frequency: 1_290_000_000), HotspotEntry(name: "x", rpt1: "X", frequency: 439_001_000)] {
            XCTAssertThrowsError(try list.update(at: 0, to: bad))
            XCTAssertThrowsError(try list.add(bad))
        }
    }

    func testHotspotsAreAddedMovedAndRemoved() throws {
        var list = try HotspotList(pages: hotspotPages())
        for name in ["a", "b", "c"] {
            try list.add(HotspotEntry(name: name, subName: "home", rpt1: "N0CALL", rpt2: "N0CALL G", frequency: 439_025_000))
        }
        XCTAssertEqual(list.hotspots[0].record, hotspotRecord("a", next: 1), "as a TH-D75 stores a new one")
        try list.move(from: 2, to: 0)
        XCTAssertEqual(list.hotspots.map(\.name), ["c", "a", "b"])
        let three = list
        try list.remove(at: 1)
        XCTAssertEqual(list.hotspots.map(\.name), ["c", "b"])
        XCTAssertEqual(three.changed(in: list).map(\.name), ["a"])
        try list.add(HotspotEntry(name: "d", rpt1: "N0CALL", frequency: 145_670_000))
        XCTAssertEqual(list.hotspots.map(\.name), ["c", "b", "d"])
        for _ in 0..<3 { try list.remove(at: 0) }
        XCTAssertEqual(list.pages, hotspotPages(), "nothing is left behind")
        for i in 0..<30 { try list.add(HotspotEntry(name: "\(i)", rpt1: "N0CALL", frequency: 145_670_000)) }
        XCTAssertThrowsError(try list.add(HotspotEntry(name: "x", rpt1: "N0CALL", frequency: 145_670_000))) {
            XCTAssertEqual($0 as? HandheldListError, .full("hotspot list"))
        }
    }

    func testAnEditedListIsWrittenToATMD750() throws {
        let radio = fakeRadio(hotspots: hotspotPages([0: hotspotRecord("a")], first: 0, last: 0))
        let stored = try HotspotList(pages: radio.image.subdata(in: HotspotList.addresses))
        var list = stored
        try list.add(HotspotEntry(name: "b", rpt1: "N0CALL", frequency: 145_670_000))
        var saved: Data?
        let before = radio.image
        try TMD750Connection(port: radio).updateHotspots(from: stored, to: list, backup: { saved = $0 })
        XCTAssertEqual(saved, stored.pages)
        XCTAssertEqual(radio.image.subdata(in: HotspotList.addresses), list.pages)
        var elsewhere = radio.image
        elsewhere.replaceSubrange(HotspotList.addresses, with: stored.pages)
        XCTAssertEqual(elsewhere, before)
        XCTAssertThrowsError(try TMD750Connection(port: radio).updateHotspots(from: stored, to: list, backup: { _ in XCTFail("no backup") })) {
            XCTAssertEqual($0 as? HandheldListError, .changedOnRadio)
        }
    }

    func testCallsignsAreAddedToATMD750WithoutAny() throws {
        let radio = FakeRadio()
        let empty = Data(repeating: 0, count: 56) + Data(repeating: 0xFF, count: 8)
        for slot in 0..<300 { radio.image.replaceSubrange(0x25000 + slot * 64..<0x25040 + slot * 64, with: empty) }
        radio.image.replaceSubrange(0x493F0..<0x493F4, with: [0, 0, 0xAE, 5])   // the repeater list's ends
        let before = radio.image
        func read() throws -> CallsignList {
            try CallsignList(tmd750Pages: TMD750Connection(port: radio).readList(at: CallsignList.tmd750Addresses, message: ""))
        }
        func write(_ old: CallsignList, _ new: CallsignList) throws {
            try TMD750Connection(port: radio).updateList(at: CallsignList.tmd750Addresses, from: old.pages, to: new.pages, backup: { _ in })
        }
        let stored = try read()
        XCTAssertTrue(stored.callsigns.isEmpty)
        var list = stored
        try list.add(name: "One", callsign: "N0CALL")
        try list.add(name: "Two", callsign: "N1CALL")
        try write(stored, list)
        XCTAssertEqual(radio.writes, [0x25000, 0x49300], "only the pages that changed")
        XCTAssertEqual(radio.image.subdata(in: 0x493F0..<0x493F8), Data([0, 0, 0xAE, 5, 0, 0, 1, 0]))
        XCTAssertEqual(try read().callsigns.map(\.name), ["One", "Two"])

        var fewer = try read()
        try fewer.remove(slot: 0)
        try write(list, fewer)
        XCTAssertEqual(radio.image.subdata(in: 0x493F4..<0x493F8), Data([1, 0, 1, 0]))
        let one = fewer
        try fewer.remove(slot: 1)
        try write(one, fewer)
        XCTAssertEqual(radio.image, before)
        XCTAssertThrowsError(try write(one, stored)) { XCTAssertEqual($0 as? HandheldListError, .changedOnRadio) }
    }

    /// The copy a TH-D75 keeps at 0x0690, and Kenwood's own rule for it.
    func testAHotspotInUseInDRModeIsRecognized() throws {
        let hotspot = Hotspot(HotspotEntry(name: "shed", rpt1: "N0CALL", rpt2: "N0CALL G", frequency: 439_025_000))
        var page = Data(count: 256)
        XCTAssertFalse(DRModeRecord.uses(hotspot, page: page))
        page.replaceSubrange(0xC0..<0xC4, with: [0x68, 0xFD, 0x2A, 0x1A])
        page.replaceSubrange(0xC0 + 23..<0xC0 + 29, with: Data("N0CALL".utf8))
        page.replaceSubrange(0xC0 + 31..<0xC0 + 39, with: Data("N0CALL G".utf8))
        XCTAssertTrue(DRModeRecord.uses(hotspot, page: page))
        XCTAssertFalse(DRModeRecord.uses(Hotspot(HotspotEntry(name: "shed", rpt1: "N0CALL", rpt2: "N0CALL G", frequency: 439_050_000)), page: page))
    }

    func testNewHotspotsFollowTheOnesAlreadyThere() throws {
        let radio = fakeRadio(hotspots: hotspotPages([4: hotspotRecord("a", next: 0), 0: hotspotRecord("b", previous: 4)], first: 4, last: 0))
        let new = try HotspotList(pages: hotspotPages(
            [0: hotspotRecord("b", next: 1), 1: hotspotRecord("c", previous: 0, next: 2), 2: hotspotRecord("d", previous: 1)], first: 0, last: 2)).hotspots
        let added = try TMD750Connection(port: radio).addHotspots(new, backup: { _ in })
        XCTAssertEqual(added.map(\.name), ["c", "d"])
        let list = try HotspotList(pages: radio.image.subdata(in: HotspotList.addresses))
        XCTAssertEqual(list.hotspots.map(\.name), ["a", "b", "c", "d"])

        let writes = radio.writes.count
        XCTAssertEqual(try TMD750Connection(port: radio).addHotspots(new, backup: { _ in XCTFail("nothing to back up") }), [])
        XCTAssertEqual(radio.writes.count, writes)
    }

    func testNothingIsWrittenWhenAHotspotCannotBeAdded() throws {
        let new = try HotspotList(pages: hotspotPages([0: hotspotRecord("x")], first: 0, last: 0)).hotspots
        var full: [Int: Data] = [:]
        for slot in 0..<30 {
            let previous: UInt16 = slot == 0 ? 0xFFFF : UInt16(slot - 1)
            let next: UInt16 = slot == 29 ? 0xFFFF : UInt16(slot + 1)
            full[slot] = hotspotRecord("h\(slot)", previous: previous, next: next)
        }
        let high = try HotspotList(pages: hotspotPages([0: hotspotRecord("y", hz: 1_290_000_000)], first: 0, last: 0)).hotspots
        let cases: [(Data, [Hotspot], HotspotListError)] = [
            (hotspotPages(full, first: 0, last: 29), new, HotspotListError.full(room: 0, needed: 1)),
            (hotspotPages(), high, .outOfRange("y")),
            (hotspotPages([3: hotspotRecord("lost")]), new, .damaged),
            (hotspotPages([0: hotspotRecord("loop", next: 0)], first: 0, last: 0), new, .damaged),
            (Data(repeating: 0, count: 0xA00), new, .damaged),
        ]
        for (pages, hotspots, expected) in cases {
            let radio = fakeRadio(hotspots: pages)
            XCTAssertThrowsError(try TMD750Connection(port: radio).addHotspots(hotspots, backup: { _ in })) {
                XCTAssertEqual($0 as? HotspotListError, expected)
            }
            XCTAssertEqual(radio.writes, [])
            XCTAssertEqual(radio.exits, 1)
        }

        struct NoRoom: Error {}
        let radio = fakeRadio(hotspots: hotspotPages())
        XCTAssertThrowsError(try TMD750Connection(port: radio).addHotspots(new, backup: { _ in throw NoRoom() }))
        XCTAssertEqual(radio.writes, [])
    }

    // MARK: - Wi-Fi

    private func wifiBytes(_ name: String, _ password: String, security: UInt8 = 1) -> Data {
        Data(name.utf8) + Data(count: 32 - name.utf8.count) + [security]
            + Data(password.utf8) + Data(count: 64 - password.utf8.count) + [1] + Data(repeating: 0xFF, count: 30)
    }

    private func fakeRadio(wifi: Data) -> FakeRadio {
        let radio = FakeRadio()
        radio.image = Data(repeating: 0xFF, count: max(TMD750.imageSize, 0x52000))
        radio.image.replaceSubrange(0x51480..<0x51500, with: wifi)
        return radio
    }

    func testWiFiNetworkIsReadAndReplacedWithoutTouchingAnythingElse() throws {
        let radio = fakeRadio(wifi: wifiBytes("Home", "examplepass"))
        XCTAssertEqual(try TMD750Connection(port: radio).readWiFi().name, "Home")
        XCTAssertEqual(radio.writes, [])
        var expected = radio.image
        expected.replaceSubrange(0x51480..<0x51500, with: wifiBytes("Sam\u{2019}s iPhone", "another pass!"))
        try TMD750Connection(port: radio).writeWiFi(name: "Sam\u{2019}s iPhone", password: "another pass!")
        XCTAssertEqual(radio.image, expected)
        XCTAssertEqual(radio.writes, [0x51480])
        XCTAssertEqual(radio.exits, 2)
        try TMD750Connection(port: radio).writeWiFi(name: "Sam\u{2019}s iPhone", password: "another pass!")
        XCTAssertEqual(radio.writes, [0x51480], "an unchanged network is not written again")
    }

    func testWiFiCanBeAddedWhenNoneIsSaved() throws {
        let radio = fakeRadio(wifi: wifiBytes("", ""))
        XCTAssertEqual(try TMD750Connection(port: radio).readWiFi().name, "")
        try TMD750Connection(port: radio).writeWiFi(name: "Home", password: "examplepass")
        XCTAssertEqual(radio.image.subdata(in: 0x51480..<0x51500), wifiBytes("Home", "examplepass"))
    }

    func testBadWiFiDetailsNeverReachTheRadio() {
        let radio = fakeRadio(wifi: wifiBytes("Home", "examplepass"))
        let cases: [(String, String, TMD750WiFiError)] = [
            ("", "examplepass", .badName), (String(repeating: "x", count: 33), "examplepass", .badName),
            ("a\tb", "examplepass", .badName), ("Home", "short", .badPassword),
            ("Home", String(repeating: "x", count: 64), .badPassword), ("Home", "p\u{E4}ssword1", .badPassword),
        ]
        for (name, password, expected) in cases {
            XCTAssertThrowsError(try TMD750Connection(port: radio).writeWiFi(name: name, password: password)) {
                XCTAssertEqual($0 as? TMD750WiFiError, expected)
            }
        }
        XCTAssertEqual(radio.programmingEntered, 0)
    }

    func testUnfamiliarWiFiRecordIsLeftAlone() {
        for wifi in [wifiBytes("Home", "examplepass", security: 3), Data(repeating: 0xFF, count: 128), Data(count: 128)] {
            let radio = fakeRadio(wifi: wifi)
            XCTAssertThrowsError(try TMD750Connection(port: radio).writeWiFi(name: "New", password: "examplepass")) {
                XCTAssertEqual($0 as? TMD750WiFiError, .unfamiliarRecord)
            }
            XCTAssertEqual(radio.writes, [])
            XCTAssertEqual(radio.exits, 1)
        }
    }

    func testEarlierWiFiIsPutBackWhenTheNewOneIsStoredWrongly() {
        let radio = fakeRadio(wifi: wifiBytes("Home", "examplepass"))
        radio.corruptWriteNumbers = [1]
        XCTAssertThrowsError(try TMD750Connection(port: radio).writeWiFi(name: "New", password: "otherpassword")) {
            XCTAssertEqual($0 as? TMD750WiFiError, .restored)
        }
        XCTAssertEqual(radio.image.subdata(in: 0x51480..<0x51500), wifiBytes("Home", "examplepass"))
        XCTAssertEqual(radio.exits, 1)

        radio.corruptWrites = true
        XCTAssertThrowsError(try TMD750Connection(port: radio).writeWiFi(name: "New", password: "otherpassword")) {
            XCTAssertEqual($0 as? TMD750WiFiError, .notRestored)
        }
    }

    // MARK: - Terminal Mode

    func testLowercaseMemoIsCapitalizedOnItsWayToTheReflector() throws {
        final class Modem: MMDVMTransport, @unchecked Sendable {
            var onStateChange: (@Sendable (MMDVMTransportState) -> Void)?
            var onDataReceived: (@Sendable (Data) -> Void)?
            func open(port: RadioSerialPort) throws {}
            func close() {}
            func send(_ data: Data) throws {}
            func setDTR(_ enabled: Bool) throws {}
        }
        final class Reflector: ReflectorClientProtocol, @unchecked Sendable {
            var onVoiceFrame: ((DVFrame) -> Void)?
            var onHeaderReceived: ((String) -> Void)?
            var onStateChange: ((ReflectorConnectionState) -> Void)?
            var onError: ((String) -> Void)?
            var onLog: ((String) -> Void)?
            var state = ReflectorConnectionState.connected
            let sent = XCTestExpectation(description: "header forwarded")
            var header = Data()
            func connect(hostname: String, module: Character, callsign: String, localModule: Character) {}
            func disconnect() {}
            func sendVoiceFrame(_ frame: DVFrame) {}
            func sendHeader(streamID: UInt16, myCallsign: String, yourCallsign: String, rpt1Callsign: String, rpt2Callsign: String) {}
            func sendRawHeader(streamID: UInt16, headerPayload: Data) { header = headerPayload; sent.fulfill() }
        }
        let modem = Modem(), reflector = Reflector(), bridge = MMDVMBridge(transport: modem)
        let ready = expectation(description: "ready")
        ready.assertForOverFulfill = false   // detaching returns to ready
        bridge.onStateChange = { if $0 == .ready { ready.fulfill() } }
        try bridge.start(port: RadioSerialPort(path: "x", displayName: "x", transportKind: .unknown, score: 0))
        modem.onDataReceived?(MMDVMProtocol.buildFrame(command: MMDVMProtocol.getVersion, payload: Data([1]) + Data("Test".utf8)))
        wait(for: [ready], timeout: 3)
        bridge.attachReflector(reflector)
        var frame = MMDVMProtocol.buildDStarHeader(myCallsign: "N0CALL K")
        frame.replaceSubrange(38..<42, with: Data("d750".utf8))
        modem.onDataReceived?(frame)
        wait(for: [reflector.sent], timeout: 3)
        XCTAssertEqual(String(decoding: reflector.header[27..<39], as: UTF8.self), "N0CALL KD750")
        let crc = DVFrame.dstarCRC(data: reflector.header, from: 0, count: 39)
        XCTAssertEqual([reflector.header[39], reflector.header[40]], [UInt8(crc & 0xFF), UInt8(crc >> 8)])
        bridge.stop()
    }
}
