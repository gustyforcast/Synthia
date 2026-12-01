import Capacitor
import WebKit

final class SynthiaViewController: CAPBridgeViewController {
    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(SynthiaMidiPlugin())
        let script = WKUserScript(source: """
            window.SynthiaNative = {
                platform: 'ios',
                listDevices: async () => (await window.Capacitor.Plugins.SynthiaMIDI.listDevices()).devices,
                connect: id => window.Capacitor.Plugins.SynthiaMIDI.connect({ id }),
                disconnect: () => window.Capacitor.Plugins.SynthiaMIDI.disconnect(),
                showPairingUI: () => window.Capacitor.Plugins.SynthiaMIDI.showPairingUI(),
            };
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        webView?.configuration.userContentController.addUserScript(script)
    }
}
