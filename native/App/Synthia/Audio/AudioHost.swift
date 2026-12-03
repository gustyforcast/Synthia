import AVFoundation
import SynthiaCore

/// Runs the sound engine on AVAudioEngine.
///
/// The session is "playback", so Synthia plays with the Silent switch on and
/// keeps playing with the screen locked (the app declares background audio).
final class AudioHost: NSObject {
    let engine: SynthEngine
    private let av = AVAudioEngine()
    private var source: AVAudioSourceNode!
    private var recordingFile: AVAudioFile?
    private let recordLock = NSLock()

    /// Called on the main thread when running state changes.
    var onStateChange: ((Bool) -> Void)?

    private(set) var isRunning = false
    var sampleRate: Double { AVAudioSession.sharedInstance().sampleRate }

    /// Output latency in milliseconds: I/O buffer plus the route's own delay.
    var latencyMs: Double {
        let s = AVAudioSession.sharedInstance()
        return (s.ioBufferDuration + s.outputLatency) * 1000
    }

    init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setPreferredIOBufferDuration(0.005)
        try? session.setActive(true)
        let rate = session.sampleRate > 0 ? session.sampleRate : 48_000
        engine = SynthEngine(sampleRate: Float(rate), maxFrames: 4096)
        super.init()

        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        let core = engine
        source = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let lp = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let rp = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) ?? lp : lp
            core.render(frames: Int(frameCount), left: lp, right: rp)
            return noErr
        }
        av.attach(source)
        av.connect(source, to: av.mainMixerNode, format: format)
        av.mainMixerNode.outputVolume = 1

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(interrupted(_:)),
                       name: AVAudioSession.interruptionNotification, object: session)
        nc.addObserver(self, selector: #selector(routeChanged(_:)),
                       name: AVAudioSession.routeChangeNotification, object: session)
        nc.addObserver(self, selector: #selector(mediaReset(_:)),
                       name: AVAudioSession.mediaServicesWereResetNotification, object: session)
        nc.addObserver(self, selector: #selector(configChanged(_:)),
                       name: .AVAudioEngineConfigurationChange, object: av)
    }

    @discardableResult
    func start() -> Bool {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            if !av.isRunning {
                av.prepare()
                try av.start()
            }
            setRunning(true)
            return true
        } catch {
            setRunning(false)
            return false
        }
    }

    private func setRunning(_ on: Bool) {
        isRunning = on
        let cb = onStateChange
        DispatchQueue.main.async { cb?(on) }
    }

    @objc private func interrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            engine.send(.panic)
            setRunning(false)
        case .ended:
            start()
        @unknown default:
            break
        }
    }

    @objc private func routeChanged(_ note: Notification) {
        // Headphones out: silence held notes rather than blast the speaker.
        if let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
           AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable {
            engine.send(.panic)
        }
        if !av.isRunning { start() }
    }

    @objc private func configChanged(_ note: Notification) {
        start()
    }

    @objc private func mediaReset(_ note: Notification) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        start()
    }

    // MARK: Recording

    /// Starts writing the master output to an .m4a file.
    func startRecording(to url: URL) throws {
        let mixer = av.mainMixerNode
        let format = mixer.outputFormat(forBus: 0)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 256_000,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings,
                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        recordLock.lock(); recordingFile = file; recordLock.unlock()
        mixer.removeTap(onBus: 0)
        mixer.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.recordLock.lock()
            defer { self.recordLock.unlock() }
            try? self.recordingFile?.write(from: buffer)
        }
    }

    func stopRecording() {
        av.mainMixerNode.removeTap(onBus: 0)
        recordLock.lock()
        recordingFile = nil   // closing the file finishes it
        recordLock.unlock()
    }
}
