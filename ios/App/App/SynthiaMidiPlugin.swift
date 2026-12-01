import Capacitor
import CoreAudioKit
import CoreMIDI
import UIKit

@objc(SynthiaMidiPlugin)
final class SynthiaMidiPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "SynthiaMidiPlugin"
    let jsName = "SynthiaMIDI"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "listDevices", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "connect", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "disconnect", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "showPairingUI", returnType: CAPPluginReturnPromise),
    ]

    private struct Source {
        let endpoint: MIDIEndpointRef
        let id: String
        let name: String
    }

    private var client = MIDIClientRef()
    private var input = MIDIPortRef()
    private var connected: Source?
    private var connectionToken: UInt?
    private var nextConnectionToken: UInt = 0

    override func load() {
        let result = MIDIClientCreateWithBlock("Synthia" as CFString, &client) { [weak self] _ in
            DispatchQueue.main.async { self?.checkConnectedSource() }
        }
        guard result == noErr else { return }

        MIDIInputPortCreateWithProtocol(client, "Keyboard" as CFString, ._1_0, &input) { [weak self] events, source in
            guard let source else { return }
            let token = UInt(bitPattern: source)
            var messages: [[UInt8]] = []
            withUnsafeMutablePointer(to: &messages) { buffer in
                MIDIEventListForEachEvent(events, { context, _, message in
                    guard let bytes = SynthiaMidiPlugin.bytes(from: message) else { return }
                    context?.assumingMemoryBound(to: [[UInt8]].self).pointee.append(bytes)
                }, buffer)
            }
            guard !messages.isEmpty else { return }
            let batch = messages

            DispatchQueue.main.async {
                guard let self, self.connectionToken == token else { return }
                self.sendMessages(batch)
            }
        }
    }

    deinit {
        if input != 0 { MIDIPortDispose(input) }
        if client != 0 { MIDIClientDispose(client) }
    }

    @objc func listDevices(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard self.input != 0 else {
                call.reject("The iOS MIDI input is unavailable.")
                return
            }
            call.resolve(["devices": self.sources().map { ["id": $0.id, "name": $0.name] }])
        }
    }

    @objc func connect(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard self.input != 0 else {
                call.reject("The iOS MIDI input is unavailable.")
                return
            }
            guard let id = call.getString("id"), let source = self.sources().first(where: { $0.id == id }) else {
                call.reject("That MIDI input is no longer available.")
                return
            }
            if self.connected?.endpoint != source.endpoint {
                self.nextConnectionToken += 1
                let token = self.nextConnectionToken
                let cookie = UnsafeMutableRawPointer(bitPattern: token)
                let result = MIDIPortConnectSource(self.input, source.endpoint, cookie)
                guard result == noErr else {
                    call.reject("Couldn’t open the MIDI input (\(result)).")
                    return
                }
                self.disconnectCurrent()
                self.connectionToken = token
            }

            self.connected = source
            self.sendStatus("connected", name: source.name)
            call.resolve()
        }
    }

    @objc func disconnect(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            self.disconnectCurrent()
            self.sendStatus("idle")
            call.resolve()
        }
    }

    @objc func showPairingUI(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard let presenter = self.bridge?.viewController, presenter.presentedViewController == nil else {
                call.reject("The Bluetooth pairing sheet is already open or unavailable.")
                return
            }
            let picker = BluetoothMIDIViewController()
            picker.onDismiss = { call.resolve() }
            let navigation = UINavigationController(rootViewController: picker)
            navigation.modalPresentationStyle = .pageSheet
            navigation.presentationController?.delegate = picker
            presenter.present(navigation, animated: true)
        }
    }

    private func sources() -> [Source] {
        (0..<MIDIGetNumberOfSources()).compactMap { index in
            let endpoint = MIDIGetSource(index)
            guard endpoint != 0 else { return nil }
            var offline: Int32 = 0
            MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyOffline, &offline)
            guard offline == 0 else { return nil }

            var id: MIDIUniqueID = 0
            guard MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &id) == noErr else { return nil }
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &name)
            let displayName = name.map { $0.takeRetainedValue() as String } ?? "MIDI input"
            return Source(endpoint: endpoint, id: "midi:\(id)", name: displayName)
        }
    }

    private func checkConnectedSource() {
        guard let connected, !sources().contains(where: { $0.endpoint == connected.endpoint }) else { return }
        disconnectCurrent()
        sendStatus("idle")
    }

    private func disconnectCurrent() {
        guard let connected else { return }
        MIDIPortDisconnectSource(input, connected.endpoint)
        self.connected = nil
        self.connectionToken = nil
    }

    private func sendStatus(_ status: String, name: String = "") {
        guard let data = try? JSONSerialization.data(withJSONObject: ["status": status, "name": name]),
              let json = String(data: data, encoding: .utf8) else { return }
        bridge?.eval(js: "window.__synthiaMidiStatus?.(\(json));")
    }

    private func sendMessages(_ messages: [[UInt8]]) {
        // One WebView call per packet batch, with one callback per MIDI message.
        bridge?.eval(js: "for (const message of \(messages)) window.__synthiaMidi?.(message);")
    }

    private static func bytes(from message: MIDIUniversalMessage) -> [UInt8]? {
        guard message.type == .channelVoice1 else { return nil }
        let voice = message.channelVoice1
        let status = UInt8(voice.status.rawValue << 4) | voice.channel
        switch voice.status {
        case .noteOff, .noteOn:
            return [status, voice.note.number, voice.note.velocity]
        case .polyPressure:
            return [status, voice.polyPressure.noteNumber, voice.polyPressure.pressure]
        case .controlChange:
            return [status, voice.controlChange.index, voice.controlChange.data]
        case .programChange:
            return [status, voice.program]
        case .channelPressure:
            return [status, voice.channelPressure]
        case .pitchBend:
            return [status, UInt8(voice.pitchBend & 0x7F), UInt8((voice.pitchBend >> 7) & 0x7F)]
        default:
            return nil
        }
    }
}

private final class BluetoothMIDIViewController: CABTMIDICentralViewController, UIAdaptivePresentationControllerDelegate {
    var onDismiss: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(done))
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true { finish() }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        finish()
    }

    @objc private func done() {
        dismiss(animated: true) { self.finish() }
    }

    private func finish() {
        let callback = onDismiss
        onDismiss = nil
        callback?()
    }
}
