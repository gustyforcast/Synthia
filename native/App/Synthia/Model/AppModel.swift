import Foundation
import Observation
import SwiftUI
import SynthiaCore

enum FinishChoice: String, Codable, CaseIterable, Identifiable {
    case auto, graphite, aluminium
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "Match system"
        case .graphite: "Graphite"
        case .aluminium: "Aluminium"
        }
    }
}

/// Everything saved between launches.
struct SavedState: Codable {
    var patchID = "grand"
    var kitIndex = 0
    var kitFollowsStyle = true
    var controls: [Float] = Control.allCases.map(\.neutral)
    var arpMode: ArpMode = .up
    var arpRate: ArpRate = .eighth
    var arpOctaves = 1
    var groove: Groove = .boomBap
    var bpm: Float = 110
    var octave = 0
    var favourites: [String] = []
    var finish: FinishChoice = .graphite
    var midi = MIDISettings()
    var preferredSourceID: Int32?
    var bashPatchID = "musicbox"
}

@MainActor
@Observable
final class AppModel {
    // Sound
    private(set) var patchIndex = 0
    var kitIndex = 0
    var kitFollowsStyle = true
    var controls: [Float] = Control.allCases.map(\.neutral)

    // Performance
    var arpOn = false
    var arpMode: ArpMode = .up
    var arpRate: ArpRate = .eighth
    var arpOctaves = 1
    var holdOn = false
    var beatOn = false
    var groove: Groove = .boomBap
    var bpm: Float = 110
    var octave = 0
    var keysToggle = false
    var padBank = 0           // 0 = pads 1–12, 1 = pads 5–16

    // State shown on screen
    var audioRunning = false
    var latencyMs: Double = 0
    var sources: [MIDISource] = []
    var connectedIDs: [MIDIUniqueID] = []
    var padFlash: [Int: Date] = [:]
    var lastKeyboardActivity: Date?
    var monitor: [String] = []
    var monitorOn = false { didSet { midi.monitorEnabled = monitorOn } }
    var learnProgress: Int?            // next pad slot while learning all pads
    var learningSlot: Int?
    var learningControl: Control?
    var midiSettings = MIDISettings()
    var favourites: Set<String> = []
    var finishChoice: FinishChoice = .graphite
    var pianoLoaded = false

    // Bash
    var bashActive = false
    var bashPatchID = "musicbox"

    // Recording
    var recordingStart: Date?
    var recordings = RecordingStore()

    let audio: AudioHost
    let midi: MIDIConnection
    var engine: SynthEngine { audio.engine }
    private var piano: PianoBank?
    private var tapTimes: [Date] = []
    private var saveTask: Task<Void, Never>?

    var patches: [Patch] { Patches.library }
    var patch: Patch { engine.patches[patchIndex] }
    var kit: Kit { Kits.all[kitIndex] }
    var isConnected: Bool { !connectedIDs.isEmpty }
    var connectionName: String {
        let names = sources.filter { connectedIDs.contains($0.id) }.map(\.name)
        return names.first ?? "No keyboard"
    }
    /// On-screen keys show when no keyboard is connected, or when asked for.
    var keysVisible: Bool { keysToggle || !isConnected }

    init() {
        audio = AudioHost()
        let router = MIDIRouter()
        midi = MIDIConnection(router: router, engine: audio.engine)
        load()
        midi.withRouter { $0.settings = midiSettings; $0.controlValues = controls }
        audio.onStateChange = { [weak self] running in
            self?.audioRunning = running
            self?.latencyMs = self?.audio.latencyMs ?? 0
        }
        midi.onSourcesChanged = { [weak self] all, ids in
            self?.sources = all
            self?.connectedIDs = ids
        }
        midi.onEvents = { [weak self] events in self?.handle(events) }
        midi.onMonitor = { [weak self] line in
            guard let self else { return }
            self.monitor.append(line)
            if self.monitor.count > 300 { self.monitor.removeFirst(self.monitor.count - 300) }
        }
        midi.reconnect()
        pushEverything()
        audio.start()
        loadPiano()
    }

    // MARK: Persistence

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: "state"),
              let s = try? JSONDecoder().decode(SavedState.self, from: data) else { return }
        patchIndex = engine.patches.firstIndex { $0.id == s.patchID } ?? 0
        kitIndex = min(max(s.kitIndex, 0), Kits.all.count - 1)
        kitFollowsStyle = s.kitFollowsStyle
        if s.controls.count == Control.allCases.count { controls = s.controls }
        arpMode = s.arpMode; arpRate = s.arpRate; arpOctaves = s.arpOctaves
        groove = s.groove; bpm = s.bpm; octave = s.octave
        favourites = Set(s.favourites)
        finishChoice = s.finish
        midiSettings = s.midi
        if let id = s.preferredSourceID { midi.preferredSourceID = id }
        bashPatchID = s.bashPatchID
    }

    func save() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard let self, !Task.isCancelled else { return }
            var s = SavedState()
            s.patchID = self.patch.id
            s.kitIndex = self.kitIndex
            s.kitFollowsStyle = self.kitFollowsStyle
            s.controls = self.controls
            s.arpMode = self.arpMode; s.arpRate = self.arpRate; s.arpOctaves = self.arpOctaves
            s.groove = self.groove; s.bpm = self.bpm; s.octave = self.octave
            s.favourites = Array(self.favourites)
            s.finish = self.finishChoice
            s.midi = self.midi.withRouter { $0.settings }
            s.preferredSourceID = self.midi.preferredSourceID
            s.bashPatchID = self.bashPatchID
            if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: "state") }
        }
    }

    private func pushEverything() {
        engine.send(.patch(index: patchIndex))
        engine.send(.kit(index: kitIndex))
        for c in Control.allCases { engine.send(.control(c, controls[c.rawValue])) }
        engine.send(.tempo(bpm))
        midi.transpose = octave * 12
    }

    private func loadPiano() {
        Task.detached(priority: .userInitiated) {
            let bank = PianoLoader.load()
            await MainActor.run {
                guard let bank else { return }
                self.piano = bank
                self.engine.send(.piano(bank))
                self.pianoLoaded = true
            }
        }
    }

    func startAudio() {
        audio.start()
        latencyMs = audio.latencyMs
    }

    // MARK: Sounds

    func selectPatch(_ index: Int) {
        guard index >= 0 && index < patches.count else { return }
        patchIndex = index
        engine.send(.patch(index: index))
        if kitFollowsStyle, let k = Kits.all.firstIndex(where: { $0.id == Kits.forStyle(patches[index].style).id }) {
            selectKit(k, fromStyle: true)
        }
        save()
    }

    func selectPatch(id: String) {
        if let i = patches.firstIndex(where: { $0.id == id }) { selectPatch(i) }
    }

    func stepPatch(_ delta: Int) {
        let n = patches.count
        selectPatch(((patchIndex + delta) % n + n) % n)
    }

    func selectKit(_ index: Int, fromStyle: Bool = false) {
        kitIndex = index
        if !fromStyle { kitFollowsStyle = false }
        engine.send(.kit(index: index))
        save()
    }

    func toggleFavourite(_ id: String) {
        if favourites.contains(id) { favourites.remove(id) } else { favourites.insert(id) }
        save()
    }

    func setControl(_ c: Control, _ value: Float) {
        let v = min(max(value, 0), 1)
        controls[c.rawValue] = v
        engine.send(.control(c, v))
        midi.withRouter { $0.controlValues[c.rawValue] = v }
        save()
    }

    // MARK: Performance

    func toggleArp() { arpOn.toggle(); sendArp() }
    func sendArp() {
        engine.send(.arp(enabled: arpOn, mode: arpMode, rate: arpRate, octaves: arpOctaves))
        save()
    }

    func toggleHold() { holdOn.toggle(); engine.send(.hold(holdOn)) }

    func toggleBeat() { beatOn.toggle(); sendBeat() }
    func sendBeat() { engine.send(.beat(enabled: beatOn, groove: groove)); save() }

    func setTempo(_ value: Float) {
        bpm = min(max(value.rounded(), 60), 180)
        engine.send(.tempo(bpm))
        save()
    }

    /// Tap tempo: the average of the last few taps, reset after a pause.
    func tapTempo() {
        let now = Date()
        if let last = tapTimes.last, now.timeIntervalSince(last) > 2 { tapTimes.removeAll() }
        tapTimes.append(now)
        if tapTimes.count > 5 { tapTimes.removeFirst() }
        guard tapTimes.count >= 2 else { return }
        let span = tapTimes.last!.timeIntervalSince(tapTimes.first!)
        setTempo(Float(60 / (span / Double(tapTimes.count - 1))))
    }

    func shiftOctave(_ delta: Int) {
        octave = min(max(octave + delta, -3), 3)
        midi.transpose = octave * 12
        save()
    }

    func padHit(_ index: Int, velocity: Float = 0.85) {
        engine.send(.pad(index: index, velocity: velocity))
        padFlash[index] = Date()
    }

    func keyDown(_ note: Int, velocity: Float = 0.8) {
        engine.send(.noteOn(note: note + octave * 12, velocity: velocity))
    }

    func keyUp(_ note: Int) {
        engine.send(.noteOff(note: note + octave * 12))
    }

    func panic() {
        engine.send(.panic)
        arpOn = false; holdOn = false; beatOn = false
        engine.send(.arp(enabled: false, mode: arpMode, rate: arpRate, octaves: arpOctaves))
        engine.send(.beat(enabled: false, groove: groove))
        engine.send(.hold(false))
    }

    // MARK: MIDI events from the router

    private func handle(_ events: [RouterEvent]) {
        for e in events {
            switch e {
            case let .pad(index, _):
                padFlash[index] = Date()
            case .keyOn:
                lastKeyboardActivity = Date()
            case let .control(c, v):
                controls[c.rawValue] = v
            case let .padLearned(slot, _):
                if learnProgress != nil { learnProgress = slot + 1 }
                padFlash[slot] = Date()
            case .padLearnFinished:
                learnProgress = nil
                learningSlot = nil
                midiSettings = midi.withRouter { $0.settings }
                save()
            case .ccLearned:
                learningControl = nil
                midiSettings = midi.withRouter { $0.settings }
                save()
            case .reportingDetected:
                midiSettings = midi.withRouter { $0.settings }
            default:
                break
            }
        }
    }

    func learnAllPads() {
        learnProgress = 0
        midi.withRouter { $0.startLearningAllPads() }
    }

    func learnPad(_ slot: Int) {
        learningSlot = slot
        midi.withRouter { $0.startLearningPad(slot) }
    }

    func learnControl(_ c: Control) {
        learningControl = c
        midi.withRouter { $0.startLearningController(for: c) }
    }

    func cancelLearn() {
        learnProgress = nil; learningSlot = nil; learningControl = nil
        midi.withRouter { $0.cancelLearn() }
    }

    func updateMIDI(_ change: (inout MIDISettings) -> Void) {
        var s = midi.withRouter { $0.settings }
        change(&s)
        midi.withRouter { $0.settings = s; $0.resetDetection() }
        midiSettings = s
        save()
    }

    func detected(_ controller: Int) -> ControlReporting {
        midi.withRouter { $0.detected(controller: controller) }
    }

    func chooseSource(_ id: MIDIUniqueID?) {
        midi.preferredSourceID = id
        save()
    }

    // MARK: Bash

    func enterBash() {
        panic()
        bashActive = true
        midi.bashMode = true
        engine.send(.bash(true))
        if let i = engine.patches.firstIndex(where: { $0.id == bashPatchID }) {
            engine.send(.patch(index: i))
        }
    }

    func exitBash() {
        bashActive = false
        midi.bashMode = false
        engine.send(.bash(false))
        engine.send(.patch(index: patchIndex))
    }

    func setBashSound(_ id: String) {
        bashPatchID = id
        if bashActive, let i = engine.patches.firstIndex(where: { $0.id == id }) { engine.send(.patch(index: i)) }
        save()
    }

    // MARK: Recording

    var isRecording: Bool { recordingStart != nil }

    func toggleRecording() {
        if isRecording {
            audio.stopRecording()
            recordingStart = nil
            recordings.refresh()
        } else {
            let url = recordings.newURL()
            do {
                try audio.startRecording(to: url)
                recordingStart = Date()
            } catch {
                recordingStart = nil
            }
        }
    }
}
