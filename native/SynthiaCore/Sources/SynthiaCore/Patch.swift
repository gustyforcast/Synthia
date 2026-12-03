import Foundation

/// How a sound is made.
public enum VoiceModel: UInt8, Sendable, Codable {
    /// Oscillators into a resonant filter.
    case analog
    /// Two-operator FM.
    case fm
    /// A plucked or struck string: a delay line that loses energy each pass.
    case pluck
    /// A sum of decaying (or sustained) sine partials: bars, bowls, tines, drawbars.
    case modal
    /// The recorded piano.
    case sample
}

public enum FilterMode: UInt8, Sendable, Codable { case lowpass, bandpass }

public struct Partial: Sendable, Codable, Equatable {
    public var ratio: Float
    public var gain: Float
    /// Seconds to fall 60 dB. Zero means the partial sustains while the key is held.
    public var decay: Float
    public init(_ ratio: Float, _ gain: Float, _ decay: Float) {
        self.ratio = ratio; self.gain = gain; self.decay = decay
    }
}

public enum Style: Int, Sendable, CaseIterable, Codable {
    case keys, classic, funk, dnb, techno, odd, bash

    public var title: String {
        switch self {
        case .keys: "Keys & Strings"
        case .classic: "Classic Synth"
        case .funk: "Funk"
        case .dnb: "Drum & Bass"
        case .techno: "Techno"
        case .odd: "Odd"
        case .bash: "Bash"
        }
    }

    /// The short form shown on the display.
    public var short: String {
        switch self {
        case .keys: "KEYS"
        case .classic: "SYNTH"
        case .funk: "FUNK"
        case .dnb: "DNB"
        case .techno: "TECHNO"
        case .odd: "ODD"
        case .bash: "BASH"
        }
    }
}

/// Everything that defines one sound. Values are in musical units: seconds,
/// hertz, semitones, octaves, 0...1 levels.
public struct Patch: Sendable, Identifiable {
    public var id: String
    public var name: String
    public var style: Style
    public var model: VoiceModel = .analog

    // Oscillators (analog)
    public var wave1: Waveform = .saw
    public var wave2: Waveform = .saw
    public var osc2Semitones: Float = 0
    public var osc2Detune: Float = 7          // cents
    public var osc2Level: Float = 0
    public var subLevel: Float = 0
    public var noiseLevel: Float = 0
    public var pulseWidth: Float = 0.5
    public var unison: Int = 1                // 1...5 voices on osc 1
    public var unisonSpread: Float = 12       // cents
    public var pitchEnvSemitones: Float = 0   // start offset, falls to 0
    public var pitchEnvTime: Float = 0.08

    // Filter (analog)
    public var filterMode: FilterMode = .lowpass
    public var cutoff: Float = 4000
    public var resonance: Float = 0.8
    public var filterEnvOctaves: Float = 0
    public var filterAttack: Float = 0.001
    public var filterDecay: Float = 0.3
    public var keyTrack: Float = 0.5          // 0...1
    public var velocityToCutoff: Float = 1    // octaves at full velocity

    // Amp envelope (all models)
    public var attack: Float = 0.003
    public var decay: Float = 0.5
    public var sustain: Float = 1
    public var release: Float = 0.25

    // FM
    public var fmRatio: Float = 1
    public var fmIndex: Float = 1
    public var fmIndexDecay: Float = 0.6
    public var fmIndexSustain: Float = 0.2    // fraction of index kept

    // Pluck
    public var pluckDecay: Float = 2          // seconds for low notes
    public var pluckBrightness: Float = 0.7
    public var bodyHz: Float = 0              // 0 = no body resonance
    public var bodyMix: Float = 0.3
    public var muteOnRelease = true

    // Modal
    public var partials: [Partial] = []

    // Modulation
    public var wobbleRate: Float = 0          // Hz
    public var wobbleOctaves: Float = 0
    public var vibratoCents: Float = 0        // mod wheel adds more

    // Character
    public var drive: Float = 0               // 0...1
    public var crush: Float = 0               // 0...1 sample-and-hold
    public var stereoWidth: Float = 0.3
    public var chorus: Float = 0
    public var reverb: Float = 0.2
    public var delay: Float = 0
    public var gain: Float = 0.5

    // Playing
    public var mono = false
    public var glide: Float = 0
    /// For the recorded piano: notes above this have no damper and ring on.
    public var undampedAbove: Int = 128
    /// Reverse-style swell for the sample model.
    public var swell = false

    public init(id: String, name: String, style: Style, model: VoiceModel = .analog) {
        self.id = id; self.name = name; self.style = style; self.model = model
    }
}

/// The four on-screen macros and eight extra controls reachable from MIDI.
public enum Control: Int, Sendable, CaseIterable, Codable {
    case tone, bite, space, echo
    case attack, release, sweep, wobbleRate, wobbleDepth, grit, width, volume

    public var title: String {
        switch self {
        case .tone: "Tone"
        case .bite: "Bite"
        case .space: "Space"
        case .echo: "Echo"
        case .attack: "Attack"
        case .release: "Release"
        case .sweep: "Sweep"
        case .wobbleRate: "Wobble rate"
        case .wobbleDepth: "Wobble"
        case .grit: "Grit"
        case .width: "Width"
        case .volume: "Volume"
        }
    }

    /// Where each control rests: 0.5 means "as the patch was designed".
    public var neutral: Float {
        switch self {
        case .volume: 0.8
        default: 0.5
        }
    }
}
