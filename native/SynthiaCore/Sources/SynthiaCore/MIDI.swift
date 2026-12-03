import Foundation

/// A MIDI 1.0 channel message. Channels are 0...15.
public enum MIDIMessage: Equatable, Sendable {
    case noteOn(channel: Int, note: Int, velocity: Int)
    case noteOff(channel: Int, note: Int, velocity: Int)
    case controlChange(channel: Int, controller: Int, value: Int)
    case pitchBend(channel: Int, value: Int)          // 0...16383, centre 8192
    case programChange(channel: Int, program: Int)
    case channelPressure(channel: Int, value: Int)
    case polyPressure(channel: Int, note: Int, value: Int)

    public var channel: Int {
        switch self {
        case let .noteOn(c, _, _), let .noteOff(c, _, _), let .controlChange(c, _, _),
             let .pitchBend(c, _), let .programChange(c, _), let .channelPressure(c, _),
             let .polyPressure(c, _, _): c
        }
    }

    /// A line for the Monitor, e.g. "Ch 10  Note on  C2 (36)  vel 100".
    public var description: String {
        switch self {
        case let .noteOn(c, n, v): "Ch \(c + 1)  Note on  \(Music.name(n)) (\(n))  vel \(v)"
        case let .noteOff(c, n, v): "Ch \(c + 1)  Note off  \(Music.name(n)) (\(n))  vel \(v)"
        case let .controlChange(c, cc, v): "Ch \(c + 1)  CC \(cc)  value \(v)"
        case let .pitchBend(c, v): "Ch \(c + 1)  Pitch bend  \(v - 8192)"
        case let .programChange(c, p): "Ch \(c + 1)  Program \(p)"
        case let .channelPressure(c, v): "Ch \(c + 1)  Pressure  \(v)"
        case let .polyPressure(c, n, v): "Ch \(c + 1)  Pressure  \(Music.name(n))  \(v)"
        }
    }
}

/// Turns a byte stream into messages. Handles running status, skips system
/// exclusive, and lets real-time bytes pass through without breaking a message.
public struct MIDIParser {
    var status: UInt8 = 0
    var data: [UInt8] = []
    var inSysEx = false

    public init() {}

    static func dataLength(_ status: UInt8) -> Int {
        switch status & 0xF0 {
        case 0xC0, 0xD0: 1
        default: 2
        }
    }

    public mutating func feed(_ bytes: [UInt8]) -> [MIDIMessage] {
        var out: [MIDIMessage] = []
        for b in bytes { if let m = feed(b) { out.append(m) } }
        return out
    }

    public mutating func feed(_ byte: UInt8) -> MIDIMessage? {
        if byte >= 0xF8 { return nil }                       // real-time: ignore, keep state
        if byte == 0xF0 { inSysEx = true; return nil }
        if byte == 0xF7 { inSysEx = false; return nil }
        if inSysEx { return nil }
        if byte & 0x80 != 0 {
            if byte >= 0xF0 { status = 0; data.removeAll(keepingCapacity: true); return nil }  // system common: drop
            status = byte
            data.removeAll(keepingCapacity: true)
            return nil
        }
        guard status != 0 else { return nil }
        data.append(byte)
        guard data.count == MIDIParser.dataLength(status) else { return nil }
        let ch = Int(status & 0x0F)
        let d0 = Int(data[0])
        let d1 = data.count > 1 ? Int(data[1]) : 0
        data.removeAll(keepingCapacity: true)      // running status: keep `status`
        switch status & 0xF0 {
        case 0x90: return .noteOn(channel: ch, note: d0, velocity: d1)
        case 0x80: return .noteOff(channel: ch, note: d0, velocity: d1)
        case 0xB0: return .controlChange(channel: ch, controller: d0, value: d1)
        case 0xE0: return .pitchBend(channel: ch, value: d0 | (d1 << 7))
        case 0xC0: return .programChange(channel: ch, program: d0)
        case 0xD0: return .channelPressure(channel: ch, value: d0)
        case 0xA0: return .polyPressure(channel: ch, note: d0, value: d1)
        default: return nil
        }
    }
}

/// Where a pad lives on the hardware.
public struct PadAddress: Codable, Equatable, Hashable, Sendable {
    public var channel: Int
    public var note: Int
    public init(channel: Int, note: Int) { self.channel = channel; self.note = note }
}

public enum PadSplit: String, Codable, Sendable { case channel, noteRange }

/// How a knob or fader reports its position.
public enum ControlReporting: String, Codable, Sendable, CaseIterable {
    case auto, absolute, relative
}

public struct CCAssignment: Codable, Equatable, Sendable {
    public var controller: Int
    public var control: Control
    public var reporting: ControlReporting = .auto
    public init(controller: Int, control: Control, reporting: ControlReporting = .auto) {
        self.controller = controller; self.control = control; self.reporting = reporting
    }
}

/// Everything about how incoming MIDI is read. Saved by the app.
public struct MIDISettings: Codable, Equatable, Sendable {
    public var split: PadSplit = .channel
    /// 0-based; 9 is "channel 10".
    public var padChannel = 9
    public var firstPadNote = 36
    public var rangeLow = 36
    public var rangeHigh = 51
    /// Learned addresses for pads 1...16 (nil where not learned).
    public var learnedPads: [PadAddress?] = Array(repeating: nil, count: 16)
    /// Hit velocity for pads that only send a release.
    public var releaseOnlyVelocity: Float = 0.8
    public var assignments: [CCAssignment] = MIDISettings.smk37
    public var bendRange: Float = 2

    public init() {}

    /// Faders on CC 64–67 drive the macros; K1–K8 on CC 48–55 drive the rest.
    public static let smk37: [CCAssignment] = [
        CCAssignment(controller: 64, control: .tone),
        CCAssignment(controller: 65, control: .bite),
        CCAssignment(controller: 66, control: .space),
        CCAssignment(controller: 67, control: .echo),
        CCAssignment(controller: 48, control: .attack),
        CCAssignment(controller: 49, control: .release),
        CCAssignment(controller: 50, control: .sweep),
        CCAssignment(controller: 51, control: .wobbleRate),
        CCAssignment(controller: 52, control: .wobbleDepth),
        CCAssignment(controller: 53, control: .grit),
        CCAssignment(controller: 54, control: .width),
        CCAssignment(controller: 55, control: .volume),
    ]

    var learnedChannels: Set<Int> { Set(learnedPads.compactMap { $0?.channel }) }
}

/// What the router asks the app and engine to do.
public enum RouterEvent: Equatable, Sendable {
    case keyOn(note: Int, velocity: Float)
    case keyOff(note: Int)
    case pad(index: Int, velocity: Float)
    case control(Control, Float)
    case bend(semitones: Float)
    case mod(Float)
    case sustain(Bool)
    case padLearned(slot: Int, address: PadAddress)
    case padLearnFinished
    case ccLearned(control: Control, controller: Int)
    case reportingDetected(controller: Int, reporting: ControlReporting)
}

/// Reads MIDI messages and decides what each one means: a key, a pad, a knob,
/// or a step in Learn. Not thread-safe; call it from one thread.
public final class MIDIRouter {
    public var settings: MIDISettings
    /// Current control values, kept in step with the app so relative encoders
    /// move from where the on-screen knob is.
    public var controlValues: [Float] = Control.allCases.map(\.neutral)

    public enum LearnState: Equatable {
        case idle
        case allPads(next: Int)
        case onePad(slot: Int)
        case controller(Control)
    }
    public private(set) var learn: LearnState = .idle

    private var heldPads = Set<PadAddress>()
    private var detector: [Int: Detector] = [:]

    struct Detector {
        var seen: [Int] = []
        var messages = 0
        var decided: ControlReporting = .auto
        var offsetBinary = false
    }

    public init(settings: MIDISettings = MIDISettings()) {
        self.settings = settings
    }

    public func startLearningAllPads() {
        learn = .allPads(next: 0)
        settings.learnedPads = Array(repeating: nil, count: 16)
    }
    public func startLearningPad(_ slot: Int) { learn = .onePad(slot: slot) }
    public func startLearningController(for control: Control) { learn = .controller(control) }
    public func cancelLearn() { learn = .idle }

    /// The detected reporting style for a controller, for the mapping screen.
    public func detected(controller: Int) -> ControlReporting { detector[controller]?.decided ?? .auto }

    public func resetDetection() { detector.removeAll() }

    // MARK: Routing

    public func handle(_ m: MIDIMessage) -> [RouterEvent] {
        switch m {
        case let .noteOn(ch, note, vel) where vel > 0:
            return noteOn(ch, note, vel)
        case let .noteOn(ch, note, _), let .noteOff(ch, note, _):
            return noteOff(ch, note)
        case let .controlChange(ch, cc, value):
            return controlChange(ch, cc, value)
        case let .pitchBend(_, value):
            return [.bend(semitones: Float(value - 8192) / 8192 * settings.bendRange)]
        default:
            return []
        }
    }

    /// Which pad (0...15) a note is, or nil for a key.
    public func padIndex(channel: Int, note: Int) -> Int? {
        let addr = PadAddress(channel: channel, note: note)
        if let slot = settings.learnedPads.firstIndex(where: { $0 == addr }) { return slot }
        let learnedChannels = settings.learnedChannels
        if learnedChannels.contains(channel) {
            // On a learned pad channel, notes that weren't learned still count as
            // pads: fold them into the 16 slots.
            return ((note - settings.firstPadNote) % 16 + 16) % 16
        }
        switch settings.split {
        case .channel:
            guard channel == settings.padChannel else { return nil }
            return ((note - settings.firstPadNote) % 16 + 16) % 16
        case .noteRange:
            guard note >= settings.rangeLow && note <= settings.rangeHigh else { return nil }
            let i = note - settings.rangeLow
            return i < 16 ? i : nil
        }
    }

    private func learnNote(_ ch: Int, _ note: Int) -> [RouterEvent]? {
        let addr = PadAddress(channel: ch, note: note)
        switch learn {
        case let .allPads(next):
            if settings.learnedPads.contains(where: { $0 == addr }) { return [] }
            settings.learnedPads[next] = addr
            var events: [RouterEvent] = [.padLearned(slot: next, address: addr)]
            if next + 1 >= 16 {
                learn = .idle
                events.append(.padLearnFinished)
            } else {
                learn = .allPads(next: next + 1)
            }
            return events
        case let .onePad(slot):
            for i in 0..<16 where settings.learnedPads[i] == addr { settings.learnedPads[i] = nil }
            settings.learnedPads[slot] = addr
            learn = .idle
            return [.padLearned(slot: slot, address: addr), .padLearnFinished]
        default:
            return nil
        }
    }

    private func noteOn(_ ch: Int, _ note: Int, _ vel: Int) -> [RouterEvent] {
        if let e = learnNote(ch, note) {
            heldPads.insert(PadAddress(channel: ch, note: note))
            return e
        }
        if let pad = padIndex(channel: ch, note: note) {
            heldPads.insert(PadAddress(channel: ch, note: note))
            return [.pad(index: pad, velocity: Float(vel) / 127)]
        }
        return [.keyOn(note: note, velocity: Float(vel) / 127)]
    }

    private func noteOff(_ ch: Int, _ note: Int) -> [RouterEvent] {
        let addr = PadAddress(channel: ch, note: note)
        // Learn also listens to releases, for pads that only send those.
        if heldPads.contains(addr) == false, case .allPads = learn, let e = learnNote(ch, note) { return e }
        if heldPads.contains(addr) == false, case .onePad = learn, let e = learnNote(ch, note) { return e }
        if let pad = padIndex(channel: ch, note: note) {
            if heldPads.remove(addr) != nil { return [] }
            // A release for a pad nothing was holding didn't release anything:
            // it's a pad that only sends releases, so count it as a hit.
            return [.pad(index: pad, velocity: settings.releaseOnlyVelocity)]
        }
        return [.keyOff(note: note)]
    }

    private func controlChange(_ ch: Int, _ cc: Int, _ value: Int) -> [RouterEvent] {
        if case let .controller(control) = learn {
            settings.assignments.removeAll { $0.controller == cc || $0.control == control }
            settings.assignments.append(CCAssignment(controller: cc, control: control))
            detector[cc] = nil
            learn = .idle
            return [.ccLearned(control: control, controller: cc)]
        }
        if let a = settings.assignments.first(where: { $0.controller == cc }) {
            return mapped(a, value)
        }
        switch cc {
        case 1: return [.mod(Float(value) / 127)]
        case 64: return [.sustain(value >= 64)]
        default: return []
        }
    }

    private func mapped(_ a: CCAssignment, _ value: Int) -> [RouterEvent] {
        let cc = a.controller
        var d = detector[cc] ?? Detector()
        var events: [RouterEvent] = []
        var mode = a.reporting
        if mode == .auto {
            if d.decided == .auto {
                d.messages += 1
                if !d.seen.contains(value) && d.seen.count < 3 { d.seen.append(value) }
                if d.seen.count >= 3 {
                    d.decided = .absolute
                    events.append(.reportingDetected(controller: cc, reporting: .absolute))
                } else if d.messages >= 4 && d.seen.allSatisfy(MIDIRouter.looksRelative) {
                    d.decided = .relative
                    d.offsetBinary = d.seen.allSatisfy { $0 >= 49 && $0 <= 79 }
                    events.append(.reportingDetected(controller: cc, reporting: .relative))
                }
            }
            mode = d.decided
        }
        detector[cc] = d
        switch mode {
        case .auto:
            // Still ambiguous: hold the value rather than guess.
            return events
        case .absolute:
            let v = Float(value) / 127
            controlValues[a.control.rawValue] = v
            events.append(.control(a.control, v))
        case .relative:
            let delta: Int
            if d.offsetBinary || (a.reporting == .relative && value >= 49 && value <= 79 && value != 64) {
                delta = value - 64
            } else {
                delta = value < 64 ? value : value - 128
            }
            let v = clamp(controlValues[a.control.rawValue] + Float(delta) * 0.01, 0, 1)
            controlValues[a.control.rawValue] = v
            events.append(.control(a.control, v))
        }
        return events
    }

    /// Values an endless encoder sends for a click or two either way.
    static func looksRelative(_ v: Int) -> Bool {
        (v >= 1 && v <= 15) || (v >= 113 && v <= 127) || (v >= 49 && v <= 79 && v != 64)
    }
}
