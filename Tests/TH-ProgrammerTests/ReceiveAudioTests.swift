// ReceiveAudioTests.swift — Tests for the level, the pacing and the decoding of received voice

import XCTest
@testable import TH_Programmer

final class ReceiveAudioTests: XCTestCase {

    nonisolated deinit {}

    // MARK: - Automatic level

    /// Runs a tone through the level and returns the last second of it.
    private func leveled(amplitude: Float, seconds: Int = 4) -> [Int16] {
        var level = AutomaticLevel()
        var output: [Int16] = []
        for frame in 0..<(seconds * 50) {
            output += level.process((0..<160).map { index in
                amplitude * sin(2 * .pi * 400 * Float(frame * 160 + index) / 8000)
            })
        }
        output += level.finish()
        XCTAssertEqual(output.count, seconds * 8000, "Every sample must come out")
        return Array(output.suffix(8000))
    }

    private func decibels(_ samples: [Int16]) -> Double {
        let power = samples.reduce(0.0) { $0 + pow(Double($1) / 32767, 2) } / Double(samples.count)
        return 10 * log10(power)
    }

    func testLevel_softAndLoudStationsEndUpAlike() {
        let soft = decibels(leveled(amplitude: 500))
        let loud = decibels(leveled(amplitude: 5000))
        XCTAssertEqual(soft, -14, accuracy: 0.5)
        XCTAssertEqual(loud, -14, accuracy: 0.5)
    }

    func testLevel_neverCutsOffPeaks() {
        // Soft speech turns the gain up, then a shout comes without warning.
        var level = AutomaticLevel()
        var output: [Int16] = []
        for frame in 0..<100 {
            let amplitude: Float = frame < 60 ? 300 : 9000
            output += level.process((0..<160).map { amplitude * sin(Float($0) * 0.3) })
        }
        output += level.finish()
        XCTAssertLessThanOrEqual(output.map { abs(Int($0)) }.max()!, Int(32767 * 0.89) + 1)
    }

    func testLevel_leavesSilenceSilent() {
        var level = AutomaticLevel()
        XCTAssertEqual(level.process([Float](repeating: 0, count: 160)), [])
        XCTAssertEqual(level.finish(), [Int16](repeating: 0, count: 160))
        XCTAssertEqual(level.finish(), [])
    }

    // MARK: - Playback pacing

    /// Plays frames that arrive at the given times (in ms) and counts the gaps.
    private func gaps(arrivals: [Int]) -> (gaps: Int, played: Int) {
        var pacer = PlaybackPacer()
        var available = 0, queued = 0, played = 0, gaps = 0
        var pending = arrivals.sorted()[...]
        for tick in stride(from: 0, to: arrivals.max()! + 1000, by: 20) {
            if queued > 0 { queued -= 1 } else if played > 0, played < arrivals.count { gaps += 1 }
            while let next = pending.first, next <= tick { available += 1; pending.removeFirst() }
            let count = pacer.framesToPlay(available: available, queued: queued)
            available -= count; queued += count; played += count
        }
        return (gaps, played)
    }

    func testPacer_lateFramesLeaveNoGap() {
        // Every tenth frame comes 80 ms late.
        let result = gaps(arrivals: (0..<250).map { $0 * 20 + ($0 % 10 == 9 ? 80 : 0) })
        XCTAssertEqual(result.gaps, 0)
        XCTAssertEqual(result.played, 250)
    }

    func testPacer_playsAShortOver() {
        XCTAssertEqual(gaps(arrivals: [0, 20, 40]).played, 3)
    }

    func testPacer_holdsBackAgainForTheNextStation() {
        var pacer = PlaybackPacer()
        XCTAssertEqual(pacer.framesToPlay(available: 6, queued: 0), 6)
        for _ in 0..<16 { XCTAssertEqual(pacer.framesToPlay(available: 0, queued: 0), 0) }
        XCTAssertEqual(pacer.framesToPlay(available: 1, queued: 0), 0)
        XCTAssertEqual(pacer.framesToPlay(available: 6, queued: 0), 6)
    }

    // MARK: - Received voice

    private func frame(_ ambe: Data, stream: UInt16, counter: UInt8) -> DVFrame {
        DVFrame(streamID: stream, frameCounter: counter, ambeData: ambe, slowData: Data(count: 3))
    }

    private func toneFrames(_ count: Int) -> [Data] {
        let codec = AMBECodec()
        return (0..<count).map { frame in
            codec.encode(pcm: (0..<160).map { index in
                Int16(8000 * sin(2 * .pi * 300 * Double(frame * 160 + index) / 8000))
            })
        }
    }

    func testReceiver_returnsAllSoundOfAnOver() {
        let receiver = VoiceReceiver()
        let voice = toneFrames(20)
        var count = 0
        for (index, ambe) in voice.enumerated() {
            let last: UInt8 = index == voice.count - 1 ? 0x40 : 0
            count += receiver.receive(frame(ambe, stream: 1, counter: UInt8(index % 21) | last)).count
        }
        XCTAssertEqual(count, voice.count * 160)
    }

    func testReceiver_startsFreshForEachStation() {
        let voice = toneFrames(20)
        func over(_ receiver: VoiceReceiver, stream: UInt16) -> [Int16] {
            voice.enumerated().flatMap { index, ambe in
                receiver.receive(frame(ambe, stream: stream, counter: index == voice.count - 1 ? 0x40 : 0))
            }
        }
        // Its last frame never came, so the frame held back comes out first.
        let receiver = VoiceReceiver()
        _ = receiver.receive(frame(voice[5], stream: 1, counter: 0))
        XCTAssertEqual(over(receiver, stream: 2).count, voice.count * 160 + 160)
    }

    func testDecoder_worksFromManyThreads() {
        // The decoder keeps a table for each thread and frees it afterwards.
        let voice = toneFrames(3)
        DispatchQueue.concurrentPerform(iterations: 64) { _ in
            let codec = AMBECodec()
            for ambe in voice { XCTAssertEqual(codec.decode(ambeBytes: ambe)?.count, 160) }
        }
    }
}
