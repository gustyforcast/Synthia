import Foundation

/// A set of 16 pad sounds. Every kit keeps the same roles in the same slots
/// (1 kick, 2 snare, 3 clap, 4 rim, 5–7 hats, 8 crash, 9–12 toms, 13 ride,
/// 14 bell, 15 shaker, 16 extra) so the backing beats work on any kit.
public struct Kit: Sendable, Identifiable {
    public var id: String
    public var name: String
    public var pads: [DrumSpec]

    public enum Role: Int { case kick = 0, snare, clap, rim, closedHat, openHat, pedalHat, crash, tom1, tom2, tom3, tom4, ride, bell, shaker, extra }
}

public enum Kits {
    public static let all: [Kit] = [acoustic, orchestral, hand, eightOhEight, techno, dnb, playroom]

    public static let acoustic = Kit(id: "acoustic", name: "Acoustic", pads: [
        DrumSpec("Kick", .kick, pitch: 58, decay: 0.45, tone: 0.45, level: 1.0),
        DrumSpec("Snare", .snare, pitch: 190, decay: 0.28, tone: 0.6, level: 0.8),
        DrumSpec("Clap", .clap, decay: 0.3, tone: 0.5, level: 0.6),
        DrumSpec("Side stick", .rim, pitch: 1650, decay: 0.05, tone: 0.5, level: 0.5),
        DrumSpec("Hat", .closedHat, pitch: 410, decay: 0.07, tone: 0.55, level: 0.45),
        DrumSpec("Open hat", .openHat, pitch: 410, decay: 0.55, tone: 0.55, level: 0.4),
        DrumSpec("Pedal hat", .pedalHat, pitch: 410, decay: 0.05, tone: 0.3, level: 0.35),
        DrumSpec("Crash", .crash, pitch: 370, decay: 2.2, tone: 0.6, level: 0.42),
        DrumSpec("Tom hi", .tom, pitch: 210, decay: 0.45, tone: 0.5, level: 0.75),
        DrumSpec("Tom mid", .tom, pitch: 165, decay: 0.5, tone: 0.5, level: 0.75),
        DrumSpec("Tom lo", .tom, pitch: 128, decay: 0.6, tone: 0.5, level: 0.8),
        DrumSpec("Floor tom", .tom, pitch: 96, decay: 0.75, tone: 0.45, level: 0.85),
        DrumSpec("Ride", .ride, pitch: 430, decay: 1.6, tone: 0.45, level: 0.35),
        DrumSpec("Ride bell", .rideBell, pitch: 720, decay: 1.2, tone: 0.6, level: 0.35),
        DrumSpec("Tambourine", .tambourine, decay: 0.25, tone: 0.6, level: 0.4),
        DrumSpec("Cowbell", .cowbell, pitch: 560, decay: 0.35, tone: 0.5, level: 0.4),
    ])

    public static let orchestral = Kit(id: "orchestral", name: "Orchestral", pads: [
        DrumSpec("Bass drum", .kick, pitch: 42, decay: 1.6, tone: 0.25, level: 1.0),
        DrumSpec("Field snare", .snare, pitch: 220, decay: 0.4, tone: 0.75, level: 0.75),
        DrumSpec("Hand claps", .clap, decay: 0.45, tone: 0.4, level: 0.55),
        DrumSpec("Woodblock", .woodblock, pitch: 980, decay: 0.08, tone: 0.5, level: 0.55),
        DrumSpec("Sizzle", .closedHat, pitch: 450, decay: 0.12, tone: 0.7, level: 0.35),
        DrumSpec("Suspended", .openHat, pitch: 330, decay: 1.4, tone: 0.5, level: 0.35),
        DrumSpec("Triangle", .triangle, pitch: 1900, decay: 2.5, tone: 0.6, level: 0.3),
        DrumSpec("Cymbals", .crash, pitch: 300, decay: 3.2, tone: 0.55, level: 0.45),
        DrumSpec("Timpani G", .timpani, pitch: 98, decay: 2.2, tone: 0.4, level: 0.9),
        DrumSpec("Timpani E", .timpani, pitch: 82.4, decay: 2.4, tone: 0.4, level: 0.9),
        DrumSpec("Timpani D", .timpani, pitch: 73.4, decay: 2.6, tone: 0.4, level: 0.9),
        DrumSpec("Timpani C", .timpani, pitch: 65.4, decay: 2.8, tone: 0.4, level: 0.95),
        DrumSpec("Tam-tam", .ride, pitch: 210, decay: 4, tone: 0.35, level: 0.35),
        DrumSpec("Chime", .rideBell, pitch: 1046, decay: 2.5, tone: 0.5, level: 0.3),
        DrumSpec("Shaker", .shaker, decay: 0.18, tone: 0.5, level: 0.35),
        DrumSpec("Temple block", .woodblock, pitch: 640, decay: 0.12, tone: 0.5, level: 0.55),
    ])

    public static let hand = Kit(id: "hand", name: "Hand Percussion", pads: [
        DrumSpec("Conga low", .conga, pitch: 150, decay: 0.45, tone: 0.5, level: 0.9),
        DrumSpec("Slap", .snare, pitch: 330, decay: 0.12, tone: 0.75, level: 0.65),
        DrumSpec("Claps", .clap, decay: 0.25, tone: 0.5, level: 0.55),
        DrumSpec("Clave", .woodblock, pitch: 2400, decay: 0.07, tone: 0.5, level: 0.5),
        DrumSpec("Shaker", .shaker, decay: 0.09, tone: 0.55, level: 0.45),
        DrumSpec("Long shaker", .shaker, decay: 0.35, tone: 0.5, level: 0.4),
        DrumSpec("Guiro", .shaker, decay: 0.05, tone: 0.3, level: 0.4),
        DrumSpec("Tambourine", .tambourine, decay: 0.5, tone: 0.6, level: 0.4),
        DrumSpec("Bongo hi", .bongo, pitch: 420, decay: 0.2, tone: 0.6, level: 0.75),
        DrumSpec("Bongo lo", .bongo, pitch: 300, decay: 0.25, tone: 0.55, level: 0.75),
        DrumSpec("Conga hi", .conga, pitch: 240, decay: 0.35, tone: 0.5, level: 0.8),
        DrumSpec("Conga mid", .conga, pitch: 195, decay: 0.4, tone: 0.5, level: 0.85),
        DrumSpec("Agogo", .cowbell, pitch: 880, decay: 0.3, tone: 0.5, level: 0.35),
        DrumSpec("Bell", .triangle, pitch: 1320, decay: 1.0, tone: 0.5, level: 0.3),
        DrumSpec("Cabasa", .shaker, decay: 0.12, tone: 0.8, level: 0.35),
        DrumSpec("Cowbell", .cowbell, pitch: 610, decay: 0.3, tone: 0.5, level: 0.4),
    ])

    public static let eightOhEight = Kit(id: "808", name: "808", pads: [
        DrumSpec("Boom", .kick, pitch: 46, decay: 1.3, tone: 0.2, level: 1.0),
        DrumSpec("Snare", .snare, pitch: 180, decay: 0.22, tone: 0.5, level: 0.75),
        DrumSpec("Clap", .clap, decay: 0.35, tone: 0.55, level: 0.65),
        DrumSpec("Rim", .rim, pitch: 1700, decay: 0.04, tone: 0.5, level: 0.5),
        DrumSpec("Hat", .closedHat, pitch: 540, decay: 0.05, tone: 0.6, level: 0.45),
        DrumSpec("Open hat", .openHat, pitch: 540, decay: 0.4, tone: 0.6, level: 0.4),
        DrumSpec("Tick", .pedalHat, pitch: 540, decay: 0.03, tone: 0.8, level: 0.35),
        DrumSpec("Cymbal", .crash, pitch: 520, decay: 1.6, tone: 0.65, level: 0.38),
        DrumSpec("Tom hi", .tom, pitch: 240, decay: 0.3, tone: 0.3, level: 0.75),
        DrumSpec("Tom mid", .tom, pitch: 180, decay: 0.35, tone: 0.3, level: 0.75),
        DrumSpec("Tom lo", .tom, pitch: 130, decay: 0.4, tone: 0.3, level: 0.8),
        DrumSpec("Conga", .conga, pitch: 330, decay: 0.25, tone: 0.3, level: 0.7),
        DrumSpec("Ride", .ride, pitch: 560, decay: 1.2, tone: 0.5, level: 0.32),
        DrumSpec("Cowbell", .cowbell, pitch: 545, decay: 0.3, tone: 0.5, level: 0.4),
        DrumSpec("Maracas", .shaker, decay: 0.06, tone: 0.7, level: 0.4),
        DrumSpec("Clave", .woodblock, pitch: 2500, decay: 0.06, tone: 0.5, level: 0.45),
    ])

    public static let techno = Kit(id: "techno", name: "Techno", pads: [
        DrumSpec("Kick", .kick, pitch: 52, decay: 0.55, tone: 0.7, level: 1.0),
        DrumSpec("Snare", .snare, pitch: 200, decay: 0.2, tone: 0.8, level: 0.7),
        DrumSpec("Clap", .clap, decay: 0.5, tone: 0.7, level: 0.65),
        DrumSpec("Rim", .rim, pitch: 1900, decay: 0.03, tone: 0.5, level: 0.5),
        DrumSpec("Hat", .closedHat, pitch: 600, decay: 0.04, tone: 0.8, level: 0.45),
        DrumSpec("Open hat", .openHat, pitch: 600, decay: 0.28, tone: 0.8, level: 0.4),
        DrumSpec("Tick", .pedalHat, pitch: 600, decay: 0.03, tone: 0.9, level: 0.55),
        DrumSpec("Crash", .crash, pitch: 480, decay: 1.8, tone: 0.8, level: 0.36),
        DrumSpec("Tom hi", .tom, pitch: 190, decay: 0.22, tone: 0.6, level: 0.7),
        DrumSpec("Tom mid", .tom, pitch: 150, decay: 0.25, tone: 0.6, level: 0.7),
        DrumSpec("Tom lo", .tom, pitch: 110, decay: 0.3, tone: 0.6, level: 0.75),
        DrumSpec("Zap", .zap, pitch: 1800, decay: 0.25, tone: 0.5, level: 0.4),
        DrumSpec("Ride", .ride, pitch: 620, decay: 0.9, tone: 0.7, level: 0.3),
        DrumSpec("Bell", .rideBell, pitch: 880, decay: 0.6, tone: 0.6, level: 0.3),
        DrumSpec("Shaker", .shaker, decay: 0.05, tone: 0.8, level: 0.4),
        DrumSpec("Blip", .blip, pitch: 660, decay: 0.15, tone: 0.5, level: 0.35),
    ])

    public static let dnb = Kit(id: "dnb", name: "Drum & Bass", pads: [
        DrumSpec("Kick", .kick, pitch: 60, decay: 0.32, tone: 0.75, level: 1.0),
        DrumSpec("Snare", .snare, pitch: 230, decay: 0.24, tone: 0.9, level: 0.85),
        DrumSpec("Rimshot", .rim, pitch: 1100, decay: 0.06, tone: 0.7, level: 0.55),
        DrumSpec("Ghost", .snare, pitch: 230, decay: 0.08, tone: 0.5, level: 0.35),
        DrumSpec("Hat", .closedHat, pitch: 470, decay: 0.045, tone: 0.75, level: 0.45),
        DrumSpec("Open hat", .openHat, pitch: 470, decay: 0.35, tone: 0.7, level: 0.4),
        DrumSpec("Pedal hat", .pedalHat, pitch: 470, decay: 0.035, tone: 0.5, level: 0.35),
        DrumSpec("Crash", .crash, pitch: 400, decay: 2.0, tone: 0.75, level: 0.4),
        DrumSpec("Tom hi", .tom, pitch: 230, decay: 0.25, tone: 0.7, level: 0.7),
        DrumSpec("Tom mid", .tom, pitch: 175, decay: 0.3, tone: 0.7, level: 0.7),
        DrumSpec("Tom lo", .tom, pitch: 130, decay: 0.35, tone: 0.7, level: 0.75),
        DrumSpec("Sub drop", .kick, pitch: 36, decay: 1.6, tone: 0.1, level: 0.9),
        DrumSpec("Ride", .ride, pitch: 450, decay: 1.4, tone: 0.65, level: 0.32),
        DrumSpec("Bell", .rideBell, pitch: 760, decay: 0.9, tone: 0.65, level: 0.32),
        DrumSpec("Shaker", .shaker, decay: 0.07, tone: 0.7, level: 0.4),
        DrumSpec("Zap", .zap, pitch: 2400, decay: 0.3, tone: 0.5, level: 0.35),
    ])

    public static let playroom = Kit(id: "playroom", name: "Playroom", pads: [
        DrumSpec("Thump", .kick, pitch: 70, decay: 0.3, tone: 0.3, level: 0.85),
        DrumSpec("Tap", .snare, pitch: 260, decay: 0.15, tone: 0.4, level: 0.6),
        DrumSpec("Clap", .clap, decay: 0.25, tone: 0.4, level: 0.55),
        DrumSpec("Tock", .woodblock, pitch: 800, decay: 0.1, tone: 0.5, level: 0.55),
        DrumSpec("Tss", .closedHat, pitch: 380, decay: 0.06, tone: 0.35, level: 0.35),
        DrumSpec("Tsss", .openHat, pitch: 380, decay: 0.4, tone: 0.35, level: 0.32),
        DrumSpec("Chk", .pedalHat, pitch: 380, decay: 0.04, tone: 0.3, level: 0.3),
        DrumSpec("Splash", .crash, pitch: 350, decay: 1.2, tone: 0.4, level: 0.32),
        DrumSpec("Bong", .tom, pitch: 260, decay: 0.4, tone: 0.4, level: 0.7),
        DrumSpec("Bing", .triangle, pitch: 1568, decay: 0.8, tone: 0.5, level: 0.3),
        DrumSpec("Boing", .boing, pitch: 220, decay: 0.6, tone: 0.5, level: 0.5),
        DrumSpec("Dum", .tom, pitch: 120, decay: 0.5, tone: 0.4, level: 0.75),
        DrumSpec("Ding", .rideBell, pitch: 1046, decay: 1.0, tone: 0.5, level: 0.3),
        DrumSpec("Dong", .rideBell, pitch: 523, decay: 1.4, tone: 0.5, level: 0.32),
        DrumSpec("Shake", .shaker, decay: 0.15, tone: 0.5, level: 0.4),
        DrumSpec("Blip", .blip, pitch: 880, decay: 0.2, tone: 0.5, level: 0.35),
    ])

    /// The kit that suits each sound style.
    public static func forStyle(_ style: Style) -> Kit {
        switch style {
        case .keys: acoustic
        case .classic: eightOhEight
        case .funk: acoustic
        case .dnb: dnb
        case .techno: techno
        case .odd: playroom
        case .bash: playroom
        }
    }
}
