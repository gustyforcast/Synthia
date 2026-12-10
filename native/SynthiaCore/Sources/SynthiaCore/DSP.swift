import Foundation

// Small DSP building blocks. Everything here is a value type or owns memory it
// allocated up front, so nothing allocates while audio is running.

@inline(__always) func clamp(_ x: Float, _ lo: Float, _ hi: Float) -> Float { min(max(x, lo), hi) }

/// Fast tanh-shaped soft clipper.
@inline(__always) func softClip(_ x: Float) -> Float {
    let c = clamp(x, -3, 3)
    return c * (27 + c * c) / (27 + 9 * c * c)
}

/// Converts a time in seconds into a per-sample multiplier that decays by 60 dB
/// over that time.
@inline(__always) func decayCoefficient(seconds: Float, sampleRate: Float) -> Float {
    if seconds <= 0 { return 0 }
    return powf(0.001, 1 / (seconds * sampleRate))
}

/// xorshift noise. Deterministic, allocation free.
struct Noise {
    var state: UInt32 = 0x9E37_79B9
    init(seed: UInt32 = 0x9E37_79B9) { state = seed == 0 ? 1 : seed }
    @inline(__always) mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return Float(Int32(bitPattern: state)) / Float(Int32.max)
    }
}

public enum Waveform: UInt8, Sendable, Codable { case sine, triangle, saw, square }

/// Oscillator with band-limited saw and pulse (polyBLEP).
struct Oscillator {
    var phase: Float = 0

    @inline(__always) static func blep(_ t: Float, _ dt: Float) -> Float {
        if t < dt {
            let x = t / dt
            return x + x - x * x - 1
        } else if t > 1 - dt {
            let x = (t - 1) / dt
            return x * x + x + x + 1
        }
        return 0
    }

    /// Advances by `inc` (frequency / sample rate) and returns the sample.
    @inline(__always) mutating func next(_ wave: Waveform, inc: Float, width: Float = 0.5) -> Float {
        let dt = min(inc, 0.5)
        let t = phase
        var out: Float
        switch wave {
        case .sine:
            out = sinf(2 * .pi * t)
        case .triangle:
            out = 4 * abs(t - 0.5) - 1
        case .saw:
            out = 2 * t - 1 - Oscillator.blep(t, dt)
        case .square:
            out = t < width ? 1 : -1
            out += Oscillator.blep(t, dt)
            var t2 = t - width
            if t2 < 0 { t2 += 1 }
            out -= Oscillator.blep(t2, dt)
        }
        phase += inc
        if phase >= 1 { phase -= floorf(phase) }
        return out
    }
}

/// Zero-delay-feedback state variable filter (trapezoidal integration).
struct SVF {
    var ic1: Float = 0, ic2: Float = 0
    var a1: Float = 1, a2: Float = 0, a3: Float = 0, k: Float = 1

    /// `q` from 0.5 (gentle) to about 20 (screaming).
    @inline(__always) mutating func set(cutoff: Float, q: Float, sampleRate: Float) {
        let fc = clamp(cutoff, 10, sampleRate * 0.45)
        let g = tanf(.pi * fc / sampleRate)
        k = 1 / max(q, 0.3)
        a1 = 1 / (1 + g * (g + k))
        a2 = g * a1
        a3 = g * a2
    }

    /// Returns (low, band, high).
    @inline(__always) mutating func process(_ v0: Float) -> (Float, Float, Float) {
        let v3 = v0 - ic2
        let v1 = a1 * ic1 + a2 * v3
        let v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        return (v2, v1, v0 - k * v1 - v2)
    }

    @inline(__always) mutating func low(_ x: Float) -> Float { process(x).0 }
    @inline(__always) mutating func band(_ x: Float) -> Float { process(x).1 }
    @inline(__always) mutating func high(_ x: Float) -> Float { process(x).2 }

    mutating func reset() { ic1 = 0; ic2 = 0 }
}

/// One-pole smoother / lowpass.
struct OnePole {
    var y: Float = 0
    var a: Float = 0
    mutating func set(cutoff: Float, sampleRate: Float) {
        a = expf(-2 * .pi * cutoff / sampleRate)
    }
    @inline(__always) mutating func process(_ x: Float) -> Float {
        y = x + a * (y - x)
        return y
    }
}

/// ADSR envelope with exponential-feeling segments and a click-free release.
struct Envelope {
    enum Stage: UInt8 { case idle, attack, decay, sustain, release }
    var stage: Stage = .idle
    var level: Float = 0
    var attackInc: Float = 1
    var decayCoef: Float = 0.999
    var sustain: Float = 1
    var releaseCoef: Float = 0.999

    mutating func configure(attack: Float, decay: Float, sustain: Float, release: Float, sampleRate: Float) {
        attackInc = 1 / max(attack * sampleRate, 1)
        decayCoef = decayCoefficient(seconds: max(decay, 0.001), sampleRate: sampleRate)
        self.sustain = sustain
        releaseCoef = decayCoefficient(seconds: max(release, 0.004), sampleRate: sampleRate)
    }

    mutating func gateOn() { stage = .attack }
    mutating func gateOff() { if stage != .idle { stage = .release } }

    var isActive: Bool { stage != .idle }

    @inline(__always) mutating func next() -> Float {
        switch stage {
        case .idle:
            return 0
        case .attack:
            level += attackInc
            if level >= 1 { level = 1; stage = .decay }
        case .decay:
            level = sustain + (level - sustain) * decayCoef
            if abs(level - sustain) < 0.0005 {
                level = sustain
                stage = sustain <= 0.0005 ? .idle : .sustain
            }
        case .sustain:
            level = sustain
        case .release:
            level *= releaseCoef
            if level < 0.00005 { level = 0; stage = .idle }
        }
        return level
    }
}

/// A fixed-size circular delay buffer that owns its memory.
struct DelayBuffer {
    let buffer: UnsafeMutablePointer<Float>
    let size: Int
    var write = 0

    init(size: Int) {
        self.size = size
        buffer = .allocate(capacity: size)
        buffer.initialize(repeating: 0, count: size)
    }

    func free() { buffer.deallocate() }

    func clear() { buffer.update(repeating: 0, count: size) }

    @inline(__always) mutating func push(_ x: Float) {
        buffer[write] = x
        write += 1
        if write == size { write = 0 }
    }

    /// Reads `delay` samples back (fractional, linear interpolation).
    @inline(__always) func read(_ delay: Float) -> Float {
        let d = clamp(delay, 1, Float(size - 2))
        let i = Int(d)
        let frac = d - Float(i)
        var a = write - i
        if a < 0 { a += size }
        var b = a - 1
        if b < 0 { b += size }
        return buffer[a] + (buffer[b] - buffer[a]) * frac
    }
}
