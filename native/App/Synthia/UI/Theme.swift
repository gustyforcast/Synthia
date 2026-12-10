import UIKit
import SwiftUI

/// The Instrument look: a grained hardware body in Graphite or Aluminium, an
/// amber OLED display, and engraved-style labels.
struct Finish: Equatable {
    var body: Color
    var body2: Color
    var engrave: Color      // primary engraved labels
    var subLabel: Color     // secondary text on buttons
    var ink: Color
    var pad: Color
    var padHigh: Color
    var padEdge: Color
    var key: Color
    var keyEdge: Color
    var keyBlack: Color
    var knob: Color
    var track: Color
    var button: Color
    var buttonHighlight: Color
    var isDark: Bool

    static let graphite = Finish(
        body: Color(hex: 0x1E1F22), body2: Color(hex: 0x17181A),
        engrave: Color(hex: 0xA3A7AE), subLabel: Color(hex: 0xA3A7AE),
        ink: Color(hex: 0xECEAE4),
        pad: Color(hex: 0x34363B), padHigh: Color(hex: 0x3F4147), padEdge: Color(hex: 0x101113),
        key: Color(hex: 0xF2F0EA), keyEdge: Color(hex: 0xB9B6AE), keyBlack: Color(hex: 0x141517),
        knob: Color(hex: 0x111214), track: Color(hex: 0x3B3D42),
        button: Color(hex: 0x2F3136), buttonHighlight: Color.white.opacity(0.07),
        isDark: true)

    static let aluminium = Finish(
        body: Color(hex: 0xDCDAD4), body2: Color(hex: 0xCFCCC5),
        engrave: Color(hex: 0x5A5853), subLabel: Color(hex: 0x5A5853),
        ink: Color(hex: 0x1D1E21),
        pad: Color(hex: 0x3A3C41), padHigh: Color(hex: 0x46484E), padEdge: Color(hex: 0x1B1C1F),
        key: Color(hex: 0xFBFAF6), keyEdge: Color(hex: 0xB0ADA5), keyBlack: Color(hex: 0x1D1E21),
        knob: Color(hex: 0x232427), track: Color(hex: 0xBCB9B1),
        button: Color(hex: 0xE9E7E1), buttonHighlight: Color.white.opacity(0.8),
        isDark: false)
}

enum Palette {
    static let amber = Color(hex: 0xFFB454)
    /// Secondary display text: about 5:1 on the OLED black.
    static let amberDim = Color(hex: 0xA9773A)
    static let oled = Color(hex: 0x0A0A0B)
    static let ok = Color(hex: 0x5BE08A)
    static let alert = Color(hex: 0xFF5A4A)
    static let onAmber = Color(hex: 0x1B1408)

    /// Pad colours by drum family.
    static func family(_ kind: DrumFamily) -> Color {
        switch kind {
        case .kick: Color(hex: 0xFF6A3D)
        case .snare: Color(hex: 0xFFB454)
        case .hat: Color(hex: 0xF2E27A)
        case .tom: Color(hex: 0x4FD1C5)
        case .cymbal: Color(hex: 0xD9E4FF)
        case .percussion: Color(hex: 0xC49BFF)
        }
    }

    /// Bash mode: one colour per pitch class of the pentatonic scale.
    static let bash: [Color] = [
        Color(hex: 0xFF5A4A), Color(hex: 0xFFB454), Color(hex: 0xA8DD5A),
        Color(hex: 0x4FB3FF), Color(hex: 0xB07BFF),
    ]
}

enum DrumFamily { case kick, snare, hat, tom, cymbal, percussion }

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

private struct FinishKey: EnvironmentKey {
    static let defaultValue = Finish.graphite
}

extension EnvironmentValues {
    var finish: Finish {
        get { self[FinishKey.self] }
        set { self[FinishKey.self] = newValue }
    }
}

/// Engraved label type: wide, uppercase, tracked. Scales with Dynamic Type.
struct EngravedLabel: View {
    @Environment(\.finish) private var finish
    let text: String
    var color: Color?
    var size: CGFloat = 11

    init(_ text: String, color: Color? = nil, size: CGFloat = 11) {
        self.text = text; self.color = color; self.size = size
    }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: size, weight: .semibold).width(.expanded))
            .tracking(0.9)
            .foregroundStyle(color ?? finish.engrave)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

/// The grained body behind every screen.
struct InstrumentBackground: View {
    @Environment(\.finish) private var finish

    var body: some View {
        ZStack {
            LinearGradient(colors: [finish.body, finish.body2], startPoint: .top, endPoint: .bottom)
            GrainView()
                .blendMode(.overlay)
                .opacity(finish.isDark ? 0.35 : 0.5)
        }
        .ignoresSafeArea()
    }
}

/// A fine noise texture: a small tile made once and repeated.
struct GrainView: View {
    private static let tile: UIImage = {
        let size = 96
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            var rng = SplitMix(seed: 7)
            for y in 0..<size {
                for x in 0..<size {
                    let v = rng.nextDouble()
                    guard v > 0.6 else { continue }
                    let shade: UIColor = v > 0.82 ? .white : .black
                    shade.withAlphaComponent(0.35).setFill()
                    ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }()

    var body: some View {
        Image(uiImage: GrainView.tile)
            .resizable(resizingMode: .tile)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func nextDouble() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
