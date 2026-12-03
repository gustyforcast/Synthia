import Foundation
@testable import SynthiaCore

/// Renders an engine offline into one long buffer.
final class Offline {
    let engine: SynthEngine
    var left: [Float] = []
    var right: [Float] = []

    init(sampleRate: Float = 32000, piano: Bool = true) {
        engine = SynthEngine(sampleRate: sampleRate, maxFrames: 512)
        if piano { engine.send(.piano(Offline.fakePiano(sampleRate: sampleRate))) }
    }

    /// Renders `seconds` and returns the range it wrote.
    @discardableResult
    func run(_ seconds: Float) -> Range<Int> {
        let frames = Int(seconds * engine.sampleRate)
        let start = left.count
        var l = [Float](repeating: 0, count: 256)
        var r = [Float](repeating: 0, count: 256)
        var done = 0
        while done < frames {
            let n = min(256, frames - done)
            l.withUnsafeMutableBufferPointer { lp in
                r.withUnsafeMutableBufferPointer { rp in
                    engine.render(frames: n, left: lp.baseAddress!, right: rp.baseAddress!)
                }
            }
            left.append(contentsOf: l[0..<n])
            right.append(contentsOf: r[0..<n])
            done += n
        }
        return start..<left.count
    }

    func mono(_ range: Range<Int>) -> [Float] {
        range.map { (left[$0] + right[$0]) * 0.5 }
    }

    /// A stand-in piano: decaying sines at the real recording roots (C, E, G♯),
    /// three dynamics, brighter when louder.
    static func fakePiano(sampleRate sr: Float) -> PianoBank {
        let bank = PianoBank()
        for octave in 1...7 {
            for pc in [0, 4, 8] {
                let root = 12 * (octave + 1) + pc
                for layer in 0..<3 {
                    let f = Music.frequency(Float(root))
                    let n = Int(sr * 3)
                    var l = [Float](repeating: 0, count: n)
                    for i in 0..<n {
                        let t = Float(i) / sr
                        let env = expf(-t * 1.5)
                        var s = sinf(2 * .pi * f * t)
                        if 2 * f < sr / 2 { s += Float(layer) * 0.25 * sinf(2 * .pi * 2 * f * t) }
                        l[i] = s * env * 0.4
                    }
                    bank.add(root: root, layer: layer, left: l, right: l, sampleRate: sr)
                }
            }
        }
        return bank
    }
}

func peak(_ x: [Float]) -> Float { x.reduce(0) { max($0, abs($1)) } }

func rms(_ x: [Float]) -> Float {
    guard !x.isEmpty else { return 0 }
    return sqrtf(x.reduce(0) { $0 + $1 * $1 } / Float(x.count))
}

/// A brightness measure: how much energy is in the sample-to-sample change.
func brightness(_ x: [Float]) -> Float {
    guard x.count > 1 else { return 0 }
    var d: [Float] = []
    d.reserveCapacity(x.count)
    for i in 1..<x.count { d.append(x[i] - x[i - 1]) }
    return rms(d) / max(rms(x), 1e-9)
}

/// Fundamental frequency by normalised autocorrelation with parabolic refinement.
func pitch(_ x: [Float], sampleRate: Float, minHz: Float = 40, maxHz: Float = 2000) -> Float {
    let minLag = Int(sampleRate / maxHz)
    let maxLag = Int(sampleRate / minHz)
    let n = x.count - maxLag - 1
    guard n > 0 else { return 0 }
    var corr = [Float](repeating: 0, count: maxLag + 2)
    for lag in minLag...maxLag + 1 {
        var s: Float = 0, e1: Float = 0, e2: Float = 0
        for i in 0..<n {
            s += x[i] * x[i + lag]
            e1 += x[i] * x[i]
            e2 += x[i + lag] * x[i + lag]
        }
        corr[lag] = s / max(sqrtf(e1 * e2), 1e-12)
    }
    // The first peak that comes close to the best one (avoids octave errors).
    let best = corr[minLag...maxLag].max() ?? 0
    var lag = minLag
    for l in (minLag + 1)...maxLag where corr[l] > corr[l - 1] && corr[l] >= corr[l + 1] && corr[l] > best * 0.9 {
        lag = l
        break
    }
    let a = corr[lag - 1], b = corr[lag], c = corr[lag + 1]
    let denom = a - 2 * b + c
    let shift = denom == 0 ? 0 : 0.5 * (a - c) / denom
    return sampleRate / (Float(lag) + shift)
}

func cents(_ measured: Float, _ expected: Float) -> Float { 1200 * log2f(measured / expected) }

/// Four cascaded one-pole lowpasses, run forwards and backwards so there is
/// no phase shift.
func lowpass(_ x: [Float], cutoff: Float, sampleRate: Float) -> [Float] {
    let a = expf(-2 * .pi * cutoff / sampleRate)
    var y = x
    for _ in 0..<4 {
        var s: Float = 0
        for i in 0..<y.count { s = y[i] + a * (s - y[i]); y[i] = s }
        s = 0
        for i in stride(from: y.count - 1, through: 0, by: -1) { s = y[i] + a * (s - y[i]); y[i] = s }
    }
    return y
}

/// Frequency from the spacing of upward zero crossings (interpolated). Works
/// on a signal that is close to a single sine, such as a lowpassed note.
func zeroCrossingPitch(_ x: [Float], sampleRate: Float) -> Float {
    var first: Float = -1, last: Float = -1
    var count = 0
    for i in 1..<x.count where x[i - 1] < 0 && x[i] >= 0 {
        let t = Float(i - 1) + x[i - 1] / (x[i - 1] - x[i])
        if first < 0 { first = t }
        last = t
        count += 1
    }
    guard count > 2 else { return 0 }
    return sampleRate * Float(count - 1) / (last - first)
}
