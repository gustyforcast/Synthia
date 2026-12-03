import Foundation
import Synchronization

/// Messages from the app and the MIDI thread to the audio thread.
public enum Command: @unchecked Sendable {
    case noteOn(note: Int, velocity: Float)
    case noteOff(note: Int)
    case pad(index: Int, velocity: Float)
    case patch(index: Int)
    case kit(index: Int)
    case control(Control, Float)
    case bend(semitones: Float)
    case mod(Float)
    case sustain(Bool)
    case arp(enabled: Bool, mode: ArpMode, rate: ArpRate, octaves: Int)
    case hold(Bool)
    case beat(enabled: Bool, groove: Groove)
    case tempo(Float)
    case bash(Bool)
    case piano(PianoBank)
    case panic
}

/// Many producers, one consumer. Producers take a lock among themselves; the
/// audio thread only reads two atomics and never blocks.
public final class CommandQueue: @unchecked Sendable {
    private let capacity: Int
    private let storage: UnsafeMutablePointer<Command>
    private let head = Atomic<Int>(0)   // next slot to read
    private let tail = Atomic<Int>(0)   // next slot to write
    private let producerLock = Mutex(())

    public init(capacity: Int = 2048) {
        self.capacity = capacity
        storage = .allocate(capacity: capacity)
    }

    deinit {
        while pop() != nil {}
        storage.deallocate()
    }

    /// Returns false if the queue is full (the command is dropped).
    @discardableResult
    public func push(_ c: Command) -> Bool {
        producerLock.withLock { _ in
            let t = tail.load(ordering: .relaxed)
            let next = (t + 1) % capacity
            if next == head.load(ordering: .acquiring) { return false }
            (storage + t).initialize(to: c)
            tail.store(next, ordering: .releasing)
            return true
        }
    }

    /// Audio thread only.
    public func pop() -> Command? {
        let h = head.load(ordering: .relaxed)
        if h == tail.load(ordering: .acquiring) { return nil }
        let c = (storage + h).move()
        head.store((h + 1) % capacity, ordering: .releasing)
        return c
    }
}

/// The last couple of thousand output samples, for the display's scope.
public final class ScopeBuffer: @unchecked Sendable {
    public let size = 2048
    let data: UnsafeMutablePointer<Float>
    let writeIndex = Atomic<Int>(0)

    init() {
        data = .allocate(capacity: size)
        data.initialize(repeating: 0, count: size)
    }

    deinit { data.deallocate() }

    @inline(__always) func write(_ x: Float, at i: Int) { data[i] = x }

    /// Copies the newest `count` samples, oldest first. Torn reads are harmless here.
    public func snapshot(count: Int) -> [Float] {
        let n = min(count, size)
        let end = writeIndex.load(ordering: .relaxed)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            var idx = end - n + i
            if idx < 0 { idx += size }
            out[i] = data[idx % size]
        }
        return out
    }
}
