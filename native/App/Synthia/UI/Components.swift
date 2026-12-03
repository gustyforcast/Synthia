import SwiftUI
import SynthiaCore
import UIKit

// MARK: - Hardware button

/// A raised panel button that presses down. When `lit`, it inverts to amber
/// with dark text so the state never depends on a small light alone.
struct HWButtonStyle: ButtonStyle {
    @Environment(\.finish) private var finish
    var lit = false
    var minHeight: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .foregroundStyle(lit ? Palette.onAmber : finish.ink)
            .frame(minWidth: 44, minHeight: minHeight)
            .padding(.horizontal, 10)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(lit ? Palette.amber : finish.button)
                    .overlay(alignment: .top) {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(lit ? Color.white.opacity(0.35) : finish.buttonHighlight, lineWidth: 1)
                            .mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center))
                    }
                    .shadow(color: lit ? Palette.amber.opacity(0.45) : .clear, radius: 8)
            }
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(finish.isDark ? finish.padEdge : finish.keyEdge)
                    .offset(y: pressed ? 0 : 2)
            }
            .offset(y: pressed ? 2 : 0)
            .animation(.easeOut(duration: 0.06), value: pressed)
            .contentShape(Rectangle())
    }
}

// MARK: - Knob

/// A large knob with tick marks and a lit value arc. Drag up or down to turn.
/// With VoiceOver it is adjustable and reads "Tone, 72 percent".
struct KnobView: View {
    @Environment(\.finish) private var finish
    let title: String
    let value: Float
    var size: CGFloat = 72
    let onChange: (Float) -> Void

    @State private var dragStart: Float?

    var body: some View {
        VStack(spacing: 4) {
            Canvas { ctx, sz in
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                let r = min(sz.width, sz.height) / 2
                let start = Angle.degrees(135)
                let sweep = 270.0
                // ticks
                for k in 0...10 {
                    let a = (135 + 27 * Double(k)) * .pi / 180
                    let r1 = r * 0.92, r2 = k % 5 == 0 ? r : r * 0.97
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + r1 * cos(a), y: c.y + r1 * sin(a)))
                    p.addLine(to: CGPoint(x: c.x + r2 * cos(a), y: c.y + r2 * sin(a)))
                    ctx.stroke(p, with: .color(finish.engrave.opacity(0.8)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
                }
                // track and value arc
                let ar = r * 0.8
                var track = Path()
                track.addArc(center: c, radius: ar, startAngle: start, endAngle: .degrees(135 + sweep), clockwise: false)
                ctx.stroke(track, with: .color(finish.track), style: StrokeStyle(lineWidth: r * 0.1, lineCap: .round))
                var arc = Path()
                arc.addArc(center: c, radius: ar, startAngle: start,
                           endAngle: .degrees(135 + sweep * Double(max(value, 0.004))), clockwise: false)
                ctx.drawLayer { layer in
                    layer.addFilter(.shadow(color: Palette.amber.opacity(0.6), radius: 3))
                    layer.stroke(arc, with: .color(Palette.amber), style: StrokeStyle(lineWidth: r * 0.1, lineCap: .round))
                }
                // body
                let br = r * 0.6
                let bodyRect = CGRect(x: c.x - br, y: c.y - br, width: br * 2, height: br * 2)
                ctx.fill(Path(ellipseIn: bodyRect.offsetBy(dx: 0, dy: 2)), with: .color(.black.opacity(0.35)))
                ctx.fill(Path(ellipseIn: bodyRect), with: .color(finish.knob))
                ctx.stroke(Path(ellipseIn: bodyRect), with: .color(.white.opacity(0.08)), lineWidth: 1)
                // pointer
                let pa = (135 + sweep * Double(value)) * .pi / 180
                var ptr = Path()
                ptr.move(to: CGPoint(x: c.x + br * 0.35 * cos(pa), y: c.y + br * 0.35 * sin(pa)))
                ptr.addLine(to: CGPoint(x: c.x + br * 0.85 * cos(pa), y: c.y + br * 0.85 * sin(pa)))
                ctx.stroke(ptr, with: .color(Palette.amber), style: StrokeStyle(lineWidth: r * 0.07, lineCap: .round))
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if dragStart == nil { dragStart = value }
                        let delta = Float(-g.translation.height / 200)
                        onChange(min(max((dragStart ?? value) + delta, 0), 1))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            EngravedLabel(title)
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(finish.ink.opacity(0.85))
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: onChange(min(value + 0.05, 1))
            case .decrement: onChange(max(value - 0.05, 0))
            @unknown default: break
            }
        }
    }
}

// MARK: - Pad

extension DrumKind {
    var family: DrumFamily {
        switch self {
        case .kick: .kick
        case .snare, .clap, .rim: .snare
        case .closedHat, .openHat, .pedalHat: .hat
        case .tom, .conga, .bongo, .timpani: .tom
        case .crash, .ride, .rideBell, .triangle: .cymbal
        case .cowbell, .shaker, .tambourine, .woodblock, .zap, .boing, .blip: .percussion
        }
    }
}

/// A soft rubber pad that glows from inside in its drum family's colour.
struct PadView: View {
    @Environment(\.finish) private var finish
    let spec: DrumSpec
    let flash: Date?
    let onHit: () -> Void

    @State private var pressed = false
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    var body: some View {
        let colour = Palette.family(spec.kind.family)
        TimelineView(.animation(minimumInterval: 1 / 30, paused: flash == nil || Date().timeIntervalSince(flash!) > 0.5)) { tl in
            let age = flash.map { tl.date.timeIntervalSince($0) } ?? 10
            let glow = max(0, 1 - age / 0.45)
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(RadialGradient(colors: [finish.padHigh, finish.pad], center: .top, startRadius: 0, endRadius: 120))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(RadialGradient(colors: [colour.opacity(0.95), colour.opacity(0.25), .clear],
                                                 center: .center, startRadius: 0, endRadius: 90))
                            .opacity(glow)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.07), lineWidth: 1)
                    }
                    .shadow(color: colour.opacity(0.7 * glow), radius: 12)
                HStack(spacing: 6) {
                    Circle().fill(colour).frame(width: 7, height: 7)
                        .shadow(color: colour, radius: 3)
                    Text(spec.name.uppercased())
                        .font(.system(size: 11, weight: .semibold).width(.expanded))
                        .foregroundStyle(Color(hex: 0xD6D4CE))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(9)
            }
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(finish.padEdge)
                    .offset(y: pressed ? 1 : 4)
            }
            .offset(y: pressed ? 3 : 0)
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !pressed {
                        pressed = true
                        haptic.impactOccurred(intensity: 0.7)
                        onHit()
                    }
                }
                .onEnded { _ in pressed = false }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spec.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onHit() }
    }
}

// MARK: - Keys

/// On-screen piano keys with piano proportions. Each key tracks its own touch,
/// so chords work.
struct PianoKeysView: View {
    @Environment(\.finish) private var finish
    let lowNote: Int
    let whiteCount: Int
    let onDown: (Int) -> Void
    let onUp: (Int) -> Void

    private static let whiteSteps = [0, 2, 4, 5, 7, 9, 11]

    private var whites: [Int] {
        var out: [Int] = []
        var n = lowNote
        while out.count < whiteCount {
            if PianoKeysView.whiteSteps.contains(n % 12) { out.append(n) }
            n += 1
        }
        return out
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width / CGFloat(whiteCount)
            let h = geo.size.height
            let whites = whites
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(whites, id: \.self) { note in
                        KeyView(note: note, black: false, width: w, height: h, onDown: onDown, onUp: onUp)
                    }
                }
                ForEach(Array(whites.enumerated()), id: \.element) { i, note in
                    if [0, 2, 5, 7, 9].contains(note % 12) && i < whites.count - 1 {
                        let bw = w * 0.62
                        let offset: CGFloat = [0: 0.62, 2: 0.38, 5: 0.64, 7: 0.5, 9: 0.36][note % 12] ?? 0.5
                        KeyView(note: note + 1, black: true, width: bw, height: h * 0.6, onDown: onDown, onUp: onUp)
                            .offset(x: CGFloat(i + 1) * w - bw * offset)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(finish.padEdge, lineWidth: 2))
    }
}

private struct KeyView: View {
    @Environment(\.finish) private var finish
    let note: Int
    let black: Bool
    let width: CGFloat
    let height: CGFloat
    let onDown: (Int) -> Void
    let onUp: (Int) -> Void
    @State private var down = false

    var body: some View {
        ZStack(alignment: .bottom) {
            if black {
                UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5)
                    .fill(LinearGradient(colors: down ? [Color(hex: 0x1A1B1E), Color(hex: 0x2A2B2F)] : [Color(hex: 0x2A2B2F), finish.keyBlack, .black],
                                         startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 2)
            } else {
                Rectangle()
                    .fill(LinearGradient(colors: down ? [Color(hex: 0xD8D5CE), Color(hex: 0xEBE8E1)] : [Color(hex: 0xE6E3DC), finish.key, finish.key, Color(hex: 0xDCD9D2)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .trailing) { Rectangle().fill(finish.keyEdge).frame(width: 1) }
                if note % 12 == 0 {
                    Text(Music.name(note))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(hex: 0x6E6A63))
                        .padding(.bottom, 6)
                }
            }
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !down { down = true; onDown(note) } }
                .onEnded { _ in down = false; onUp(note) }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Music.spokenName(note))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onDown(note); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onUp(note) } }
    }
}

// MARK: - Scope

/// The live waveform on the display.
struct ScopeView: View {
    let scope: ScopeBuffer
    let running: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !running)) { _ in
            Canvas { ctx, size in
                let grid = Palette.amber.opacity(0.12)
                for i in 0...12 {
                    let x = size.width * CGFloat(i) / 12
                    var p = Path(); p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    ctx.stroke(p, with: .color(grid), lineWidth: 0.5)
                }
                var mid = Path(); mid.move(to: CGPoint(x: 0, y: size.height / 2)); mid.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                ctx.stroke(mid, with: .color(grid), lineWidth: 0.5)

                let samples = scope.snapshot(count: 512)
                // Start on a rising zero crossing so the trace stands still.
                var start = 0
                for i in 1..<256 where samples[i - 1] < 0 && samples[i] >= 0 { start = i; break }
                let n = 240
                var path = Path()
                for i in 0..<n {
                    let v = CGFloat(max(-1, min(1, samples[min(start + i, samples.count - 1)] * 2.2)))
                    let pt = CGPoint(x: size.width * CGFloat(i) / CGFloat(n - 1), y: size.height / 2 - v * size.height * 0.45)
                    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                ctx.drawLayer { layer in
                    layer.addFilter(.shadow(color: Palette.amber.opacity(0.8), radius: 3))
                    layer.stroke(path, with: .color(Palette.amber), lineWidth: 1.6)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
