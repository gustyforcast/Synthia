import SwiftUI
import SynthiaCore

enum Sheet: String, Identifiable {
    case sounds, tempo, connect, settings, bashIntro
    var id: String { rawValue }
}

/// The main screen. On iPhone, from top to bottom: status strip, display,
/// pads, knobs, function row, and (when needed) keys. On iPad in landscape the
/// pads sit on the left and the display and knobs on the right.
struct PlayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var sheet: Sheet?

    var body: some View {
        GeometryReader { geo in
            let wide = hSize == .regular && geo.size.width > geo.size.height
            Group {
                if wide { iPadLayout(geo.size) } else { phoneLayout(geo.size) }
            }
        }
        .background(InstrumentBackground())
        .sheet(item: $sheet) { s in
            switch s {
            case .sounds: SoundBrowser()
            case .tempo: TempoSheet().presentationDetents([.height(320)])
            case .connect: ConnectSheet()
            case .settings: SettingsView()
            case .bashIntro: BashIntroSheet { sheet = nil; model.enterBash() }
            }
        }
    }

    // MARK: Layouts

    private func phoneLayout(_ size: CGSize) -> some View {
        VStack(spacing: 12) {
            StatusStrip(sheet: $sheet)
            DisplayView(sheet: $sheet)
            PadGrid(columns: 4, rows: 3)
                .frame(maxHeight: .infinity)
            KnobRow(size: 68)
            FunctionRow()
            if model.keysVisible {
                PianoKeysView(lowNote: 60, whiteCount: 8,
                              onDown: { model.keyDown($0) }, onUp: { model.keyUp($0) })
                    .frame(height: min(130, size.height * 0.16))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .animation(.easeInOut(duration: 0.2), value: model.keysVisible)
    }

    private func iPadLayout(_ size: CGSize) -> some View {
        VStack(spacing: 16) {
            StatusStrip(sheet: $sheet)
            HStack(alignment: .top, spacing: 24) {
                PadGrid(columns: 4, rows: 4)
                    .aspectRatio(1, contentMode: .fit)
                VStack(spacing: 18) {
                    DisplayView(sheet: $sheet)
                    KnobRow(size: 92)
                    FunctionRow()
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            if model.keysVisible {
                PianoKeysView(lowNote: 48, whiteCount: 22,
                              onDown: { model.keyDown($0) }, onUp: { model.keyUp($0) })
                    .frame(height: min(190, size.height * 0.24))
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }
}

// MARK: - Status strip

struct StatusStrip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.finish) private var finish
    @Binding var sheet: Sheet?

    var body: some View {
        HStack(spacing: 10) {
            Button { sheet = .connect } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(model.isConnected ? Palette.ok : Palette.alert)
                        .frame(width: 8, height: 8)
                        .shadow(color: model.isConnected ? Palette.ok : Palette.alert, radius: 4)
                    if model.isConnected {
                        Text(model.connectionName)
                            .font(.system(size: 15, weight: .semibold).width(.condensed))
                            .foregroundStyle(finish.ink)
                    } else {
                        Text("No keyboard · Connect")
                            .font(.system(size: 15, weight: .semibold).width(.condensed))
                            .foregroundStyle(Palette.alert)
                    }
                }
                .lineLimit(1)
                .frame(minHeight: 44)
            }
            .accessibilityLabel(model.isConnected ? "Keyboard connected: \(model.connectionName)" : "No keyboard. Connect")

            Spacer(minLength: 4)

            RecordButton()

            Button { sheet = .bashIntro } label: { EngravedLabel("Bash", color: finish.ink, size: 12) }
                .buttonStyle(HWButtonStyle())
                .accessibilityLabel("Bash mode")

            Button { sheet = .settings } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 17, weight: .semibold))
            }
            .buttonStyle(HWButtonStyle())
            .accessibilityLabel("Settings")
        }
    }
}

struct RecordButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.finish) private var finish

    var body: some View {
        Button { model.toggleRecording() } label: {
            TimelineView(.periodic(from: .now, by: 1)) { tl in
                HStack(spacing: 6) {
                    Circle().fill(Palette.alert).frame(width: 9, height: 9)
                        .opacity(model.isRecording ? 1 : 0.75)
                    if let start = model.recordingStart {
                        let s = Int(tl.date.timeIntervalSince(start))
                        Text(String(format: "%d:%02d", s / 60, s % 60))
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.alert)
                    } else {
                        EngravedLabel("Rec", color: finish.ink, size: 12)
                    }
                }
            }
        }
        .buttonStyle(HWButtonStyle())
        .accessibilityLabel(model.isRecording ? "Stop recording" : "Record")
    }
}

// MARK: - Display

/// The amber OLED: previous and next chevrons around the sound name, the style
/// as a button that opens the browser, the tempo as a button, and a live
/// scope. Swipe sideways on it to change sound.
struct DisplayView: View {
    @Environment(AppModel.self) private var model
    @Binding var sheet: Sheet?

    var body: some View {
        let p = model.patch
        VStack(spacing: 6) {
            HStack(alignment: .center, spacing: 0) {
                chevron("chevron.left", label: "Previous sound") { model.stepPatch(-1) }
                VStack(alignment: .leading, spacing: 2) {
                    Button { sheet = .sounds } label: {
                        HStack(spacing: 4) {
                            Text("\(p.style.short) ▾")
                            Text("· \(model.patchIndex + 1) / \(model.patches.count)")
                        }
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.amberDim)
                        .frame(minHeight: 28, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Style \(p.style.title). Browse sounds")
                    Text(p.name.uppercased())
                        .font(.system(size: 30, weight: .heavy).width(.expanded))
                        .foregroundStyle(Palette.amber)
                        .shadow(color: Palette.amber.opacity(0.45), radius: 8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityLabel("Sound: \(p.name)")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { sheet = .tempo } label: {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(Int(model.bpm))")
                            .font(.system(size: 22, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.amber)
                        Text("BPM")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(Palette.amberDim)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Tempo \(Int(model.bpm)) beats per minute")
                chevron("chevron.right", label: "Next sound") { model.stepPatch(1) }
            }
            ZStack {
                ScopeView(scope: model.engine.scope, running: model.audioRunning)
                if !model.audioRunning {
                    Button { model.startAudio() } label: {
                        Text("SOUND OFF · TAP TO START")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Palette.amber)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Palette.oled.opacity(0.85), in: Capsule())
                    }
                }
            }
            .frame(height: 40)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Palette.oled)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.black, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        }
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { g in
                    guard abs(g.translation.width) > abs(g.translation.height) else { return }
                    model.stepPatch(g.translation.width < 0 ? 1 : -1)
                }
        )
    }

    private func chevron(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Palette.amber)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

// MARK: - Pads, knobs, function row

struct PadGrid: View {
    @Environment(AppModel.self) private var model
    let columns: Int
    let rows: Int

    var body: some View {
        let kit = model.kit
        let first = rows == 4 ? 0 : (model.padBank == 0 ? 0 : 4)
        VStack(spacing: 8) {
            if rows < 4 {
                HStack {
                    EngravedLabel(kit.name)
                    Spacer()
                    Picker("Pad bank", selection: Binding(get: { model.padBank }, set: { model.padBank = $0 })) {
                        Text("1–12").tag(0)
                        Text("5–16").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }
            } else {
                HStack { EngravedLabel(kit.name); Spacer() }
            }
            Grid(horizontalSpacing: 9, verticalSpacing: 9) {
                // Pad 1 is at the bottom left, as on hardware.
                ForEach((0..<rows).reversed(), id: \.self) { row in
                    GridRow {
                        ForEach(0..<columns, id: \.self) { col in
                            let index = first + row * columns + col
                            if index < kit.pads.count {
                                PadView(spec: kit.pads[index], flash: model.padFlash[index]) {
                                    model.padHit(index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct KnobRow: View {
    @Environment(AppModel.self) private var model
    let size: CGFloat

    var body: some View {
        HStack {
            ForEach([Control.tone, .bite, .space, .echo], id: \.self) { c in
                KnobView(title: c.title, value: model.controls[c.rawValue], size: size) { model.setControl(c, $0) }
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

struct FunctionRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            toggle("Arp", sub: model.arpRate.title, on: model.arpOn) { model.toggleArp() }
            toggle("Hold", sub: "latch", on: model.holdOn) { model.toggleHold() }
            toggle("Beat", sub: model.groove.shortTitle, on: model.beatOn) { model.toggleBeat() }
            toggle("Keys", sub: model.isConnected ? (model.keysToggle ? "on" : "off") : "auto", on: model.keysVisible) {
                model.keysToggle.toggle()
            }
            Button { model.shiftOctave(-1) } label: { octLabel("Oct −") }
                .buttonStyle(HWButtonStyle(minHeight: 48))
                .accessibilityLabel("Octave down, now \(model.octave)")
            Button { model.shiftOctave(1) } label: { octLabel("Oct +") }
                .buttonStyle(HWButtonStyle(minHeight: 48))
                .accessibilityLabel("Octave up, now \(model.octave)")
        }
    }

    private func octLabel(_ t: String) -> some View {
        VStack(spacing: 2) {
            EngravedLabel(t, color: nil, size: 11).foregroundStyle(.primary)
            Text(model.octave == 0 ? "0" : String(format: "%+d", model.octave))
                .font(.system(size: 11, design: .monospaced))
        }
        .frame(maxWidth: .infinity)
    }

    private func toggle(_ title: String, sub: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title.uppercased())
                    .font(.system(size: 12, weight: .bold).width(.expanded))
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(sub)
                    .font(.system(size: 11, design: .monospaced))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .opacity(0.8)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(HWButtonStyle(lit: on, minHeight: 48))
        .accessibilityLabel(title)
        .accessibilityValue(on ? "On" : "Off")
    }
}

extension Groove {
    var shortTitle: String {
        switch self {
        case .boomBap: "boom bap"
        case .fourOnTheFloor: "4 floor"
        case .rock: "rock"
        case .shuffle: "shuffle"
        case .bossa: "bossa"
        case .clapAlong: "clap"
        case .halfTime: "half"
        }
    }
}
