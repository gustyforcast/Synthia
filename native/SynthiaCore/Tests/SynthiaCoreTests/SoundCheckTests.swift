import XCTest
@testable import SynthiaCore

/// Measures every sound and every pad: it sounds, it stays in tune, it never
/// clips, harder hits are brighter, and every note ends.
final class SoundCheckTests: XCTestCase {
    let allPatches = Patches.library + Patches.bash

    func select(_ o: Offline, _ id: String) {
        let i = o.engine.patches.firstIndex { $0.id == id }!
        o.engine.send(.patch(index: i))
    }

    func dry(_ o: Offline) {
        o.engine.send(.control(.space, 0))
        o.engine.send(.control(.echo, 0))
    }

    func testEverySoundPlaysAndEnds() {
        for p in allPatches {
            let o = Offline()
            select(o, p.id)
            o.engine.send(.noteOn(note: 60, velocity: 0.8))
            let held = o.run(0.6)
            o.engine.send(.noteOff(note: 60))
            o.run(7)
            let tail = o.run(0.3)
            let heldAudio = o.mono(held)
            XCTAssertGreaterThan(peak(heldAudio), 0.01, "\(p.name) is silent")
            XCTAssertFalse(heldAudio.contains { $0.isNaN }, "\(p.name) produced NaN")
            XCTAssertLessThan(rms(o.mono(tail)), 0.0015, "\(p.name) never ends")
            XCTAssertEqual(o.engine.activeVoices, 0, "\(p.name) left a voice running")
        }
    }

    func testModelledInstrumentsAreInTune() {
        // Sounds whose fundamental is the played note.
        let ids = ["tine", "harp", "clav", "slapbass", "musicbox", "marimba", "toypiano", "kalimba", "grand"]
        for id in ids {
            for note in [45, 57, 69] {
                let o = Offline()
                dry(o)
                select(o, id)
                o.engine.send(.noteOn(note: note, velocity: 0.7))
                o.run(0.3)
                let window = o.run(0.3)
                // Damp the upper partials so inharmonic bar and tine modes don't
                // pull the measurement.
                let fundamental = lowpass(o.mono(window), cutoff: Music.frequency(Float(note)) * 1.4,
                                          sampleRate: o.engine.sampleRate)
                let f = zeroCrossingPitch(Array(fundamental.dropFirst(400).dropLast(400)), sampleRate: o.engine.sampleRate)
                let err = cents(f, Music.frequency(Float(note)))
                XCTAssertLessThan(abs(err), 2.5, "\(id) note \(note) is \(err) cents out (\(f) Hz)")
            }
        }
    }

    func testDenseFullVelocityChordNeverClips() {
        for p in allPatches {
            let o = Offline()
            select(o, p.id)
            o.engine.send(.control(.volume, 1))
            o.engine.send(.control(.bite, 1))
            o.engine.send(.control(.grit, 1))
            for n in [36, 40, 43, 48, 52, 55, 60, 64, 67, 72, 76, 79] { o.engine.send(.noteOn(note: n, velocity: 1)) }
            for pad in 0..<4 { o.engine.send(.pad(index: pad, velocity: 1)) }
            let r = o.run(1.5)
            let l = Array(o.left[r]), rr = Array(o.right[r])
            XCTAssertLessThanOrEqual(peak(l), 0.99, "\(p.name) passes full scale")
            XCTAssertLessThanOrEqual(peak(rr), 0.99, "\(p.name) passes full scale")
            XCTAssertFalse(l.contains { $0.isNaN || $0.isInfinite }, "\(p.name) blew up")
        }
    }

    func testHarderHitsAreBrighter() {
        let ids = ["tine", "harp", "clav", "slapbass", "bowl", "marimba", "grand", "acid"]
        for id in ids {
            func measure(_ v: Float) -> Float {
                let o = Offline()
                dry(o)
                select(o, id)
                o.engine.send(.noteOn(note: 52, velocity: v))
                return brightness(o.mono(o.run(0.25)))
            }
            let soft = measure(0.3), hard = measure(1)
            XCTAssertGreaterThan(hard, soft * 1.05, "\(id): a hard hit is not brighter (\(soft) vs \(hard))")
        }
    }

    func testEveryPadInEveryKitSoundsAndEnds() {
        for (k, kit) in Kits.all.enumerated() {
            for pad in 0..<16 {
                let o = Offline(piano: false)
                dry(o)
                o.engine.send(.kit(index: k))
                o.engine.send(.pad(index: pad, velocity: 1))
                let hit = o.run(0.3)
                XCTAssertGreaterThan(peak(o.mono(hit)), 0.01, "\(kit.name) pad \(pad + 1) is silent")
                o.run(7)
                XCTAssertEqual(o.engine.drums.filter(\.active).count, 0, "\(kit.name) pad \(pad + 1) never ends")
            }
        }
    }

    func testHarderPadHitsAreBrighter() {
        for pad in [1, 4, 8] {
            func measure(_ v: Float) -> Float {
                let o = Offline(piano: false)
                dry(o)
                o.engine.send(.pad(index: pad, velocity: v))
                return brightness(o.mono(o.run(0.08)))
            }
            XCTAssertGreaterThan(measure(1), measure(0.3), "pad \(pad + 1) is not brighter when hit harder")
        }
    }

    func testClosedHatChokesOpenHat() {
        let o = Offline(piano: false)
        dry(o)
        o.engine.send(.pad(index: Kit.Role.openHat.rawValue, velocity: 1))
        o.run(0.05)
        o.engine.send(.pad(index: Kit.Role.closedHat.rawValue, velocity: 0.2))
        o.run(0.2)
        let open = o.engine.drums.filter { $0.active && $0.spec.kind == .openHat && $0.amp > 0.001 }
        XCTAssertTrue(open.isEmpty, "the open hat should be cut off")
    }

    func testChangingSoundMidNoteIsSafe() {
        let o = Offline()
        select(o, "harp")
        o.engine.send(.noteOn(note: 60, velocity: 1))
        o.run(0.1)
        select(o, "acid")
        o.engine.send(.noteOn(note: 48, velocity: 1))
        let r = o.run(0.3)
        XCTAssertFalse(o.mono(r).contains { $0.isNaN })
        XCTAssertLessThanOrEqual(peak(o.mono(r)), 0.99)
    }
}
