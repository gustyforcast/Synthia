import SwiftUI
import SynthiaCore

/// Shown before Bash mode starts: how to lock the app with Guided Access.
struct BashIntroSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    let onStart: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Bash mode gives the whole screen to a small child. Every note is in key, the volume is capped, and notes stop on their own.")
                }
                Section("Lock Synthia with Guided Access") {
                    Label("Open Settings, then Accessibility, then Guided Access, and turn it on.", systemImage: "1.circle")
                    Label("Back in Synthia, start Bash mode, then triple-click the side button and tap Start.", systemImage: "2.circle")
                    Label("To finish, triple-click the side button and enter your passcode.", systemImage: "3.circle")
                }
                Section("Sound") {
                    Picker("Bash sound", selection: Binding(get: { model.bashPatchID }, set: { model.setBashSound($0) })) {
                        ForEach(Patches.bash) { p in Text(p.name).tag(p.id) }
                    }
                }
                Section {
                    Text("Without Guided Access, a swipe can still leave the app. To leave Bash mode, hold the small circle at the top right for four seconds, then tap Leave.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Bash mode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Start") { onStart() } }
            }
        }
    }
}

/// The child's screen: sixteen big round buttons on a pentatonic scale from C3,
/// lowest at the bottom left, one colour per pitch class. No text.
struct BashView: View {
    @Environment(AppModel.self) private var model
    @State private var holdStart: Date?
    @State private var confirmUntil: Date?

    private let scale = Scale.majorPentatonic
    private let base = 48 // C3

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let cols = landscape ? 8 : 4
            let rows = landscape ? 2 : 4
            ZStack(alignment: .topTrailing) {
                InstrumentBackground()
                Grid(horizontalSpacing: 18, verticalSpacing: 18) {
                    ForEach((0..<rows).reversed(), id: \.self) { row in
                        GridRow {
                            ForEach(0..<cols, id: \.self) { col in
                                let i = row * cols + col
                                let note = scale.note(index: i, from: base)
                                BashButton(colour: Palette.bash[i % 5], note: note)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 60)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                exitControl
                    .padding(.top, 8)
                    .padding(.trailing, 12)
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// A low-contrast circle: hold for four seconds, then confirm within three.
    private var exitControl: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: holdStart == nil && confirmUntil == nil)) { tl in
            let progress = holdStart.map { min(1, tl.date.timeIntervalSince($0) / 4) } ?? 0
            let confirming = confirmUntil.map { tl.date < $0 } ?? false
            HStack(spacing: 10) {
                if confirming {
                    Button("Leave Bash?") {
                        confirmUntil = nil
                        model.exitBash()
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .buttonStyle(HWButtonStyle())
                }
                ZStack {
                    Circle().stroke(Color.white.opacity(0.12), lineWidth: 3)
                    Circle().trim(from: 0, to: progress)
                        .stroke(Palette.amber.opacity(0.8), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 30, height: 30)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in if holdStart == nil { holdStart = Date() } }
                        .onEnded { _ in
                            if let s = holdStart, Date().timeIntervalSince(s) >= 4 {
                                confirmUntil = Date().addingTimeInterval(3)
                            }
                            holdStart = nil
                        }
                )
                .accessibilityLabel("Leave Bash mode. Hold for four seconds.")
            }
            .onChange(of: progress >= 1) { _, done in
                if done { confirmUntil = Date().addingTimeInterval(3); holdStart = nil }
            }
        }
    }
}

private struct BashButton: View {
    @Environment(AppModel.self) private var model
    let colour: Color
    let note: Int
    @State private var down = false

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [colour.mix(with: .white, by: 0.25), colour, colour.mix(with: .black, by: 0.3)],
                                 center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 90))
            .shadow(color: down ? colour : .black.opacity(0.35), radius: down ? 22 : 6, y: down ? 0 : 5)
            .scaleEffect(down ? 0.95 : 1)
            .aspectRatio(1, contentMode: .fit)
            .frame(minWidth: 60, minHeight: 60)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !down { down = true; model.engine.send(.noteOn(note: note, velocity: 0.8)) }
                    }
                    .onEnded { _ in down = false; model.engine.send(.noteOff(note: note)) }
            )
            .animation(.easeOut(duration: 0.08), value: down)
            .accessibilityElement()
            .accessibilityLabel(Music.spokenName(note))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                model.engine.send(.noteOn(note: note, velocity: 0.8))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { model.engine.send(.noteOff(note: note)) }
            }
    }
}
