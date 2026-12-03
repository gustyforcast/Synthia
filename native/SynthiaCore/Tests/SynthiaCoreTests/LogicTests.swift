import XCTest
@testable import SynthiaCore

final class MIDIParserTests: XCTestCase {
    func testRunningStatusAndRealtime() {
        var p = MIDIParser()
        let msgs = p.feed([0x90, 60, 100, 0xF8, 64, 90, 0x80, 60, 0])
        XCTAssertEqual(msgs, [
            .noteOn(channel: 0, note: 60, velocity: 100),
            .noteOn(channel: 0, note: 64, velocity: 90),
            .noteOff(channel: 0, note: 60, velocity: 0),
        ])
    }

    func testSysExIsSkipped() {
        var p = MIDIParser()
        let msgs = p.feed([0xF0, 0x7E, 0x01, 0xF7, 0xB9, 64, 127])
        XCTAssertEqual(msgs, [.controlChange(channel: 9, controller: 64, value: 127)])
    }

    func testPitchBend() {
        var p = MIDIParser()
        XCTAssertEqual(p.feed([0xE0, 0x00, 0x40]), [.pitchBend(channel: 0, value: 8192)])
    }
}

final class MIDIRouterTests: XCTestCase {
    func testChannelSplit() {
        let r = MIDIRouter()
        XCTAssertEqual(r.handle(.noteOn(channel: 9, note: 37, velocity: 127)), [.pad(index: 1, velocity: 1)])
        XCTAssertEqual(r.handle(.noteOn(channel: 0, note: 37, velocity: 127)), [.keyOn(note: 37, velocity: 1)])
        XCTAssertEqual(r.handle(.noteOff(channel: 9, note: 37, velocity: 0)), [])
    }

    func testLearnAllPadsThenFoldOutliers() {
        let r = MIDIRouter()
        r.startLearningAllPads()
        // A controller whose last four pads jump to notes 16–19 on channel 2.
        let notes = Array(36...47) + [16, 17, 18, 19]
        for (i, n) in notes.enumerated() {
            let ev = r.handle(.noteOn(channel: 1, note: n, velocity: 90))
            XCTAssertEqual(ev.first, .padLearned(slot: i, address: PadAddress(channel: 1, note: n)))
            _ = r.handle(.noteOff(channel: 1, note: n, velocity: 0))
        }
        XCTAssertEqual(r.learn, .idle)
        XCTAssertEqual(r.handle(.noteOn(channel: 1, note: 17, velocity: 127)), [.pad(index: 13, velocity: 1)])
        // Unlearned note on a learned pad channel still counts as a pad.
        XCTAssertNotNil(r.padIndex(channel: 1, note: 60))
    }

    func testPadsThatOnlySendReleases() {
        let r = MIDIRouter()
        r.settings.releaseOnlyVelocity = 0.75
        // velocity-0 note-on with nothing held is a hit
        XCTAssertEqual(r.handle(.noteOn(channel: 9, note: 36, velocity: 0)), [.pad(index: 0, velocity: 0.75)])
        // a normal press and release triggers exactly once
        XCTAssertEqual(r.handle(.noteOn(channel: 9, note: 38, velocity: 64)).count, 1)
        XCTAssertEqual(r.handle(.noteOff(channel: 9, note: 38, velocity: 0)), [])
    }

    func testLearnOnePadDoesNotDoubleTrigger() {
        let r = MIDIRouter()
        r.startLearningPad(4)
        _ = r.handle(.noteOn(channel: 9, note: 70, velocity: 100))
        XCTAssertEqual(r.handle(.noteOff(channel: 9, note: 70, velocity: 0)), [])
        XCTAssertEqual(r.handle(.noteOn(channel: 9, note: 70, velocity: 127)), [.pad(index: 4, velocity: 1)])
    }

    func testFaderIsDetectedAsAbsolute() {
        let r = MIDIRouter()
        XCTAssertEqual(r.handle(.controlChange(channel: 0, controller: 64, value: 10)), [])
        XCTAssertEqual(r.handle(.controlChange(channel: 0, controller: 64, value: 12)), [])
        let ev = r.handle(.controlChange(channel: 0, controller: 64, value: 15))
        XCTAssertTrue(ev.contains(.reportingDetected(controller: 64, reporting: .absolute)))
        XCTAssertTrue(ev.contains(.control(.tone, 15 / 127)))
    }

    func testEncoderIsDetectedAsRelative() {
        let r = MIDIRouter()
        r.controlValues[Control.attack.rawValue] = 0.5
        for _ in 0..<3 { XCTAssertTrue(r.handle(.controlChange(channel: 0, controller: 48, value: 1)).isEmpty) }
        let ev = r.handle(.controlChange(channel: 0, controller: 48, value: 1))
        XCTAssertTrue(ev.contains(.reportingDetected(controller: 48, reporting: .relative)))
        XCTAssertTrue(ev.contains(.control(.attack, 0.51)))
        let back = r.handle(.controlChange(channel: 0, controller: 48, value: 127))
        XCTAssertEqual(back, [.control(.attack, 0.5)])
    }

    func testForcedModes() {
        let r = MIDIRouter()
        r.settings.assignments[0].reporting = .absolute
        XCTAssertEqual(r.handle(.controlChange(channel: 0, controller: 64, value: 127)), [.control(.tone, 1)])
    }

    func testCCLearnAndUnmappedSustain() {
        let r = MIDIRouter()
        r.startLearningController(for: .tone)
        XCTAssertEqual(r.handle(.controlChange(channel: 0, controller: 74, value: 3)), [.ccLearned(control: .tone, controller: 74)])
        // CC64 was the old Tone fader; it is now free, so it is the sustain pedal again.
        XCTAssertEqual(r.handle(.controlChange(channel: 0, controller: 64, value: 127)), [.sustain(true)])
    }
}

final class SequencingTests: XCTestCase {
    func testArpUpAndUpDown() {
        var a = Arpeggiator()
        a.add(67); a.add(60); a.add(64)
        XCTAssertEqual((0..<4).compactMap { _ in a.next() }, [60, 64, 67, 60])
        a.mode = .upDown; a.step = 0
        XCTAssertEqual((0..<6).compactMap { _ in a.next() }, [60, 64, 67, 64, 60, 64])
        a.mode = .asPlayed; a.step = 0
        XCTAssertEqual((0..<3).compactMap { _ in a.next() }, [67, 60, 64])
        a.mode = .up; a.octaves = 2; a.step = 0
        XCTAssertEqual((0..<6).compactMap { _ in a.next() }, [60, 64, 67, 72, 76, 79])
    }

    func testClockTicksAtTempo() {
        let o = Offline(sampleRate: 32000, piano: false)
        o.engine.send(.tempo(120))
        o.engine.send(.beat(enabled: true, groove: .fourOnTheFloor))
        o.run(2)
        // 2 seconds at 120 BPM = 4 beats = 48 ticks.
        XCTAssertEqual(o.engine.clock.tick, 48)
    }

    func testArpAndBeatShareTheClock() {
        let o = Offline(sampleRate: 32000, piano: false)
        let acid = o.engine.patches.firstIndex { $0.id == "acid" }!
        o.engine.send(.patch(index: acid))
        o.engine.send(.tempo(120))
        o.engine.send(.arp(enabled: true, mode: .up, rate: .sixteenth, octaves: 1))
        o.engine.send(.beat(enabled: true, groove: .fourOnTheFloor))
        o.engine.send(.noteOn(note: 48, velocity: 0.8))
        o.engine.send(.noteOn(note: 55, velocity: 0.8))
        o.run(1)
        // After one second at 120 BPM both have advanced exactly 8 sixteenths.
        XCTAssertEqual(o.engine.clock.tick, 24)
        XCTAssertEqual(o.engine.arp.step, 0) // 8 steps over 2 notes wraps to 0
    }

    func testHoldLatchesUntilNextChord() {
        let o = Offline(piano: false)
        let pad = o.engine.patches.firstIndex { $0.id == "softpad" }!
        o.engine.send(.patch(index: pad))
        o.engine.send(.hold(true))
        o.engine.send(.noteOn(note: 60, velocity: 0.8))
        o.engine.send(.noteOff(note: 60))
        o.run(0.5)
        XCTAssertEqual(o.engine.voices.filter { $0.active && !$0.releasing }.count, 1)
        o.engine.send(.noteOn(note: 65, velocity: 0.8))
        o.run(0.1)
        XCTAssertEqual(o.engine.voices.filter { $0.active && !$0.releasing }.map(\.note), [65])
    }

    func testSustainPedal() {
        let o = Offline(piano: false)
        let pad = o.engine.patches.firstIndex { $0.id == "softpad" }!
        o.engine.send(.patch(index: pad))
        o.engine.send(.sustain(true))
        o.engine.send(.noteOn(note: 60, velocity: 0.8))
        o.engine.send(.noteOff(note: 60))
        o.run(0.3)
        XCTAssertEqual(o.engine.voices.filter { $0.active && !$0.releasing }.count, 1)
        o.engine.send(.sustain(false))
        o.run(0.05)
        XCTAssertEqual(o.engine.voices.filter { $0.active && !$0.releasing }.count, 0)
    }
}

final class BashTests: XCTestCase {
    func testScaleQuantize() {
        let s = Scale.majorPentatonic
        XCTAssertEqual((60...72).map { s.quantize($0) }, [60, 60, 62, 62, 64, 64, 67, 67, 67, 69, 69, 72, 72])
        XCTAssertEqual(s.note(index: 5, from: 48), 60)
    }

    func testBashNotesReleaseThemselves() {
        let o = Offline(piano: false)
        let box = o.engine.patches.firstIndex { $0.id == "softpad" }!
        o.engine.send(.bash(true))
        o.engine.send(.patch(index: box))
        o.engine.send(.noteOn(note: 61, velocity: 1))
        o.run(0.2)
        XCTAssertEqual(o.engine.voices.first { $0.active }?.note, 60, "notes are bent onto the scale")
        o.run(6)
        XCTAssertEqual(o.engine.activeVoices, 0, "held notes let go on their own")
    }

    func testBashIsQuieter() {
        func level(_ bash: Bool) -> Float {
            let o = Offline(piano: false)
            let p = o.engine.patches.firstIndex { $0.id == "marimba" }!
            o.engine.send(.bash(bash))
            o.engine.send(.patch(index: p))
            o.engine.send(.control(.volume, 1))
            o.engine.send(.noteOn(note: 60, velocity: 1))
            return peak(o.mono(o.run(0.5)))
        }
        XCTAssertLessThan(level(true), level(false) * 0.7)
    }
}

final class QueueTests: XCTestCase {
    func testOrderAndOverflow() {
        let q = CommandQueue(capacity: 4)
        XCTAssertTrue(q.push(.noteOn(note: 1, velocity: 1)))
        XCTAssertTrue(q.push(.noteOn(note: 2, velocity: 1)))
        XCTAssertTrue(q.push(.noteOn(note: 3, velocity: 1)))
        XCTAssertFalse(q.push(.noteOn(note: 4, velocity: 1)))
        if case let .noteOn(n, _)? = q.pop() { XCTAssertEqual(n, 1) } else { XCTFail() }
        XCTAssertTrue(q.push(.panic))
    }
}
