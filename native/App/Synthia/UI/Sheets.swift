import AVFoundation
import CoreAudioKit
import SwiftUI
import SynthiaCore

// MARK: - Sound browser

/// Styles as sections, sounds as rows, favourites first.
struct SoundBrowser: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                let favs = model.patches.filter { model.favourites.contains($0.id) }
                if !favs.isEmpty {
                    Section("Favourites") { ForEach(favs) { row($0) } }
                }
                ForEach(Style.allCases.filter { $0 != .bash }, id: \.self) { style in
                    Section(style.title) {
                        ForEach(model.patches.filter { $0.style == style }) { row($0) }
                    }
                }
                Section("Pad kit") {
                    Toggle("Match the sound's style", isOn: Binding(
                        get: { model.kitFollowsStyle },
                        set: { model.kitFollowsStyle = $0; if $0 { model.selectPatch(model.patchIndex) } }))
                    ForEach(Array(Kits.all.enumerated()), id: \.element.id) { i, kit in
                        Button { model.selectKit(i) } label: {
                            HStack {
                                Text(kit.name).foregroundStyle(.primary)
                                Spacer()
                                if i == model.kitIndex { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Sounds")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func row(_ p: Patch) -> some View {
        let index = model.patches.firstIndex { $0.id == p.id } ?? 0
        let current = index == model.patchIndex
        return HStack {
            Button {
                model.selectPatch(index)
            } label: {
                HStack {
                    Text(p.name).foregroundStyle(.primary)
                    Spacer()
                    if current { Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(p.name)
            .accessibilityAddTraits(current ? .isSelected : [])
            Button { model.toggleFavourite(p.id) } label: {
                Image(systemName: model.favourites.contains(p.id) ? "star.fill" : "star")
                    .foregroundStyle(model.favourites.contains(p.id) ? Color.orange : Color.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.favourites.contains(p.id) ? "Remove from favourites" : "Add to favourites")
        }
    }
}

// MARK: - Tempo

struct TempoSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 20) {
            Text("Tempo").font(.headline)
            HStack(spacing: 24) {
                Button { model.setTempo(model.bpm - 1) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Slower")
                Text("\(Int(model.bpm)) BPM")
                    .font(.system(size: 34, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                Button { model.setTempo(model.bpm + 1) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Faster")
            }
            Slider(value: Binding(get: { Double(model.bpm) }, set: { model.setTempo(Float($0)) }), in: 60...180, step: 1)
                .accessibilityLabel("Tempo")
            Button { model.tapTempo() } label: {
                Text("Tap").font(.title3.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityHint("Tap in time to set the tempo")
        }
        .padding(24)
    }
}

// MARK: - Connect

struct ConnectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pairing = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { pairing = true } label: {
                        Label("Pair a Bluetooth keyboard", systemImage: "dot.radiowaves.left.and.right")
                    }
                } footer: {
                    Text("Put the keyboard in pairing mode, then pick it in the list. Once paired, it reconnects on its own.")
                }
                Section("Keyboards and controllers") {
                    if model.sources.isEmpty {
                        Text("Nothing found yet.").foregroundStyle(.secondary)
                    }
                    Button { model.chooseSource(nil) } label: { sourceRow("All devices", on: model.midi.preferredSourceID == nil) }
                    ForEach(model.sources) { s in
                        Button { model.chooseSource(s.id) } label: {
                            sourceRow(s.name, on: model.midi.preferredSourceID == s.id,
                                      connected: model.connectedIDs.contains(s.id))
                        }
                    }
                }
                Section {
                    NavigationLink("Mapping: pads, knobs and faders") { MappingView() }
                    NavigationLink("Monitor") { MonitorView() }
                }
            }
            .navigationTitle("Connect")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $pairing) { BluetoothPairingView().ignoresSafeArea() }
        }
    }

    private func sourceRow(_ name: String, on: Bool, connected: Bool = false) -> some View {
        HStack {
            Text(name).foregroundStyle(.primary)
            if connected {
                Text("Connected").font(.caption).foregroundStyle(.green)
            }
            Spacer()
            if on { Image(systemName: "checkmark").foregroundStyle(.tint) }
        }
    }
}

/// Apple's Bluetooth MIDI pairing screen.
struct BluetoothPairingView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UINavigationController {
        let vc = CABTMIDICentralViewController()
        vc.navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { _ in
            dismiss()
        })
        return UINavigationController(rootViewController: vc)
    }

    func updateUIViewController(_ vc: UINavigationController, context: Context) {}
}

// MARK: - Mapping

struct MappingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.midiSettings
        List {
            Section {
                Button(model.learnProgress == nil ? "Learn my pads" : "Learning… hit pad \((model.learnProgress ?? 0) + 1) of 16") {
                    model.learnProgress == nil ? model.learnAllPads() : model.cancelLearn()
                }
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach((0..<4).reversed(), id: \.self) { row in
                        GridRow {
                            ForEach(0..<4, id: \.self) { col in
                                let slot = row * 4 + col
                                padSlot(slot, s.learnedPads[slot])
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Pads")
            } footer: {
                Text("Learn: hit each pad once, in order. To fix one pad, tap its slot, then hit that pad.")
            }

            Section("How pads are told apart from keys") {
                Picker("Split", selection: Binding(get: { s.split }, set: { v in model.updateMIDI { $0.split = v } })) {
                    Text("By channel").tag(PadSplit.channel)
                    Text("By note range").tag(PadSplit.noteRange)
                }
                if s.split == .channel {
                    Stepper("Pad channel: \(s.padChannel + 1)", value: Binding(get: { s.padChannel }, set: { v in model.updateMIDI { $0.padChannel = v } }), in: 0...15)
                    Stepper("Pad 1 note: \(s.firstPadNote)", value: Binding(get: { s.firstPadNote }, set: { v in model.updateMIDI { $0.firstPadNote = v } }), in: 0...112)
                } else {
                    Stepper("Lowest pad note: \(s.rangeLow)", value: Binding(get: { s.rangeLow }, set: { v in model.updateMIDI { $0.rangeLow = v } }), in: 0...127)
                    Stepper("Highest pad note: \(s.rangeHigh)", value: Binding(get: { s.rangeHigh }, set: { v in model.updateMIDI { $0.rangeHigh = v } }), in: 0...127)
                }
            }

            Section {
                VStack(alignment: .leading) {
                    Text("Velocity: \(Int(s.releaseOnlyVelocity * 127))")
                    Slider(value: Binding(get: { Double(s.releaseOnlyVelocity) }, set: { v in model.updateMIDI { $0.releaseOnlyVelocity = Float(v) } }), in: 0.1...1)
                }
            } header: {
                Text("Pads that send no velocity")
            } footer: {
                Text("Some pads only send a release. Synthia plays those at this velocity. On the SMK-37 you can fix it on the keyboard: hold Globe and turn K5 to set the pad velocity curve.")
            }

            Section {
                ForEach(Control.allCases, id: \.self) { c in
                    controlRow(c, s)
                }
                Button("Restore SMK-37 defaults") { model.updateMIDI { $0.assignments = MIDISettings.smk37 } }
            } header: {
                Text("Knobs and faders")
            } footer: {
                Text("Synthia works out whether each control is a fader or an endless knob from what it sends. If one behaves oddly, set it by hand.")
            }
        }
        .navigationTitle("Mapping")
        .onDisappear { model.cancelLearn() }
    }

    private func padSlot(_ slot: Int, _ addr: PadAddress?) -> some View {
        let learning = model.learningSlot == slot || model.learnProgress == slot
        return Button { model.learnPad(slot) } label: {
            VStack(spacing: 2) {
                Text("\(slot + 1)").font(.headline)
                Text(addr.map { "ch\($0.channel + 1) \($0.note)" } ?? "–")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(learning ? Color.orange.opacity(0.35) : Color.secondary.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pad \(slot + 1)")
        .accessibilityValue(addr.map { "channel \($0.channel + 1), note \($0.note)" } ?? "not learned")
        .accessibilityHint("Tap, then hit the pad on your keyboard")
    }

    private func controlRow(_ c: Control, _ s: MIDISettings) -> some View {
        let a = s.assignments.first { $0.control == c }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(c.title)
                Spacer()
                Text(a.map { "CC \($0.controller)" } ?? "Not mapped").foregroundStyle(.secondary)
                Button(model.learningControl == c ? "Move it…" : "Learn") {
                    model.learningControl == c ? model.cancelLearn() : model.learnControl(c)
                }
                .buttonStyle(.bordered)
            }
            if let a {
                Picker("Reports as", selection: Binding(get: { a.reporting }, set: { v in
                    model.updateMIDI { st in
                        if let i = st.assignments.firstIndex(where: { $0.control == c }) { st.assignments[i].reporting = v }
                    }
                })) {
                    Text(autoTitle(a.controller)).tag(ControlReporting.auto)
                    Text("Fader").tag(ControlReporting.absolute)
                    Text("Endless").tag(ControlReporting.relative)
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(.vertical, 2)
    }

    private func autoTitle(_ cc: Int) -> String {
        switch model.detected(cc) {
        case .absolute: "Auto: fader"
        case .relative: "Auto: endless"
        case .auto: "Auto"
        }
    }
}

struct MonitorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List(Array(model.monitor.reversed().enumerated()), id: \.offset) { _, line in
            Text(line).font(.system(.footnote, design: .monospaced))
        }
        .overlay {
            if model.monitor.isEmpty {
                ContentUnavailableView("Play something", systemImage: "pianokeys",
                                       description: Text("Every message from your keyboard shows here."))
            }
        }
        .navigationTitle("Monitor")
        .toolbar { Button("Clear") { model.monitor.removeAll() } }
        .onAppear { model.monitorOn = true }
        .onDisappear { model.monitorOn = false }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var m = model
        NavigationStack {
            Form {
                Section("Look") {
                    Picker("Finish", selection: $m.finishChoice) {
                        ForEach(FinishChoice.allCases) { Text($0.title).tag($0) }
                    }
                    .onChange(of: model.finishChoice) { _, _ in model.save() }
                }
                Section("Arpeggiator") {
                    Picker("Pattern", selection: $m.arpMode) { ForEach(ArpMode.allCases, id: \.self) { Text($0.title).tag($0) } }
                    Picker("Rate", selection: $m.arpRate) { ForEach(ArpRate.allCases, id: \.self) { Text($0.title).tag($0) } }
                    Stepper("Octaves: \(model.arpOctaves)", value: $m.arpOctaves, in: 1...2)
                }
                .onChange(of: model.arpMode) { _, _ in model.sendArp() }
                .onChange(of: model.arpRate) { _, _ in model.sendArp() }
                .onChange(of: model.arpOctaves) { _, _ in model.sendArp() }
                Section("Beat") {
                    Picker("Pattern", selection: $m.groove) { ForEach(Groove.allCases, id: \.self) { Text($0.title).tag($0) } }
                        .onChange(of: model.groove) { _, _ in model.sendBeat() }
                }
                Section("More sound controls") {
                    ForEach(Control.allCases.dropFirst(4), id: \.self) { c in
                        VStack(alignment: .leading) {
                            Text("\(c.title): \(Int(model.controls[c.rawValue] * 100))")
                            Slider(value: Binding(get: { Double(model.controls[c.rawValue]) }, set: { model.setControl(c, Float($0)) }))
                                .accessibilityLabel(c.title)
                        }
                    }
                }
                Section("Keyboard") {
                    NavigationLink("Mapping: pads, knobs and faders") { MappingView() }
                    NavigationLink("Monitor") { MonitorView() }
                }
                Section("Recordings") {
                    NavigationLink("Recordings (\(model.recordings.items.count))") { RecordingsView() }
                }
                Section {
                    LabeledContent("Output latency", value: String(format: "%.0f ms", model.audio.latencyMs))
                    LabeledContent("Sample rate", value: String(format: "%.0f Hz", model.audio.sampleRate))
                    LabeledContent("Piano recordings", value: model.pianoLoaded ? "Loaded" : "Loading")
                    Button("Stop all sound", role: .destructive) { model.panic() }
                } header: {
                    Text("Audio")
                } footer: {
                    Text("Bluetooth speakers and headphones add 150 ms or more, which makes playing in time hard. Wired or USB audio is best for playing.")
                }
                Section("About") {
                    Text("Based on Synthia by cwale (github.com/cwale/Synthia), used with permission. Thank you, cwale.")
                        .font(.footnote)
                    Text("The grand piano is the Steinway B from the Versilian Community Sample Library, released into the public domain (CC0).")
                        .font(.footnote)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: - Recordings

struct RecordingsView: View {
    @Environment(AppModel.self) private var model
    @State private var player: AVAudioPlayer?
    @State private var playing: URL?
    @State private var renaming: Recording?
    @State private var newName = ""

    var body: some View {
        List {
            if model.recordings.items.isEmpty {
                ContentUnavailableView("No recordings", systemImage: "record.circle",
                                       description: Text("Tap Rec on the main screen to record what you play."))
            }
            ForEach(model.recordings.items) { r in
                HStack {
                    Button { toggle(r) } label: {
                        Image(systemName: playing == r.url ? "stop.fill" : "play.fill").frame(width: 44, height: 44)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(playing == r.url ? "Stop" : "Play")
                    VStack(alignment: .leading) {
                        Text(r.name).lineLimit(1)
                        Text(String(format: "%d:%02d", Int(r.duration) / 60, Int(r.duration) % 60))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShareLink(item: r.url) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Share")
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { model.recordings.delete(r) }
                    Button("Rename") { newName = r.name; renaming = r }.tint(.orange)
                }
            }
        }
        .navigationTitle("Recordings")
        .onAppear { model.recordings.refresh() }
        .onDisappear { player?.stop() }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") { if let r = renaming { model.recordings.rename(r, to: newName) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func toggle(_ r: Recording) {
        if playing == r.url {
            player?.stop(); playing = nil
            return
        }
        player = try? AVAudioPlayer(contentsOf: r.url)
        player?.play()
        playing = r.url
    }
}
