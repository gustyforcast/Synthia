import Foundation

/// Note and pitch helpers. MIDI note 60 is C4.
public enum Music {
    public static func frequency(_ note: Float) -> Float {
        440 * powf(2, (note - 69) / 12)
    }

    static let sharpNames = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    static let spokenNames = ["C", "C sharp", "D", "D sharp", "E", "F", "F sharp", "G", "G sharp", "A", "A sharp", "B"]

    /// "C4", "F♯3"
    public static func name(_ note: Int) -> String {
        sharpNames[((note % 12) + 12) % 12] + String(note / 12 - 1)
    }

    /// "C sharp 4", for VoiceOver.
    public static func spokenName(_ note: Int) -> String {
        spokenNames[((note % 12) + 12) % 12] + " " + String(note / 12 - 1)
    }
}

/// A scale as semitone offsets from its root, used by Bash mode to bend any
/// note onto notes that sound good together.
public struct Scale: Sendable, Equatable {
    public let steps: [Int]
    public let root: Int

    public init(steps: [Int], root: Int = 0) {
        self.steps = steps
        self.root = root
    }

    public static let majorPentatonic = Scale(steps: [0, 2, 4, 7, 9])

    /// The nearest scale note to `note`, rounding down on ties so a run of
    /// keys walks the scale evenly.
    public func quantize(_ note: Int) -> Int {
        let rel = note - root
        let octave = Int((Double(rel) / 12).rounded(.down))
        let pc = rel - octave * 12
        var best = steps[0]
        var bestDist = Int.max
        for s in steps + [steps[0] + 12] {
            let d = abs(pc - s)
            if d < bestDist { bestDist = d; best = s }
        }
        return root + octave * 12 + best
    }

    /// The `index`-th note of the scale counting up from `base`.
    public func note(index: Int, from base: Int) -> Int {
        let octave = index / steps.count
        return base + octave * 12 + steps[index % steps.count]
    }
}
