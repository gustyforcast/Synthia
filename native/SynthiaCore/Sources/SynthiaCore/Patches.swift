import Foundation

/// The sound library. Recipes are original to this app.
public enum Patches {
    /// The 18 sounds shown in the browser, in style order.
    public static let library: [Patch] = keys + classic + funk + dnb + techno + odd

    /// Bash mode's gentle set.
    public static let bash: [Patch] = [musicBox, marimba, bells, toyPiano, kalimba, softPad]

    public static func byID(_ id: String) -> Patch? {
        (library + bash).first { $0.id == id }
    }

    // MARK: Keys & Strings

    static var grandPiano: Patch {
        var p = Patch(id: "grand", name: "Grand Piano", style: .keys, model: .sample)
        p.attack = 0.001; p.decay = 30; p.sustain = 1; p.release = 0.35
        p.reverb = 0.22; p.gain = 0.9; p.undampedAbove = 89; p.stereoWidth = 0
        return p
    }

    static var tinePiano: Patch {
        var p = Patch(id: "tine", name: "Tine Piano", style: .keys, model: .fm)
        p.fmRatio = 1; p.fmIndex = 2.2; p.fmIndexDecay = 0.9; p.fmIndexSustain = 0.15
        p.attack = 0.002; p.decay = 3.5; p.sustain = 0; p.release = 0.3
        p.chorus = 0.35; p.reverb = 0.2; p.gain = 0.55; p.stereoWidth = 0.6
        return p
    }

    static var harp: Patch {
        var p = Patch(id: "harp", name: "Harp", style: .keys, model: .pluck)
        p.pluckDecay = 4.5; p.pluckBrightness = 0.45; p.bodyHz = 280; p.bodyMix = 0.25
        p.muteOnRelease = false; p.release = 2.5; p.attack = 0.001; p.decay = 30; p.sustain = 1
        p.reverb = 0.35; p.gain = 0.75; p.stereoWidth = 0.7
        return p
    }

    static let keys: [Patch] = [grandPiano, tinePiano, harp]

    // MARK: Classic Synth

    static var sawLead: Patch {
        var p = Patch(id: "sawlead", name: "Saw Lead", style: .classic)
        p.wave1 = .saw; p.unison = 5; p.unisonSpread = 22
        p.cutoff = 3200; p.resonance = 1.2; p.filterEnvOctaves = 1.5; p.filterDecay = 0.4
        p.attack = 0.004; p.decay = 0.6; p.sustain = 0.8; p.release = 0.25
        p.vibratoCents = 0; p.glide = 0.04; p.delay = 0.25; p.reverb = 0.2; p.gain = 0.42; p.stereoWidth = 0.4
        return p
    }

    static var softPad: Patch {
        var p = Patch(id: "softpad", name: "Soft Pad", style: .classic)
        p.wave1 = .saw; p.unison = 4; p.unisonSpread = 14; p.wave2 = .triangle; p.osc2Level = 0.5; p.osc2Semitones = 12
        p.cutoff = 1400; p.resonance = 0.7; p.filterEnvOctaves = 0.8; p.filterAttack = 0.9; p.filterDecay = 2.5
        p.attack = 0.7; p.decay = 2; p.sustain = 0.85; p.release = 1.6
        p.chorus = 0.5; p.reverb = 0.5; p.gain = 0.32; p.stereoWidth = 0.9
        return p
    }

    static var roundBass: Patch {
        var p = Patch(id: "roundbass", name: "Round Bass", style: .classic)
        p.wave1 = .square; p.pulseWidth = 0.42; p.subLevel = 0.6
        p.cutoff = 520; p.resonance = 0.9; p.filterEnvOctaves = 1.6; p.filterDecay = 0.22; p.keyTrack = 0.3
        p.attack = 0.002; p.decay = 0.8; p.sustain = 0.7; p.release = 0.12
        p.mono = true; p.glide = 0.03; p.reverb = 0.05; p.gain = 0.6; p.stereoWidth = 0
        return p
    }

    static let classic: [Patch] = [sawLead, softPad, roundBass]

    // MARK: Funk

    static var clav: Patch {
        var p = Patch(id: "clav", name: "Clav", style: .funk, model: .pluck)
        p.pluckDecay = 1.8; p.pluckBrightness = 1.0; p.bodyHz = 1400; p.bodyMix = 0.45
        p.muteOnRelease = true; p.release = 0.015; p.decay = 30; p.sustain = 1
        p.drive = 0.15; p.reverb = 0.08; p.gain = 0.7; p.stereoWidth = 0.3
        return p
    }

    static var organ: Patch {
        var p = Patch(id: "organ", name: "Organ", style: .funk, model: .modal)
        // Drawbar-style: sustained harmonics at organ footages.
        p.partials = [Partial(0.5, 0.55, 0), Partial(1, 0.8, 0), Partial(2, 0.55, 0), Partial(3, 0.35, 0),
                      Partial(4, 0.25, 0), Partial(6, 0.12, 0), Partial(8, 0.1, 0)]
        p.attack = 0.006; p.decay = 1; p.sustain = 1; p.release = 0.04
        p.vibratoCents = 6; p.chorus = 0.6; p.drive = 0.2; p.reverb = 0.15; p.gain = 0.3; p.stereoWidth = 0.4
        return p
    }

    static var slapBass: Patch {
        var p = Patch(id: "slapbass", name: "Slap Bass", style: .funk, model: .pluck)
        p.pluckDecay = 2.6; p.pluckBrightness = 0.85; p.bodyHz = 900; p.bodyMix = 0.35
        p.muteOnRelease = true; p.release = 0.06; p.decay = 30; p.sustain = 1
        p.drive = 0.2; p.mono = true; p.reverb = 0.04; p.gain = 0.9; p.stereoWidth = 0
        return p
    }

    static let funk: [Patch] = [clav, organ, slapBass]

    // MARK: Drum & Bass

    static var growlBass: Patch {
        var p = Patch(id: "growl", name: "Growl Bass", style: .dnb)
        p.wave1 = .saw; p.wave2 = .saw; p.osc2Level = 0.9; p.osc2Detune = 18; p.subLevel = 0.4
        p.cutoff = 700; p.resonance = 1.6; p.filterEnvOctaves = 0.6; p.keyTrack = 0.2
        p.wobbleRate = 0.35; p.wobbleOctaves = 0.8
        p.attack = 0.003; p.decay = 1; p.sustain = 1; p.release = 0.15
        p.drive = 0.35; p.mono = true; p.glide = 0.05; p.reverb = 0.05; p.gain = 0.5; p.stereoWidth = 0.1
        return p
    }

    static var wobble: Patch {
        var p = Patch(id: "wobble", name: "Wobble", style: .dnb)
        p.wave1 = .saw; p.unison = 3; p.unisonSpread = 10; p.subLevel = 0.5
        p.cutoff = 380; p.resonance = 3; p.keyTrack = 0.2
        p.wobbleRate = 3; p.wobbleOctaves = 3.2
        p.attack = 0.003; p.decay = 1; p.sustain = 1; p.release = 0.12
        p.drive = 0.4; p.mono = true; p.reverb = 0.05; p.gain = 0.5; p.stereoWidth = 0.2
        return p
    }

    static var airChoir: Patch {
        var p = Patch(id: "choir", name: "Air Choir", style: .dnb)
        p.wave1 = .saw; p.unison = 5; p.unisonSpread = 16; p.noiseLevel = 0.06
        p.filterMode = .bandpass; p.cutoff = 900; p.resonance = 1.8; p.keyTrack = 0.6; p.velocityToCutoff = 0.4
        p.attack = 0.5; p.decay = 2; p.sustain = 0.9; p.release = 1.4
        p.vibratoCents = 9; p.chorus = 0.6; p.reverb = 0.6; p.gain = 0.45; p.stereoWidth = 1
        return p
    }

    static let dnb: [Patch] = [growlBass, wobble, airChoir]

    // MARK: Techno

    static var acidBass: Patch {
        var p = Patch(id: "acid", name: "Acid Bass", style: .techno)
        p.wave1 = .saw
        p.cutoff = 420; p.resonance = 7; p.filterEnvOctaves = 3.2; p.filterDecay = 0.18; p.keyTrack = 0.4; p.velocityToCutoff = 1.5
        p.attack = 0.001; p.decay = 0.4; p.sustain = 0.6; p.release = 0.06
        p.drive = 0.35; p.mono = true; p.glide = 0.06; p.delay = 0.15; p.reverb = 0.05; p.gain = 0.5; p.stereoWidth = 0
        return p
    }

    static var chordStab: Patch {
        var p = Patch(id: "stab", name: "Chord Stab", style: .techno)
        p.wave1 = .saw; p.unison = 2; p.unisonSpread = 9; p.wave2 = .square; p.osc2Level = 0.4
        p.cutoff = 1100; p.resonance = 1.5; p.filterEnvOctaves = 2.4; p.filterDecay = 0.12
        p.attack = 0.001; p.decay = 0.28; p.sustain = 0; p.release = 0.18
        p.delay = 0.45; p.reverb = 0.4; p.gain = 0.35; p.stereoWidth = 0.6
        return p
    }

    static var raveLead: Patch {
        var p = Patch(id: "rave", name: "Rave Lead", style: .techno)
        p.wave1 = .saw; p.unison = 5; p.unisonSpread = 35; p.wave2 = .square; p.osc2Level = 0.5; p.osc2Semitones = -12; p.pulseWidth = 0.3
        p.pitchEnvSemitones = -7; p.pitchEnvTime = 0.12
        p.cutoff = 2600; p.resonance = 0.9; p.filterEnvOctaves = 0.8
        p.attack = 0.01; p.decay = 1; p.sustain = 0.9; p.release = 0.35
        p.chorus = 0.5; p.mono = true; p.glide = 0.08; p.reverb = 0.2; p.gain = 0.36; p.stereoWidth = 0.8
        return p
    }

    static let techno: [Patch] = [acidBass, chordStab, raveLead]

    // MARK: Odd

    static var reversePiano: Patch {
        var p = grandPiano
        p.id = "reverse"; p.name = "Reverse Piano"; p.style = .odd
        p.swell = true; p.attack = 0.9; p.release = 0.6; p.reverb = 0.5; p.delay = 0.2; p.undampedAbove = 128
        return p
    }

    static var glassBowl: Patch {
        var p = Patch(id: "bowl", name: "Glass Bowl", style: .odd, model: .modal)
        p.partials = [Partial(1, 1, 9), Partial(2.71, 0.5, 6), Partial(5.15, 0.3, 4), Partial(8.21, 0.15, 2.5), Partial(11.9, 0.08, 1.5)]
        p.attack = 0.004; p.decay = 30; p.sustain = 1; p.release = 3
        p.vibratoCents = 3; p.reverb = 0.45; p.gain = 0.5; p.stereoWidth = 0.6
        return p
    }

    static var bitCrusher: Patch {
        var p = Patch(id: "crush", name: "Bit Crusher", style: .odd)
        p.wave1 = .square; p.pulseWidth = 0.25; p.wave2 = .square; p.osc2Level = 0.5; p.osc2Semitones = 7
        p.crush = 0.35; p.cutoff = 6000; p.resonance = 0.7
        p.pitchEnvSemitones = 12; p.pitchEnvTime = 0.03
        p.attack = 0.001; p.decay = 0.3; p.sustain = 0.5; p.release = 0.1
        p.delay = 0.3; p.reverb = 0.1; p.gain = 0.3; p.stereoWidth = 0.3
        return p
    }

    static let odd: [Patch] = [reversePiano, glassBowl, bitCrusher]

    // MARK: Bash

    static var musicBox: Patch {
        var p = Patch(id: "musicbox", name: "Music Box", style: .bash, model: .modal)
        p.partials = [Partial(1, 1, 2.2), Partial(5.4, 0.25, 0.6), Partial(8.9, 0.1, 0.3)]
        p.attack = 0.002; p.decay = 30; p.sustain = 1; p.release = 1.5; p.reverb = 0.35; p.gain = 0.5
        return p
    }

    static var marimba: Patch {
        var p = Patch(id: "marimba", name: "Marimba", style: .bash, model: .modal)
        p.partials = [Partial(1, 1, 1.1), Partial(3.93, 0.3, 0.35), Partial(9.2, 0.08, 0.12)]
        p.attack = 0.002; p.decay = 30; p.sustain = 1; p.release = 0.8; p.reverb = 0.25; p.gain = 0.6
        return p
    }

    static var bells: Patch {
        var p = Patch(id: "bells", name: "Bells", style: .bash, model: .fm)
        p.fmRatio = 3.5; p.fmIndex = 1.6; p.fmIndexDecay = 1.5; p.fmIndexSustain = 0.1
        p.attack = 0.002; p.decay = 3; p.sustain = 0; p.release = 1.2; p.reverb = 0.4; p.gain = 0.4
        return p
    }

    static var toyPiano: Patch {
        var p = Patch(id: "toypiano", name: "Toy Piano", style: .bash, model: .modal)
        p.partials = [Partial(1, 1, 1.4), Partial(2.42, 0.35, 0.5), Partial(4.66, 0.2, 0.25), Partial(7.1, 0.08, 0.1)]
        p.attack = 0.002; p.decay = 30; p.sustain = 1; p.release = 0.6; p.reverb = 0.25; p.gain = 0.5
        return p
    }

    static var kalimba: Patch {
        var p = Patch(id: "kalimba", name: "Kalimba", style: .bash, model: .modal)
        p.partials = [Partial(1, 1, 1.8), Partial(5.9, 0.18, 0.2), Partial(13.4, 0.05, 0.08)]
        p.attack = 0.002; p.decay = 30; p.sustain = 1; p.release = 1.2; p.reverb = 0.3; p.gain = 0.55
        return p
    }
}
