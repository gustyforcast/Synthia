import CoreMIDI
import Foundation
import SynthiaCore

/// A MIDI source iOS can see.
struct MIDISource: Identifiable, Equatable {
    let id: MIDIUniqueID
    let name: String
    let endpoint: MIDIEndpointRef
}

/// CoreMIDI input. Connects to every source (or one chosen source), and
/// reconnects whenever the set of devices changes, so a keyboard that sleeps
/// and wakes comes back on its own.
///
/// Incoming messages go through the router on the MIDI thread and straight to
/// the engine, so notes never wait for the main thread. UI updates are posted
/// to the main thread separately.
final class MIDIConnection {
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var connected: [MIDIEndpointRef] = []
    private let lock = NSLock()
    private let router: MIDIRouter
    private let engine: SynthEngine

    /// nil means "all sources".
    var preferredSourceID: MIDIUniqueID? { didSet { reconnect() } }
    /// Applied to keys (not pads) before they reach the engine, in semitones.
    var transpose = 0
    var bashMode = false

    // Main-thread callbacks
    var onSourcesChanged: (([MIDISource], [MIDIUniqueID]) -> Void)?
    var onEvents: (([RouterEvent]) -> Void)?
    var onMonitor: ((String) -> Void)?
    var monitorEnabled = false

    init(router: MIDIRouter, engine: SynthEngine) {
        self.router = router
        self.engine = engine
        let status = MIDIClientCreateWithBlock("Synthia" as CFString, &client) { [weak self] notification in
            if notification.pointee.messageID == .msgSetupChanged {
                DispatchQueue.main.async { self?.reconnect() }
            }
        }
        guard status == noErr else { return }
        MIDIInputPortCreateWithProtocol(client, "Synthia In" as CFString, ._1_0, &port) { [weak self] list, _ in
            self?.receive(list)
        }
        reconnect()
    }

    deinit {
        if port != 0 { MIDIPortDispose(port) }
        if client != 0 { MIDIClientDispose(client) }
    }

    /// Changes router settings safely from the main thread.
    func withRouter<T>(_ body: (MIDIRouter) -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body(router)
    }

    static func sources() -> [MIDISource] {
        (0..<MIDIGetNumberOfSources()).compactMap { i in
            let ep = MIDIGetSource(i)
            guard ep != 0 else { return nil }
            var id: MIDIUniqueID = 0
            MIDIObjectGetIntegerProperty(ep, kMIDIPropertyUniqueID, &id)
            var cfName: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(ep, kMIDIPropertyDisplayName, &cfName)
            let name = (cfName?.takeRetainedValue() as String?) ?? "MIDI device"
            return MIDISource(id: id, name: name, endpoint: ep)
        }
    }

    func reconnect() {
        guard port != 0 else { return }
        for ep in connected { MIDIPortDisconnectSource(port, ep) }
        connected.removeAll()
        let all = MIDIConnection.sources()
        var ids: [MIDIUniqueID] = []
        for s in all where preferredSourceID == nil || s.id == preferredSourceID {
            if MIDIPortConnectSource(port, s.endpoint, nil) == noErr {
                connected.append(s.endpoint)
                ids.append(s.id)
            }
        }
        onSourcesChanged?(all, ids)
    }

    // MARK: Receiving (MIDI thread)

    private func receive(_ list: UnsafePointer<MIDIEventList>) {
        var messages: [MIDIMessage] = []
        for packet in list.unsafeSequence() {
            let count = Int(packet.pointee.wordCount)
            withUnsafeBytes(of: packet.pointee.words) { raw in
                let words = raw.bindMemory(to: UInt32.self)
                var i = 0
                while i < count {
                    let w = words[i]
                    let type = w >> 28
                    // Universal MIDI Packet sizes by message type.
                    let size: Int
                    switch type {
                    case 0x0, 0x1, 0x2: size = 1
                    case 0x3, 0x4: size = 2
                    default: size = type >= 0x5 ? 4 : 1
                    }
                    if type == 0x2 {
                        let status = UInt8((w >> 16) & 0xFF)
                        let d1 = UInt8((w >> 8) & 0x7F)
                        let d2 = UInt8(w & 0x7F)
                        var parser = MIDIParser()
                        let bytes: [UInt8] = (status & 0xF0 == 0xC0 || status & 0xF0 == 0xD0) ? [status, d1] : [status, d1, d2]
                        messages.append(contentsOf: parser.feed(bytes))
                    }
                    i += size
                }
            }
        }
        guard !messages.isEmpty else { return }

        var uiEvents: [RouterEvent] = []
        var monitorLines: [String] = []
        lock.lock()
        for m in messages {
            let events = router.handle(m)
            if monitorEnabled { monitorLines.append(m.description) }
            for e in events {
                switch e {
                case let .keyOn(note, velocity):
                    engine.send(.noteOn(note: note + transpose, velocity: velocity))
                    uiEvents.append(e)
                case let .keyOff(note):
                    engine.send(.noteOff(note: note + transpose))
                case let .pad(index, velocity):
                    if bashMode {
                        // In Bash mode the pads play scale notes too.
                        engine.send(.noteOn(note: 48 + index * 2, velocity: velocity))
                        let n = 48 + index * 2
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [engine] in
                            engine.send(.noteOff(note: n))
                        }
                    } else {
                        engine.send(.pad(index: index, velocity: velocity))
                    }
                    uiEvents.append(e)
                case let .control(control, value):
                    engine.send(.control(control, value))
                    uiEvents.append(e)
                case let .bend(semitones): engine.send(.bend(semitones: semitones))
                case let .mod(v): engine.send(.mod(v))
                case let .sustain(down): engine.send(.sustain(down))
                default:
                    uiEvents.append(e)
                }
            }
        }
        lock.unlock()

        if !uiEvents.isEmpty || !monitorLines.isEmpty {
            DispatchQueue.main.async { [weak self] in
                if !uiEvents.isEmpty { self?.onEvents?(uiEvents) }
                for line in monitorLines { self?.onMonitor?(line) }
            }
        }
    }
}
