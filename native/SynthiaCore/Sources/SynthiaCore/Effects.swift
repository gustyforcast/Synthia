import Foundation

/// Stereo reverb in the Schroeder–Moorer style: parallel damped combs into
/// series allpasses, with the right channel's delays slightly longer for width.
struct Reverb {
    struct Comb {
        var line: DelayBuffer
        var store: Float = 0
        @inline(__always) mutating func process(_ x: Float, feedback: Float, damp: Float) -> Float {
            let y = line.read(Float(line.size - 2))
            store = y * (1 - damp) + store * damp
            line.push(x + store * feedback)
            return y
        }
    }
    struct Allpass {
        var line: DelayBuffer
        @inline(__always) mutating func process(_ x: Float) -> Float {
            let b = line.read(Float(line.size - 2))
            line.push(x + b * 0.5)
            return b - x
        }
    }

    var combsL: [Comb] = []
    var combsR: [Comb] = []
    var allL: [Allpass] = []
    var allR: [Allpass] = []
    var feedback: Float = 0.84
    var damp: Float = 0.3
    var preHP = SVF()

    init(sampleRate: Float) {
        let scale = sampleRate / 44100
        let combTimes: [Float] = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
        let apTimes: [Float] = [556, 441, 341, 225]
        for t in combTimes {
            combsL.append(Comb(line: DelayBuffer(size: Int(t * scale) + 2)))
            combsR.append(Comb(line: DelayBuffer(size: Int((t + 23) * scale) + 2)))
        }
        for t in apTimes {
            allL.append(Allpass(line: DelayBuffer(size: Int(t * scale) + 2)))
            allR.append(Allpass(line: DelayBuffer(size: Int((t + 23) * scale) + 2)))
        }
        preHP.set(cutoff: 180, q: 0.7, sampleRate: sampleRate)
    }

    func free() {
        for c in combsL { c.line.free() }
        for c in combsR { c.line.free() }
        for a in allL { a.line.free() }
        for a in allR { a.line.free() }
    }

    func clear() {
        for c in combsL { c.line.clear() }
        for c in combsR { c.line.clear() }
        for a in allL { a.line.clear() }
        for a in allR { a.line.clear() }
    }

    /// `size` 0...1 sets the tail length.
    mutating func set(size: Float) {
        feedback = 0.7 + 0.28 * clamp(size, 0, 1)
    }

    @inline(__always) mutating func process(_ input: Float) -> (Float, Float) {
        let x = preHP.high(input) * 0.015
        var l: Float = 0, r: Float = 0
        for i in 0..<combsL.count {
            l += combsL[i].process(x, feedback: feedback, damp: damp)
            r += combsR[i].process(x, feedback: feedback, damp: damp)
        }
        for i in 0..<allL.count {
            l = allL[i].process(l)
            r = allR[i].process(r)
        }
        return (l, r)
    }
}

/// Tempo-synced ping-pong delay. The feedback path is darkened so repeats
/// fade naturally.
struct PingPongDelay {
    var left: DelayBuffer
    var right: DelayBuffer
    var time: Float = 0
    var targetTime: Float = 0
    var feedback: Float = 0.4
    var toneL = OnePole()
    var toneR = OnePole()

    init(sampleRate: Float) {
        left = DelayBuffer(size: Int(sampleRate * 2.1))
        right = DelayBuffer(size: Int(sampleRate * 2.1))
        toneL.set(cutoff: 3500, sampleRate: sampleRate)
        toneR.set(cutoff: 3500, sampleRate: sampleRate)
        time = sampleRate * 0.375
        targetTime = time
    }

    func free() { left.free(); right.free() }
    func clear() { left.clear(); right.clear() }

    @inline(__always) mutating func process(_ input: Float) -> (Float, Float) {
        time += (targetTime - time) * 0.0005
        let dl = left.read(time)
        let dr = right.read(time)
        left.push(input + toneR.process(dr) * feedback)
        right.push(toneL.process(dl) * feedback)
        return (dl, dr)
    }
}

/// Simple stereo chorus: two modulated taps on one short delay line.
struct Chorus {
    var line: DelayBuffer
    var lfo: Float = 0
    let rate: Float
    let sampleRate: Float

    init(sampleRate: Float) {
        self.sampleRate = sampleRate
        line = DelayBuffer(size: Int(sampleRate * 0.05))
        rate = 0.6 / sampleRate
    }

    func free() { line.free() }
    func clear() { line.clear() }

    @inline(__always) mutating func process(_ x: Float) -> (Float, Float) {
        line.push(x)
        lfo += rate
        if lfo >= 1 { lfo -= 1 }
        let base = sampleRate * 0.012
        let depth = sampleRate * 0.004
        let l = line.read(base + depth * sinf(2 * .pi * lfo))
        let r = line.read(base + depth * sinf(2 * .pi * (lfo + 0.25)))
        return (l, r)
    }
}

/// Master limiter: instant attack and smooth release, so the output never
/// passes full scale.
struct Limiter {
    var gain: Float = 1
    var release: Float = 0.9998
    let ceiling: Float = 0.89

    init(sampleRate: Float) {
        release = decayCoefficient(seconds: 0.25, sampleRate: sampleRate)
    }

    @inline(__always) mutating func process(_ l: Float, _ r: Float) -> (Float, Float) {
        let peak = max(abs(l), abs(r))
        let needed: Float = peak * gain > ceiling ? ceiling / peak : 1
        if needed < gain {
            gain = needed
        } else {
            gain = 1 - (1 - gain) * release
        }
        // gain already holds the peak at the ceiling; the clamp only catches
        // floating point overshoot.
        return (clamp(l * gain, -0.99, 0.99), clamp(r * gain, -0.99, 0.99))
    }
}
