import Foundation

/// The shared clock. It counts ticks at 12 per beat, so 1/16 notes are 3
/// ticks, 1/8 triplets 4, 1/8 notes 6 and 1/4 notes 12. The arpeggiator and
/// the beat both read the same tick counter, so they can never drift apart.
struct Clock {
    static let ticksPerBeat = 12
    var bpm: Float = 110
    var samplesPerTick: Double = 0
    var untilNextTick: Double = 0
    var tick: Int = 0
    var running = false

    mutating func set(bpm: Float, sampleRate: Float) {
        self.bpm = clamp(bpm, 40, 240)
        samplesPerTick = Double(sampleRate) * 60 / Double(self.bpm) / Double(Clock.ticksPerBeat)
    }

    mutating func start() {
        if !running { running = true; tick = 0; untilNextTick = 0 }
    }

    mutating func stop() { running = false }
}

public enum ArpMode: Int, Sendable, CaseIterable, Codable {
    case up, down, upDown, asPlayed
    public var title: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .upDown: "Up-down"
        case .asPlayed: "As played"
        }
    }
}

public enum ArpRate: Int, Sendable, CaseIterable, Codable {
    case quarter, eighth, eighthTriplet, sixteenth
    var ticks: Int {
        switch self {
        case .quarter: 12
        case .eighth: 6
        case .eighthTriplet: 4
        case .sixteenth: 3
        }
    }
    public var title: String {
        switch self {
        case .quarter: "1/4"
        case .eighth: "1/8"
        case .eighthTriplet: "1/8T"
        case .sixteenth: "1/16"
        }
    }
}

/// Arpeggiator. Keeps the notes being held (in the order played) and steps
/// through them on clock ticks.
struct Arpeggiator {
    var enabled = false
    var mode: ArpMode = .up
    var rate: ArpRate = .eighth
    var octaves = 1
    var gate: Float = 0.55

    // Fixed storage, no allocation.
    var held = [Int](repeating: 0, count: 32)
    var heldCount = 0
    var sorted = [Int](repeating: 0, count: 32)
    var step = 0
    var direction = 1
    var sounding = -1
    var offAt = -1

    mutating func add(_ note: Int) {
        for i in 0..<heldCount where held[i] == note { return }
        if heldCount < held.count { held[heldCount] = note; heldCount += 1 }
    }

    mutating func remove(_ note: Int) {
        var j = 0
        for i in 0..<heldCount where held[i] != note { held[j] = held[i]; j += 1 }
        heldCount = j
    }

    mutating func clear() { heldCount = 0; step = 0 }

    /// The sequence length including extra octaves.
    var length: Int { heldCount * max(1, octaves) }

    /// The note at a position in the pattern.
    mutating func noteAt(_ index: Int) -> Int {
        let n = heldCount
        for i in 0..<n { sorted[i] = held[i] }
        if mode != .asPlayed {
            // insertion sort on a tiny array
            if n > 1 {
                for i in 1..<n {
                    let v = sorted[i]
                    var k = i - 1
                    while k >= 0 && sorted[k] > v { sorted[k + 1] = sorted[k]; k -= 1 }
                    sorted[k + 1] = v
                }
            }
        }
        let octave = index / n
        return sorted[index % n] + 12 * octave
    }

    /// Advances one step and returns the note to play, or nil with nothing held.
    mutating func next() -> Int? {
        let len = length
        guard len > 0 else { return nil }
        var index: Int
        switch mode {
        case .up, .asPlayed:
            index = step % len
            step = (step + 1) % len
        case .down:
            index = len - 1 - (step % len)
            step = (step + 1) % len
        case .upDown:
            if len == 1 { index = 0; break }
            let cycle = 2 * len - 2
            let s = step % cycle
            index = s < len ? s : cycle - s
            step = (step + 1) % cycle
        }
        return noteAt(index)
    }
}

public enum Groove: Int, Sendable, CaseIterable, Codable {
    case boomBap, fourOnTheFloor, rock, shuffle, bossa, clapAlong, halfTime

    public var title: String {
        switch self {
        case .boomBap: "Boom Bap"
        case .fourOnTheFloor: "Four on the Floor"
        case .rock: "Rock"
        case .shuffle: "Shuffle"
        case .bossa: "Bossa"
        case .clapAlong: "Clap Along"
        case .halfTime: "Half Time"
        }
    }

    /// Swing: how late the off-beat 16ths land, as a fraction of a 16th.
    var swing: Float {
        switch self {
        case .shuffle: 0.33
        case .boomBap: 0.12
        default: 0
        }
    }

    /// Rows of (pad role, 16-step pattern). In a pattern, "x" is a full hit,
    /// "o" a softer hit, and "." a rest.
    var rows: [(Kit.Role, String)] {
        switch self {
        case .boomBap:
            [(.kick, "x.....x...x....."), (.snare, "....x.......x..."),
             (.closedHat, "x.o.x.o.x.o.x.o."), (.rim, "...........o....")]
        case .fourOnTheFloor:
            [(.kick, "x...x...x...x..."), (.clap, "....x.......x..."),
             (.closedHat, "..x...x...x...x."), (.openHat, "..o...o...o...o."), (.shaker, "oooooooooooooooo")]
        case .rock:
            [(.kick, "x.......x.x....."), (.snare, "....x.......x..."),
             (.closedHat, "x.x.x.x.x.x.x.x."), (.crash, "x...............")]
        case .shuffle:
            [(.kick, "x.....x.x......."), (.snare, "....x.......x..o"),
             (.ride, "x.ox.ox.ox.ox.ox")]
        case .bossa:
            [(.kick, "x..ox..ox..ox..o"), (.rim, "x..x..x...x..x.."),
             (.closedHat, "o.o.o.o.o.o.o.o."), (.shaker, "xoxoxoxoxoxoxoxo")]
        case .clapAlong:
            [(.kick, "x.......x......."), (.clap, "....x.......x..."),
             (.extra, "x...x...x...x...")]
        case .halfTime:
            [(.kick, "x.........x....."), (.snare, "........x......."),
             (.closedHat, "x.x.x.x.x.x.x.xo"), (.openHat, "......o.........")]
        }
    }

    /// The hits on a step as (pad, velocity), written into fixed storage.
    func hits(step: Int) -> [(Int, Float)] {
        var out: [(Int, Float)] = []
        for (role, pattern) in rows {
            let chars = Array(pattern)
            let c = chars[step % chars.count]
            if c == "x" { out.append((role.rawValue, 0.9)) }
            if c == "o" { out.append((role.rawValue, 0.5)) }
        }
        return out
    }
}

/// Precomputed beat patterns so the audio thread never builds strings or arrays.
struct GrooveTable {
    /// [groove][step] -> up to 6 hits of (pad, velocity)
    var pads: [[Int]] = []
    var vels: [[Float]] = []
    var counts: [Int] = []
    let maxHits = 6

    init() {
        for g in Groove.allCases {
            for s in 0..<16 {
                let h = g.hits(step: s)
                var p = [Int](repeating: 0, count: maxHits)
                var v = [Float](repeating: 0, count: maxHits)
                for (i, hit) in h.prefix(maxHits).enumerated() { p[i] = hit.0; v[i] = hit.1 }
                pads.append(p); vels.append(v); counts.append(min(h.count, maxHits))
            }
        }
    }

    func index(_ g: Groove, _ step: Int) -> Int { g.rawValue * 16 + step }
}
