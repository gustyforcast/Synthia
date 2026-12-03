import Foundation

/// The recorded piano: one entry per recorded note and dynamic.
public final class PianoBank: @unchecked Sendable {
    public struct Sample {
        public let root: Int
        public let layer: Int
        let left: UnsafeMutablePointer<Float>
        let right: UnsafeMutablePointer<Float>
        public let frames: Int
        public let sampleRate: Float
    }

    public private(set) var samples: [Sample] = []
    public private(set) var layers = 0

    public init() {}

    deinit {
        for s in samples { s.left.deallocate(); s.right.deallocate() }
    }

    /// Adds a recording. `layer` 0 is the softest. Call before handing the
    /// bank to the engine.
    public func add(root: Int, layer: Int, left: [Float], right: [Float], sampleRate: Float) {
        let n = min(left.count, right.count)
        let l = UnsafeMutablePointer<Float>.allocate(capacity: n + 2)
        let r = UnsafeMutablePointer<Float>.allocate(capacity: n + 2)
        l.initialize(repeating: 0, count: n + 2)
        r.initialize(repeating: 0, count: n + 2)
        for i in 0..<n { l[i] = left[i]; r[i] = right[i] }
        samples.append(Sample(root: root, layer: layer, left: l, right: r, frames: n, sampleRate: sampleRate))
        layers = max(layers, layer + 1)
    }

    /// The recording nearest to `note` in the given dynamic layer.
    func find(note: Int, layer: Int) -> Int {
        var best = -1
        var bestDist = Int.max
        for (i, s) in samples.enumerated() where s.layer == layer {
            let d = abs(s.root - note)
            if d < bestDist { bestDist = d; best = i }
        }
        if best < 0 {
            for (i, s) in samples.enumerated() {
                let d = abs(s.root - note) * 4 + abs(s.layer - layer)
                if d < bestDist { bestDist = d; best = i }
            }
        }
        return best
    }
}

/// Patch values after the macros and controls are applied. Worked out once per
/// audio block, not per sample.
struct Resolved {
    var cutoffScale: Float = 1
    var resonance: Float = 0.8
    var drive: Float = 0
    var attack: Float = 0.003
    var release: Float = 0.25
    var filterEnvOctaves: Float = 0
    var wobbleRate: Float = 0
    var wobbleOctaves: Float = 0
    var brightness: Float = 0.5
    var width: Float = 0.3
    var reverbSend: Float = 0.2
    var delaySend: Float = 0
    var volume: Float = 0.8

    init() {}

    init(patch p: Patch, controls c: [Float]) {
        let tone = c[Control.tone.rawValue]
        let bite = c[Control.bite.rawValue]
        cutoffScale = powf(2, (tone - 0.5) * 5)
        brightness = tone
        resonance = p.resonance * powf(3, (bite - 0.5) * 2)
        drive = clamp(p.drive + (bite - 0.5) * 0.6 + (c[Control.grit.rawValue] - 0.5) * 1.2, 0, 1)
        attack = p.attack * powf(8, (c[Control.attack.rawValue] - 0.5) * 2)
        release = p.release * powf(6, (c[Control.release.rawValue] - 0.5) * 2)
        filterEnvOctaves = p.filterEnvOctaves * c[Control.sweep.rawValue] * 2
        let wr = c[Control.wobbleRate.rawValue]
        wobbleRate = (p.wobbleRate > 0 ? p.wobbleRate : 3) * powf(4, (wr - 0.5) * 2)
        wobbleOctaves = clamp(p.wobbleOctaves + (c[Control.wobbleDepth.rawValue] - 0.5) * 4, 0, 4)
        width = clamp(p.stereoWidth + (c[Control.width.rawValue] - 0.5), 0, 1)
        reverbSend = clamp(p.reverb + (c[Control.space.rawValue] - 0.5), 0, 1)
        delaySend = clamp(p.delay + (c[Control.echo.rawValue] - 0.5), 0, 1)
        volume = c[Control.volume.rawValue]
    }
}

/// One sounding note.
struct Voice {
    static let scratchSize = 48
    // scratch layout
    static let uniPhase = 0      // 5
    static let uniMul = 6        // 5
    static let modalPhase = 12   // 8
    static let modalLevel = 20   // 8
    static let modalCoef = 28    // 8
    static let modalInc = 36     // 8

    var active = false
    var held = false          // key is down
    var sustained = false     // key is up but the pedal holds it
    var releasing = false
    var note = 0
    var velocity: Float = 0
    var age: Int = 0
    var startOrder: UInt64 = 0

    var freq: Float = 440
    var targetFreq: Float = 440
    var pan: Float = 0

    let scratch: UnsafeMutablePointer<Float>
    var osc2 = Oscillator()
    var sub = Oscillator()
    var filter = SVF()
    var amp = Envelope()
    var fenv = Envelope()
    var pitchEnv: Float = 0
    var pitchEnvCoef: Float = 0
    var lfoPhase: Float = 0
    var vibPhase: Float = 0
    var noise: Noise
    var crushCount: Float = 0
    var crushHold: Float = 0
    var filterTick = 0

    var fmCarrier: Float = 0
    var fmMod: Float = 0
    var fmIndex: Float = 0
    var fmIndexCoef: Float = 1
    var fmIndexFloor: Float = 0

    var ks: DelayBuffer
    var ksPrev: Float = 0
    var dcIn: Float = 0
    var dcOut: Float = 0
    var ksGain: Float = 0.99
    var exciteLeft = 0
    var excite = OnePole()
    var body = SVF()

    var sampleIndex = -1
    var samplePos: Double = 0
    var sampleStep: Double = 1
    var sampleTone = SVF()

    var follower: Float = 0

    init(sampleRate: Float, seed: UInt32) {
        scratch = .allocate(capacity: Voice.scratchSize)
        scratch.initialize(repeating: 0, count: Voice.scratchSize)
        ks = DelayBuffer(size: Int(sampleRate / 16) + 4)
        noise = Noise(seed: seed)
    }

    func free() {
        scratch.deallocate()
        ks.free()
    }

    /// Starts the note. `retrigger` keeps the oscillator state for legato.
    mutating func start(note: Int, velocity: Float, patch p: Patch, res: Resolved,
                        sampleRate sr: Float, order: UInt64, piano: PianoBank?, legato: Bool) {
        let wasActive = active
        self.note = note
        self.velocity = velocity
        active = true
        held = true
        sustained = false
        releasing = false
        startOrder = order
        targetFreq = Music.frequency(Float(note))
        if !(legato && wasActive && p.glide > 0) { freq = targetFreq }
        if legato && wasActive && p.mono { return }

        age = 0
        follower = 1
        pan = clamp(Float(note - 60) / 30, -1, 1) * res.width * 0.7
        amp.level = 0
        amp.configure(attack: p.swell ? max(res.attack, 0.8) : res.attack,
                      decay: p.decay, sustain: p.sustain, release: res.release, sampleRate: sr)
        amp.gateOn()
        fenv.level = 0
        fenv.configure(attack: p.filterAttack, decay: p.filterDecay, sustain: 0, release: 0.2, sampleRate: sr)
        fenv.gateOn()
        pitchEnv = p.pitchEnvSemitones
        pitchEnvCoef = decayCoefficient(seconds: max(p.pitchEnvTime, 0.001) * 3, sampleRate: sr)
        filterTick = 0
        filter.reset()

        switch p.model {
        case .analog:
            let n = max(1, min(5, p.unison))
            for u in 0..<n {
                let spread: Float = n == 1 ? 0 : (Float(u) - Float(n - 1) / 2) / (Float(n - 1) / 2)
                scratch[Voice.uniMul + u] = powf(2, spread * p.unisonSpread / 1200)
                scratch[Voice.uniPhase + u] = Float(u) * 0.37
            }
        case .fm:
            fmCarrier = 0; fmMod = 0
            fmIndex = p.fmIndex * (0.35 + 0.65 * velocity) * (0.4 + 1.2 * res.brightness)
            fmIndexFloor = fmIndex * p.fmIndexSustain
            fmIndexCoef = decayCoefficient(seconds: p.fmIndexDecay, sampleRate: sr)
        case .pluck:
            ks.clear()
            ksPrev = 0
            dcIn = 0; dcOut = 0
            let f = targetFreq
            let decay = p.pluckDecay * powf(220 / f, 0.5)
            ksGain = powf(0.001, 1 / max(decay * f, 1))
            exciteLeft = Int(sr / f)
            let bright = clamp(p.pluckBrightness * (0.2 + 0.8 * velocity) * (0.5 + res.brightness), 0.05, 1.5)
            excite.y = 0
            excite.set(cutoff: 150 + 11000 * bright * bright, sampleRate: sr)
            if p.bodyHz > 0 { body.reset(); body.set(cutoff: p.bodyHz, q: 1.4, sampleRate: sr) }
        case .modal:
            let tilt = 1.6 * (1 - res.brightness)
            for i in 0..<8 {
                guard i < p.partials.count else { scratch[Voice.modalLevel + i] = 0; continue }
                let part = p.partials[i]
                let pf = targetFreq * part.ratio
                if pf > sr * 0.45 { scratch[Voice.modalLevel + i] = 0; continue }
                let octavesUp = log2f(max(part.ratio, 1))
                scratch[Voice.modalPhase + i] = 0
                scratch[Voice.modalLevel + i] = part.gain * powf(max(velocity, 0.05), 0.4 + tilt * octavesUp * 0.5)
                // Higher partials die faster on higher notes, as on real bars.
                let d = part.decay <= 0 ? 0 : part.decay * powf(261.6 / targetFreq, 0.35)
                scratch[Voice.modalCoef + i] = d <= 0 ? 1 : decayCoefficient(seconds: d, sampleRate: sr)
                scratch[Voice.modalInc + i] = part.ratio
            }
        case .sample:
            sampleIndex = -1
            if let piano, piano.layers > 0 {
                let layer = min(piano.layers - 1, Int(velocity * Float(piano.layers) * 0.999))
                let idx = piano.find(note: note, layer: layer)
                if idx >= 0 {
                    let s = piano.samples[idx]
                    sampleIndex = idx
                    samplePos = 0
                    sampleStep = Double(powf(2, Float(note - s.root) / 12) * s.sampleRate / sr)
                }
            }
            let cut = 20000 * powf(2, (res.brightness - 0.75) * 6)
            sampleTone.reset()
            sampleTone.set(cutoff: cut, q: 0.6, sampleRate: sr)
            if sampleIndex < 0 { active = false }
        }
    }

    mutating func release(patch p: Patch, res: Resolved, sampleRate sr: Float) {
        held = false
        sustained = false
        releasing = true
        var rel = res.release
        if p.model == .sample && note >= p.undampedAbove { rel = 3 }
        if p.model == .pluck && !p.muteOnRelease { rel = max(rel, 1.5) }
        amp.configure(attack: res.attack, decay: p.decay, sustain: p.sustain, release: rel, sampleRate: sr)
        amp.gateOff()
    }

    /// Cuts the note quickly, for voice stealing.
    mutating func choke(sampleRate sr: Float) {
        amp.releaseCoef = decayCoefficient(seconds: 0.012, sampleRate: sr)
        amp.gateOff()
        held = false
        releasing = true
    }

    /// Adds this voice's output into `left` / `right`.
    mutating func render(into left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>,
                         count: Int, patch p: Patch, res: Resolved, sampleRate sr: Float,
                         bend: Float, vibrato: Float, piano: PianoBank?) {
        guard active else { return }
        let invSR = 1 / sr
        let velGain: Float = (0.25 + 0.75 * velocity) * p.gain
        let glideCoef: Float = p.glide > 0 ? decayCoefficient(seconds: p.glide, sampleRate: sr) : 0
        let lpan = sqrtf(0.5 * (1 - pan))
        let rpan = sqrtf(0.5 * (1 + pan))
        let lfoInc = res.wobbleRate * invSR
        let vibInc: Float = 5.5 * invSR
        let vibDepth = (p.vibratoCents + vibrato * 40) / 1200
        let driveAmt = res.drive * 6
        let baseCutoff = p.cutoff * res.cutoffScale
            * powf(targetFreq / 261.6, p.keyTrack)
            * powf(2, (velocity - 0.7) * p.velocityToCutoff)

        for i in 0..<count {
            freq = targetFreq + (freq - targetFreq) * glideCoef
            pitchEnv *= pitchEnvCoef
            vibPhase += vibInc
            if vibPhase >= 1 { vibPhase -= 1 }
            let semis = bend + pitchEnv
            var mul: Float = semis == 0 ? 1 : powf(2, semis / 12)
            if vibDepth > 0 { mul *= 1 + vibDepth * 0.693 * sinf(2 * .pi * vibPhase) }
            let f = freq * mul
            let inc = f * invSR
            let a = amp.next()
            var sl: Float = 0
            var sr2: Float = 0
            var mono: Float = 0
            var stereo = false

            switch p.model {
            case .analog:
                var s: Float = 0
                let n = max(1, min(5, p.unison))
                for u in 0..<n {
                    let ui = inc * scratch[Voice.uniMul + u]
                    let t = scratch[Voice.uniPhase + u]
                    let dt = min(ui, 0.5)
                    switch p.wave1 {
                    case .saw: s += 2 * t - 1 - Oscillator.blep(t, dt)
                    case .square:
                        var v: Float = t < p.pulseWidth ? 1 : -1
                        v += Oscillator.blep(t, dt)
                        var t2 = t - p.pulseWidth
                        if t2 < 0 { t2 += 1 }
                        v -= Oscillator.blep(t2, dt)
                        s += v
                    case .triangle: s += 4 * abs(t - 0.5) - 1
                    case .sine: s += sinf(2 * .pi * t)
                    }
                    var np = t + ui
                    if np >= 1 { np -= 1 }
                    scratch[Voice.uniPhase + u] = np
                }
                s /= sqrtf(Float(n))
                if p.osc2Level > 0 {
                    let m2 = powf(2, (p.osc2Semitones + p.osc2Detune / 100) / 12)
                    s += p.osc2Level * osc2.next(p.wave2, inc: inc * m2, width: p.pulseWidth)
                }
                if p.subLevel > 0 { s += p.subLevel * sub.next(.square, inc: inc * 0.5) }
                if p.noiseLevel > 0 { s += p.noiseLevel * noise.next() }
                if p.crush > 0 {
                    crushCount += 1
                    if crushCount >= 1 + p.crush * 24 { crushCount = 0; crushHold = s }
                    s = crushHold
                }
                // Filter, updated every 8 samples.
                if filterTick == 0 {
                    lfoPhase += lfoInc * 8
                    if lfoPhase >= 1 { lfoPhase -= 1 }
                    let fe = fenv.level
                    var oct = fe * res.filterEnvOctaves
                    if res.wobbleOctaves > 0 { oct += res.wobbleOctaves * (0.5 - 0.5 * cosf(2 * .pi * lfoPhase)) - res.wobbleOctaves * 0.5 }
                    filter.set(cutoff: baseCutoff * powf(2, oct), q: res.resonance, sampleRate: sr)
                }
                filterTick = (filterTick + 1) & 7
                _ = fenv.next()
                let out = filter.process(s)
                mono = p.filterMode == .lowpass ? out.0 : out.1 * 1.5
            case .fm:
                fmIndex = fmIndexFloor + (fmIndex - fmIndexFloor) * fmIndexCoef
                fmMod += inc * p.fmRatio
                if fmMod >= 1 { fmMod -= floorf(fmMod) }
                fmCarrier += inc
                if fmCarrier >= 1 { fmCarrier -= 1 }
                let m = sinf(2 * .pi * fmMod) * fmIndex
                mono = sinf(2 * .pi * fmCarrier + m)
            case .pluck:
                let delay = max(sr / f - 0.5, 2)
                let out = ks.read(delay)
                let filtered = ksGain * 0.5 * (out + ksPrev)
                ksPrev = out
                var input: Float = 0
                if exciteLeft > 0 {
                    exciteLeft -= 1
                    input = excite.process(noise.next()) * (0.4 + 0.6 * velocity) * 1.6
                }
                ks.push(input + filtered)
                // DC blocker: a noise burst leaves an offset that the loop keeps.
                dcOut = out - dcIn + 0.997 * dcOut
                dcIn = out
                mono = dcOut
                if p.bodyHz > 0 { mono += body.band(dcOut) * p.bodyMix * 2 }
            case .modal:
                var s: Float = 0
                let n = min(8, p.partials.count)
                for k in 0..<n {
                    let lvl = scratch[Voice.modalLevel + k]
                    if lvl < 0.00002 { continue }
                    var ph = scratch[Voice.modalPhase + k] + inc * scratch[Voice.modalInc + k]
                    if ph >= 1 { ph -= floorf(ph) }
                    scratch[Voice.modalPhase + k] = ph
                    s += sinf(2 * .pi * ph) * lvl
                    scratch[Voice.modalLevel + k] = lvl * scratch[Voice.modalCoef + k]
                }
                mono = s
            case .sample:
                guard let piano, sampleIndex >= 0 else { active = false; return }
                let smp = piano.samples[sampleIndex]
                let pos = Int(samplePos)
                if pos >= smp.frames - 1 { active = false; return }
                let frac = Float(samplePos - Double(pos))
                let l = smp.left[pos] + (smp.left[pos + 1] - smp.left[pos]) * frac
                let r = smp.right[pos] + (smp.right[pos + 1] - smp.right[pos]) * frac
                samplePos += sampleStep * Double(mul)
                let tl = sampleTone.low(l)
                sl = tl
                sr2 = tl + (r - l)  // keep the recording's stereo difference
                stereo = true
            }

            if driveAmt > 0 && !stereo {
                mono = softClip(mono * (1 + driveAmt)) / (1 + driveAmt * 0.35)
            }

            let g = a * velGain
            if stereo {
                let ol = sl * g, or = sr2 * g
                left[i] += ol
                right[i] += or
                follower = max(abs(ol), follower * 0.9995)
            } else {
                let o = mono * g
                left[i] += o * lpan * 1.414
                right[i] += o * rpan * 1.414
                follower = max(abs(o), follower * 0.9995)
            }
        }
        age += count
        if !amp.isActive || (age > Int(sr * 0.08) && follower < 0.00008) {
            active = false
        }
    }
}
