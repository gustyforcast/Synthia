import Foundation

/// The kinds of drum this engine can synthesise.
public enum DrumKind: UInt8, Sendable, Codable {
    case kick, snare, clap, rim, closedHat, openHat, pedalHat, crash, ride, rideBell
    case tom, cowbell, shaker, tambourine, conga, bongo, timpani, triangle, woodblock
    case zap, boing, blip
}

/// One pad's sound.
public struct DrumSpec: Sendable, Equatable {
    public var name: String
    public var kind: DrumKind
    /// Base pitch in Hz for tuned drums; ignored by noise-only drums.
    public var pitch: Float
    /// Seconds to fall 60 dB.
    public var decay: Float
    /// 0 dark ... 1 bright.
    public var tone: Float
    public var level: Float

    public init(_ name: String, _ kind: DrumKind, pitch: Float = 0, decay: Float = 0.3, tone: Float = 0.5, level: Float = 0.8) {
        self.name = name; self.kind = kind; self.pitch = pitch; self.decay = decay; self.tone = tone; self.level = level
    }
}

/// A sounding drum hit.
struct DrumVoice {
    var active = false
    var pad = 0
    var spec = DrumSpec("", .kick)
    var velocity: Float = 1
    var t: Int = 0
    var phase: Float = 0
    var phase2: Float = 0
    var metal = (Float(0), Float(0), Float(0), Float(0), Float(0), Float(0))
    var ampCoef: Float = 0.999
    var amp: Float = 0
    var bodyAmp: Float = 0
    var bodyCoef: Float = 0.999
    var noiseAmp: Float = 0
    var noiseCoef: Float = 0.999
    var noise: Noise
    var hp = SVF()
    var bp = SVF()
    var pan: Float = 0
    var follower: Float = 0
    var chokeCoef: Float = 1

    init(seed: UInt32) { noise = Noise(seed: seed) }

    var isHat: Bool { spec.kind == .closedHat || spec.kind == .openHat || spec.kind == .pedalHat }

    mutating func trigger(pad: Int, spec: DrumSpec, velocity: Float, sampleRate sr: Float) {
        active = true
        self.pad = pad
        self.spec = spec
        self.velocity = velocity
        t = 0
        phase = 0
        phase2 = 0
        metal = (0, 0.13, 0.29, 0.41, 0.57, 0.71)
        follower = 1
        chokeCoef = 1
        hp.reset(); bp.reset()
        let v = velocity
        // A harder hit is brighter as well as louder.
        let bright = clamp(spec.tone * (0.6 + 0.6 * v), 0, 1.2)
        amp = 1
        ampCoef = decayCoefficient(seconds: spec.decay, sampleRate: sr)
        bodyAmp = 1
        bodyCoef = ampCoef
        noiseAmp = 1
        noiseCoef = ampCoef
        switch spec.kind {
        case .kick:
            noiseAmp = 0.35 * bright
            noiseCoef = decayCoefficient(seconds: 0.012, sampleRate: sr)
            hp.set(cutoff: 2500, q: 0.7, sampleRate: sr)
        case .snare:
            bodyCoef = decayCoefficient(seconds: spec.decay * 0.6, sampleRate: sr)
            noiseAmp = 0.5 + 0.5 * bright
            hp.set(cutoff: 900 + 2500 * bright, q: 0.7, sampleRate: sr)
            bp.set(cutoff: 3500 + 3000 * bright, q: 0.8, sampleRate: sr)
        case .clap:
            hp.set(cutoff: 700, q: 0.7, sampleRate: sr)
            bp.set(cutoff: 1100 + 900 * bright, q: 1.6, sampleRate: sr)
        case .closedHat, .openHat, .pedalHat, .crash, .ride, .tambourine, .shaker:
            let base: Float = spec.kind == .shaker ? 5000 : 6000
            hp.set(cutoff: base + 3000 * bright, q: 0.7, sampleRate: sr)
            bp.set(cutoff: 9000 + 2000 * bright, q: 0.9, sampleRate: sr)
        case .rideBell, .cowbell, .triangle:
            bp.set(cutoff: spec.pitch * 1.5, q: 2, sampleRate: sr)
        case .rim, .woodblock:
            bp.set(cutoff: spec.pitch, q: 5, sampleRate: sr)
            noiseAmp = 0.6
            noiseCoef = decayCoefficient(seconds: 0.01, sampleRate: sr)
        case .tom, .conga, .bongo, .timpani:
            noiseAmp = spec.kind == .timpani ? 0.15 : 0.3 * bright
            noiseCoef = decayCoefficient(seconds: 0.03, sampleRate: sr)
            bp.set(cutoff: spec.pitch * 3, q: 1.2, sampleRate: sr)
        case .zap, .boing, .blip:
            break
        }
        pan = 0
        switch spec.kind {
        case .closedHat, .openHat, .pedalHat: pan = -0.25
        case .ride, .rideBell: pan = 0.3
        case .tom: pan = clamp((spec.pitch - 140) / 200, -0.4, 0.4)
        case .shaker, .tambourine: pan = 0.35
        case .conga, .bongo: pan = -0.2
        default: pan = 0
        }
    }

    /// Fast fade, used when a closed hat cuts an open one.
    mutating func choke(sampleRate sr: Float) {
        chokeCoef = decayCoefficient(seconds: 0.03, sampleRate: sr)
    }

    @inline(__always) mutating func metallic(_ base: Float, invSR: Float) -> Float {
        // Six square waves at inharmonic ratios: the classic metallic source.
        let ratios: (Float, Float, Float, Float, Float, Float) = (1, 1.342, 1.729, 2.135, 2.538, 3.011)
        var s: Float = 0
        metal.0 += base * ratios.0 * invSR; if metal.0 >= 1 { metal.0 -= 1 }; s += metal.0 < 0.5 ? 1 : -1
        metal.1 += base * ratios.1 * invSR; if metal.1 >= 1 { metal.1 -= 1 }; s += metal.1 < 0.5 ? 1 : -1
        metal.2 += base * ratios.2 * invSR; if metal.2 >= 1 { metal.2 -= 1 }; s += metal.2 < 0.5 ? 1 : -1
        metal.3 += base * ratios.3 * invSR; if metal.3 >= 1 { metal.3 -= 1 }; s += metal.3 < 0.5 ? 1 : -1
        metal.4 += base * ratios.4 * invSR; if metal.4 >= 1 { metal.4 -= 1 }; s += metal.4 < 0.5 ? 1 : -1
        metal.5 += base * ratios.5 * invSR; if metal.5 >= 1 { metal.5 -= 1 }; s += metal.5 < 0.5 ? 1 : -1
        return s / 6
    }

    mutating func render(into left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>,
                         count: Int, sampleRate sr: Float) {
        guard active else { return }
        let invSR = 1 / sr
        let gain = spec.level * (0.2 + 0.8 * velocity * velocity)
        let lp = sqrtf(0.5 * (1 - pan)) * 1.414
        let rp = sqrtf(0.5 * (1 + pan)) * 1.414
        for i in 0..<count {
            let time = Float(t) * invSR
            t += 1
            var s: Float = 0
            switch spec.kind {
            case .kick:
                // Pitch sweeps down fast from about four times the base.
                let f = spec.pitch * (1 + 3 * expf(-time * 38))
                phase += f * invSR; if phase >= 1 { phase -= 1 }
                s = sinf(2 * .pi * phase) * amp + hp.high(noise.next()) * noiseAmp
                amp *= ampCoef; noiseAmp *= noiseCoef
            case .snare:
                let f = spec.pitch * (1 + 0.5 * expf(-time * 60))
                phase += f * invSR; if phase >= 1 { phase -= 1 }
                phase2 += f * 1.6 * invSR; if phase2 >= 1 { phase2 -= 1 }
                let bodyS = (sinf(2 * .pi * phase) + 0.5 * sinf(2 * .pi * phase2)) * bodyAmp * 0.6
                let n = noise.next()
                s = bodyS + (hp.high(n) * 0.6 + bp.band(n) * 0.6) * noiseAmp * amp
                bodyAmp *= bodyCoef; amp *= ampCoef
            case .clap:
                // Three quick bursts, then a short tail.
                let burst: Float
                if time < 0.03 {
                    let local = time.truncatingRemainder(dividingBy: 0.01)
                    burst = expf(-local * 300)
                } else {
                    burst = expf(-(time - 0.03) / max(spec.decay * 0.25, 0.01))
                }
                s = bp.band(hp.high(noise.next())) * burst * 2.2
                if time > 0.03 + spec.decay * 2 { amp = 0 }
            case .closedHat, .openHat, .pedalHat:
                let n = noise.next() * 0.6 + metallic(spec.pitch > 0 ? spec.pitch : 420, invSR: invSR) * 0.5
                s = hp.high(n) * amp
                amp *= ampCoef
            case .crash, .ride:
                let n = noise.next() * (spec.kind == .crash ? 0.7 : 0.35) + metallic(spec.pitch > 0 ? spec.pitch : 380, invSR: invSR) * 0.6
                s = (hp.high(n) + bp.band(n) * 0.3) * amp
                amp *= ampCoef
            case .rideBell, .cowbell, .triangle:
                let base = spec.pitch
                phase += base * invSR; if phase >= 1 { phase -= 1 }
                phase2 += base * (spec.kind == .triangle ? 2.76 : 1.48) * invSR; if phase2 >= 1 { phase2 -= 1 }
                if spec.kind == .cowbell {
                    let a: Float = phase < 0.5 ? 1 : -1
                    let b: Float = phase2 < 0.5 ? 1 : -1
                    s = bp.band((a + b) * 0.5) * 2 * amp
                } else {
                    s = (sinf(2 * .pi * phase) + 0.6 * sinf(2 * .pi * phase2)) * 0.6 * amp
                    if spec.kind == .rideBell { s += metallic(base * 0.7, invSR: invSR) * 0.15 * amp }
                }
                amp *= ampCoef
            case .rim, .woodblock:
                phase += spec.pitch * invSR; if phase >= 1 { phase -= 1 }
                s = sinf(2 * .pi * phase) * amp + bp.band(noise.next()) * noiseAmp * 2
                amp *= ampCoef; noiseAmp *= noiseCoef
            case .tom, .conga, .bongo, .timpani:
                let sweep: Float = spec.kind == .timpani ? 0.05 : 0.35
                let f = spec.pitch * (1 + sweep * expf(-time * 25))
                phase += f * invSR; if phase >= 1 { phase -= 1 }
                // Drumhead overtone at about 1.59 times the fundamental.
                phase2 += f * 1.593 * invSR; if phase2 >= 1 { phase2 -= 1 }
                s = (sinf(2 * .pi * phase) + 0.25 * velocity * sinf(2 * .pi * phase2)) * amp
                s += bp.band(noise.next()) * noiseAmp
                amp *= ampCoef; noiseAmp *= noiseCoef
            case .shaker, .tambourine:
                let env = time < 0.012 ? time / 0.012 : 1
                var n = hp.high(noise.next()) * env
                if spec.kind == .tambourine { n += metallic(2200, invSR: invSR) * 0.25 * env }
                s = n * amp
                amp *= ampCoef
            case .zap:
                let f = spec.pitch * expf(-time * 18) + 40
                phase += f * invSR; if phase >= 1 { phase -= 1 }
                s = (phase < 0.5 ? 1 : -1) * 0.5 * amp
                amp *= ampCoef
            case .boing:
                let f = spec.pitch * (1 + 0.3 * sinf(2 * .pi * 9 * time) * expf(-time * 4))
                phase += f * invSR; if phase >= 1 { phase -= 1 }
                s = sinf(2 * .pi * phase) * amp
                amp *= ampCoef
            case .blip:
                let f = time < 0.04 ? spec.pitch : spec.pitch * 1.5
                phase += f * invSR; if phase >= 1 { phase -= 1 }
                s = (4 * abs(phase - 0.5) - 1) * amp
                amp *= ampCoef
            }
            amp *= chokeCoef
            bodyAmp *= chokeCoef
            noiseAmp *= chokeCoef
            let o = s * gain
            left[i] += o * lp
            right[i] += o * rp
            follower = max(abs(o), follower * 0.999)
        }
        if t > Int(sr * 0.02) && follower < 0.00005 { active = false }
        if t > Int(sr * 12) { active = false }
    }
}
