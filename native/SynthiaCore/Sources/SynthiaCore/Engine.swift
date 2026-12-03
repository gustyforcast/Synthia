import Foundation
import Synchronization

/// The whole instrument: synth voices, drums, arpeggiator, beat, effects and
/// the master limiter. The app sends `Command`s from any thread and the audio
/// thread calls `render`. Nothing in `render` allocates or locks.
public final class SynthEngine: @unchecked Sendable {
    public let sampleRate: Float
    public let maxFrames: Int
    public let commands = CommandQueue()
    public let scope = ScopeBuffer()

    /// Library sounds followed by Bash sounds.
    public let patches: [Patch]
    public let kits: [Kit]

    // Read by the UI.
    private let activeVoiceCount = Atomic<Int>(0)
    private let beatStepValue = Atomic<Int>(-1)
    private let peakBits = Atomic<UInt32>(0)
    public var activeVoices: Int { activeVoiceCount.load(ordering: .relaxed) }
    /// The current 16th step while the clock runs, else -1.
    public var beatStep: Int { beatStepValue.load(ordering: .relaxed) }
    /// The output peak since the last read, 0...1.
    public func takePeak() -> Float { Float(bitPattern: peakBits.exchange(0, ordering: .relaxed)) }

    // Synth
    static let polyphony = 16
    var voices: [Voice]
    /// Which patch each voice was started with, so changing sound mid-note is safe.
    var voiceIndexPatch = [Int](repeating: 0, count: SynthEngine.polyphony)
    var order: UInt64 = 0
    var patchIndex = 0
    var resolved: [Resolved]
    var controls = Control.allCases.map(\.neutral)
    var bend: Float = 0
    var mod: Float = 0
    var sustainPedal = false
    var piano: PianoBank?

    // Note bookkeeping (fixed sizes)
    var keysDown = [Bool](repeating: false, count: 128)
    var keysDownCount = 0
    var lastVelocity: Float = 0.8
    var monoStack = [Int](repeating: 0, count: 16)
    var monoCount = 0
    var hold = false
    var latched = [Bool](repeating: false, count: 128)

    // Drums
    var drums: [DrumVoice]
    var kitIndex = 0

    // Sequencing
    var clock = Clock()
    var arp = Arpeggiator()
    var beatOn = false
    var groove: Groove = .boomBap
    let grooveTable = GrooveTable()
    var pendingPads = [Int](repeating: 0, count: 8)
    var pendingVels = [Float](repeating: 0, count: 8)
    var pendingCount = 0
    var pendingDelay: Double = 0

    // Bash
    var bash = false
    var noteStartTime = [Int](repeating: 0, count: 128)
    var sampleClock = 0
    let bashScale = Scale.majorPentatonic
    var bashTreble = SVF()

    // Mix
    let synthL: UnsafeMutablePointer<Float>
    let synthR: UnsafeMutablePointer<Float>
    let drumL: UnsafeMutablePointer<Float>
    let drumR: UnsafeMutablePointer<Float>
    var reverb: Reverb
    var delay: PingPongDelay
    var chorus: Chorus
    var limiter: Limiter
    var masterGain = OnePole()
    var scopeWrite = 0

    public init(sampleRate: Float, maxFrames: Int = 4096) {
        self.sampleRate = sampleRate
        self.maxFrames = maxFrames
        patches = Patches.library + Patches.bash
        kits = Kits.all
        voices = (0..<SynthEngine.polyphony).map { Voice(sampleRate: sampleRate, seed: UInt32(1234 + $0 * 77)) }
        drums = (0..<24).map { DrumVoice(seed: UInt32(999 + $0 * 31)) }
        resolved = Array(repeating: Resolved(), count: Patches.library.count + Patches.bash.count)
        synthL = .allocate(capacity: maxFrames); synthR = .allocate(capacity: maxFrames)
        drumL = .allocate(capacity: maxFrames); drumR = .allocate(capacity: maxFrames)
        reverb = Reverb(sampleRate: sampleRate)
        delay = PingPongDelay(sampleRate: sampleRate)
        chorus = Chorus(sampleRate: sampleRate)
        limiter = Limiter(sampleRate: sampleRate)
        masterGain.set(cutoff: 20, sampleRate: sampleRate)
        bashTreble.set(cutoff: 3800, q: 0.6, sampleRate: sampleRate)
        clock.set(bpm: 110, sampleRate: sampleRate)
        resolveAll()
        updateDelayTime()
    }

    deinit {
        for v in voices { v.free() }
        reverb.free(); delay.free(); chorus.free()
        synthL.deallocate(); synthR.deallocate(); drumL.deallocate(); drumR.deallocate()
    }

    @discardableResult
    public func send(_ c: Command) -> Bool { commands.push(c) }

    // MARK: - Rendering

    /// Fills `left` and `right` with `frames` samples. Audio thread only.
    public func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        while let c = commands.pop() { apply(c) }
        var done = 0
        while done < frames {
            var n = min(frames - done, maxFrames)
            if clock.running {
                if clock.untilNextTick <= 0 {
                    onTick()
                    clock.untilNextTick += clock.samplesPerTick
                }
                n = min(n, max(1, Int(clock.untilNextTick.rounded(.up))))
            }
            if pendingCount > 0 {
                if pendingDelay <= 0 {
                    for i in 0..<pendingCount { triggerPad(pendingPads[i], pendingVels[i]) }
                    pendingCount = 0
                } else {
                    n = min(n, max(1, Int(pendingDelay.rounded(.up))))
                }
            }
            renderBlock(n, left + done, right + done)
            if clock.running { clock.untilNextTick -= Double(n) }
            if pendingCount > 0 { pendingDelay -= Double(n) }
            done += n
        }
    }

    private func renderBlock(_ n: Int, _ outL: UnsafeMutablePointer<Float>, _ outR: UnsafeMutablePointer<Float>) {
        synthL.update(repeating: 0, count: n); synthR.update(repeating: 0, count: n)
        drumL.update(repeating: 0, count: n); drumR.update(repeating: 0, count: n)

        var active = 0
        let bashHoldLimit = Int(sampleRate * 2.5)
        for i in 0..<voices.count where voices[i].active {
            let pi = voiceIndexPatch[i]
            if bash && voices[i].held && !voices[i].releasing && sampleClock - noteStartTime[voices[i].note] > bashHoldLimit {
                voices[i].release(patch: patches[pi], res: resolved[pi], sampleRate: sampleRate)
            }
            voices[i].render(into: synthL, synthR, count: n, patch: patches[pi], res: resolved[pi],
                             sampleRate: sampleRate, bend: bend, vibrato: mod, piano: piano)
            if voices[i].active { active += 1 }
        }
        for i in 0..<drums.count where drums[i].active {
            drums[i].render(into: drumL, drumR, count: n, sampleRate: sampleRate)
        }

        let r = resolved[patchIndex]
        let chorusMix = patches[patchIndex].chorus
        let revSend = r.reverbSend * 0.9
        let dlySend = r.delaySend * 0.7
        let target = r.volume * r.volume * (bash ? 0.45 : 1)
        var peak: Float = 0
        for i in 0..<n {
            var l = synthL[i], rr = synthR[i]
            if chorusMix > 0 {
                let (cl, cr) = chorus.process((l + rr) * 0.5)
                l = l * (1 - chorusMix * 0.4) + cl * chorusMix * 0.8
                rr = rr * (1 - chorusMix * 0.4) + cr * chorusMix * 0.8
            }
            let dl = drumL[i], dr = drumR[i]
            let monoSynth = (l + rr) * 0.5
            let (el, er) = delay.process(monoSynth * dlySend)
            let (vl, vr) = reverb.process(monoSynth * revSend + (dl + dr) * 0.5 * 0.12)
            var ml = l + dl + el + vl
            var mr = rr + dr + er + vr
            let g = masterGain.process(target)
            ml *= g * 0.7; mr *= g * 0.7
            if bash {
                let soft = bashTreble.low((ml + mr) * 0.5)
                let side = (ml - mr) * 0.3
                ml = soft + side; mr = soft - side
            }
            let (ol, or) = limiter.process(ml, mr)
            outL[i] = ol
            outR[i] = or
            peak = max(peak, abs(ol), abs(or))
            scope.write((ol + or) * 0.5, at: scopeWrite)
            scopeWrite += 1
            if scopeWrite == scope.size { scopeWrite = 0 }
        }
        scope.writeIndex.store(scopeWrite, ordering: .relaxed)
        sampleClock += n
        activeVoiceCount.store(active, ordering: .relaxed)
        let prev = Float(bitPattern: peakBits.load(ordering: .relaxed))
        if peak > prev { peakBits.store(peak.bitPattern, ordering: .relaxed) }
    }


    // MARK: - Commands

    func apply(_ c: Command) {
        switch c {
        case let .noteOn(note, velocity): keyDown(note, velocity)
        case let .noteOff(note): keyUp(note)
        case let .pad(index, velocity): triggerPad(index, velocity)
        case let .patch(index):
            guard index >= 0 && index < patches.count, index != patchIndex else { return }
            // Old notes keep their own sound; the mono stack starts fresh.
            patchIndex = index
            monoCount = 0
        case let .kit(index):
            if index >= 0 && index < kits.count { kitIndex = index }
        case let .control(control, value):
            controls[control.rawValue] = clamp(value, 0, 1)
            resolveAll()
        case let .bend(semitones): bend = semitones
        case let .mod(value): mod = clamp(value, 0, 1)
        case let .sustain(down):
            sustainPedal = down
            if !down {
                for i in 0..<voices.count where voices[i].active && voices[i].sustained {
                    releaseVoice(i)
                }
            }
        case let .arp(enabled, mode, rate, octaves):
            let wasOn = arp.enabled
            arp.mode = mode; arp.rate = rate; arp.octaves = max(1, min(2, octaves))
            arp.enabled = enabled
            if enabled && !wasOn {
                // Fold currently held keys into the arpeggio.
                arp.clear()
                for n in 0..<128 where keysDown[n] || latched[n] { arp.add(n) }
                releaseAllSynthVoices()
            } else if !enabled && wasOn {
                stopArpNote()
                arp.clear()
            }
            updateClockRunning()
        case let .hold(on):
            hold = on
            if !on {
                for n in 0..<128 where latched[n] && !keysDown[n] {
                    latched[n] = false
                    if arp.enabled { arp.remove(n) } else { noteOffInternal(n) }
                }
            }
        case let .beat(enabled, g):
            beatOn = enabled
            groove = g
            updateClockRunning()
        case let .tempo(bpm):
            clock.set(bpm: bpm, sampleRate: sampleRate)
            updateDelayTime()
        case let .bash(on):
            bash = on
            if on { hold = false; arp.enabled = false; beatOn = false; updateClockRunning() }
            panicAll()
        case let .piano(bank):
            piano = bank
        case .panic:
            panicAll()
        }
    }

    private func resolveAll() {
        for i in 0..<patches.count { resolved[i] = Resolved(patch: patches[i], controls: controls) }
    }

    private func updateDelayTime() {
        // A dotted eighth: three 16ths.
        let seconds = 60 / clock.bpm * 0.75
        delay.targetTime = min(seconds, 2) * sampleRate
    }

    private func updateClockRunning() {
        if arp.enabled || beatOn {
            clock.start()
        } else {
            clock.stop()
            beatStepValue.store(-1, ordering: .relaxed)
        }
    }

    // MARK: - Notes

    private func keyDown(_ rawNote: Int, _ velocity: Float) {
        var note = rawNote
        if bash { note = bashScale.quantize(note) }
        guard note >= 0 && note < 128 else { return }
        let vel = clamp(velocity, 0.01, 1)
        lastVelocity = vel
        // A fresh chord after everything was let go clears latched notes.
        if hold && keysDownCount == 0 {
            for n in 0..<128 where latched[n] {
                latched[n] = false
                if arp.enabled { arp.remove(n) } else { noteOffInternal(n) }
            }
        }
        if !keysDown[note] { keysDown[note] = true; keysDownCount += 1 }
        noteStartTime[note] = sampleClock
        if arp.enabled {
            arp.add(note)
        } else {
            noteOnInternal(note, vel)
        }
    }

    private func keyUp(_ rawNote: Int) {
        var note = rawNote
        if bash { note = bashScale.quantize(note) }
        guard note >= 0 && note < 128 else { return }
        if keysDown[note] { keysDown[note] = false; keysDownCount -= 1 }
        if hold {
            latched[note] = true
            return
        }
        if arp.enabled {
            arp.remove(note)
            if arp.heldCount == 0 { stopArpNote() }
        } else {
            noteOffInternal(note)
        }
    }

    func noteOnInternal(_ note: Int, _ vel: Float) {
        let p = patches[patchIndex]
        let res = resolved[patchIndex]
        order += 1
        if p.mono {
            // Last-note priority with a small stack for trills.
            removeFromMono(note)
            if monoCount < monoStack.count { monoStack[monoCount] = note; monoCount += 1 }
            if voices[0].active && voiceIndexPatch[0] != patchIndex {
                // A note from the previous sound: move it aside and let it ring out.
                if let free = freeVoice(excluding: 0) {
                    swapVoices(0, free)
                    releaseVoice(free)
                } else {
                    voices[0].choke(sampleRate: sampleRate)
                }
            }
            let legato = voices[0].active && voices[0].held && !voices[0].releasing
            voiceIndexPatch[0] = patchIndex
            voices[0].start(note: note, velocity: vel, patch: p, res: res, sampleRate: sampleRate,
                            order: order, piano: piano, legato: legato)
            return
        }
        // Retrigger the same note on the same voice.
        var slot = -1
        for i in 0..<voices.count where voices[i].active && voices[i].note == note && voiceIndexPatch[i] == patchIndex {
            slot = i; break
        }
        if slot < 0 { slot = freeVoice(excluding: -1) ?? stealVoice() }
        voiceIndexPatch[slot] = patchIndex
        voices[slot].start(note: note, velocity: vel, patch: p, res: res, sampleRate: sampleRate,
                           order: order, piano: piano, legato: false)
    }

    func noteOffInternal(_ note: Int) {
        let p = patches[patchIndex]
        if p.mono && voiceIndexPatch[0] == patchIndex {
            removeFromMono(note)
            if voices[0].active && voices[0].note == note {
                if monoCount > 0 {
                    let prev = monoStack[monoCount - 1]
                    order += 1
                    voices[0].start(note: prev, velocity: voices[0].velocity, patch: p, res: resolved[patchIndex],
                                    sampleRate: sampleRate, order: order, piano: piano, legato: true)
                } else if sustainPedal {
                    voices[0].sustained = true
                    voices[0].held = false
                } else {
                    releaseVoice(0)
                }
            }
            return
        }
        for i in 0..<voices.count where voices[i].active && voices[i].note == note && voices[i].held {
            if sustainPedal {
                voices[i].held = false
                voices[i].sustained = true
            } else {
                releaseVoice(i)
            }
        }
    }

    private func releaseVoice(_ i: Int) {
        let pi = voiceIndexPatch[i]
        voices[i].release(patch: patches[pi], res: resolved[pi], sampleRate: sampleRate)
    }

    private func removeFromMono(_ note: Int) {
        var j = 0
        for i in 0..<monoCount where monoStack[i] != note { monoStack[j] = monoStack[i]; j += 1 }
        monoCount = j
    }

    private func freeVoice(excluding: Int) -> Int? {
        for i in 0..<voices.count where i != excluding && !voices[i].active { return i }
        return nil
    }

    private func swapVoices(_ a: Int, _ b: Int) {
        voices.swapAt(a, b)
        let t = voiceIndexPatch[a]; voiceIndexPatch[a] = voiceIndexPatch[b]; voiceIndexPatch[b] = t
    }

    /// Prefers the oldest releasing voice, then the oldest held one.
    private func stealVoice() -> Int {
        var best = 0
        var bestOrder = UInt64.max
        for i in 0..<voices.count where voices[i].releasing && voices[i].startOrder < bestOrder {
            best = i; bestOrder = voices[i].startOrder
        }
        if bestOrder == .max {
            for i in 0..<voices.count where voices[i].startOrder < bestOrder {
                best = i; bestOrder = voices[i].startOrder
            }
        }
        return best
    }

    private func releaseAllSynthVoices() {
        for i in 0..<voices.count where voices[i].active && !voices[i].releasing { releaseVoice(i) }
        monoCount = 0
    }

    private func panicAll() {
        for i in 0..<voices.count { voices[i].active = false }
        for i in 0..<drums.count { drums[i].active = false }
        arp.clear()
        arp.sounding = -1
        monoCount = 0
        for n in 0..<128 { keysDown[n] = false; latched[n] = false }
        keysDownCount = 0
        sustainPedal = false
        pendingCount = 0
        reverb.clear(); delay.clear(); chorus.clear()
    }

    // MARK: - Pads

    func triggerPad(_ index: Int, _ velocity: Float) {
        let kit = kits[kitIndex]
        guard index >= 0 && index < kit.pads.count else { return }
        let spec = kit.pads[index]
        let isClosingHat = spec.kind == .closedHat || spec.kind == .pedalHat
        var slot = -1
        for i in 0..<drums.count {
            if drums[i].active {
                // Retriggering a pad cuts its previous hit; a closing hat cuts an open one.
                if drums[i].pad == index && drums[i].t > Int(sampleRate * 0.01) { drums[i].choke(sampleRate: sampleRate) }
                if isClosingHat && drums[i].spec.kind == .openHat { drums[i].choke(sampleRate: sampleRate) }
            } else if slot < 0 {
                slot = i
            }
        }
        if slot < 0 {
            var oldest = 0
            for i in 0..<drums.count where drums[i].t > drums[oldest].t { oldest = i }
            slot = oldest
        }
        drums[slot].trigger(pad: index, spec: spec, velocity: clamp(velocity, 0.05, 1) * (bash ? 0.7 : 1), sampleRate: sampleRate)
    }

    // MARK: - Clock

    private func stopArpNote() {
        if arp.sounding >= 0 {
            noteOffInternal(arp.sounding)
            arp.sounding = -1
        }
    }

    private func onTick() {
        let tick = clock.tick
        clock.tick += 1

        if arp.enabled {
            if arp.offAt >= 0 && tick >= arp.offAt {
                stopArpNote()
                arp.offAt = -1
            }
            if tick % arp.rate.ticks == 0 {
                stopArpNote()
                if let n = arp.next(), n < 128 {
                    noteOnInternal(n, lastVelocity)
                    arp.sounding = n
                    arp.offAt = tick + max(1, Int(Float(arp.rate.ticks) * arp.gate))
                }
            }
        }

        if beatOn && tick % 3 == 0 {
            let step = (tick / 3) % 16
            beatStepValue.store(step, ordering: .relaxed)
            let idx = grooveTable.index(groove, step)
            let count = grooveTable.counts[idx]
            if count > 0 {
                if step % 2 == 1 && groove.swing > 0 {
                    // Off-beats land late by the swing amount.
                    pendingCount = count
                    for k in 0..<count { pendingPads[k] = grooveTable.pads[idx][k]; pendingVels[k] = grooveTable.vels[idx][k] }
                    pendingDelay = clock.samplesPerTick * 3 * Double(groove.swing)
                } else {
                    for k in 0..<count { triggerPad(grooveTable.pads[idx][k], grooveTable.vels[idx][k]) }
                }
            }
        } else if beatOn == false && tick % 3 == 0 && arp.enabled {
            beatStepValue.store((tick / 3) % 16, ordering: .relaxed)
        }
    }
}
