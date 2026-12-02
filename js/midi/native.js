/* Bridge to a native shell (see docs/IOS.md).

   The contract, deliberately tiny so the Swift/Kotlin side stays short:

     window.SynthiaNative = {
       platform?: 'android'|'ios',
       listDevices(): Promise<Array<{id, name}>>,
       connect(id): Promise<void>,
       disconnect(): Promise<void>,
       showPairingUI?(): Promise<void>,   // resolves when the iOS pairing sheet dismisses
     }

   The shell pushes incoming MIDI by calling, on every message:

     window.__synthiaMidi([status, data1, data2])

   ...and reports connection changes with:

     window.__synthiaMidiStatus({ status: 'connected'|'idle'|'error', name })

   Both globals are installed by this module, so the shell only has to call
   them. Everything else in the app is identical across platforms. */

export class NativeMidiTransport {
  constructor() {
    this.kind = 'native';
    this.label = 'Native bridge';
    this.status = 'idle';
    this.onMessage = null;
    this.onStatus = null;
    this._name = '';

    window.__synthiaMidi = (bytes) => {
      if (!bytes || !bytes.length) return;
      if (this.isIOS && this.status !== 'connected') return;
      this.onMessage?.(Array.from(bytes), performance.now());
    };

    window.__synthiaMidiStatus = (info = {}) => {
      this.status = info.status || 'connected';
      this._name = info.name || this._name;
      if (this.isIOS && (this.status === 'idle' || this.status === 'error')) {
        this._name = '';
        this._id = '';
      }
      this.onStatus?.({ kind: this.kind, status: this.status, detail: '', name: this._name });
    };
  }

  get available() {
    return !!window.SynthiaNative;
  }

  get isIOS() {
    return window.SynthiaNative?.platform === 'ios';
  }

  get deviceName() {
    return this._name;
  }

  get deviceId() {
    return this._id || '';
  }

  async listDevices() {
    if (!this.available) return [];
    try {
      return (await window.SynthiaNative.listDevices()) || [];
    } catch (err) {
      if (this.isIOS) throw err;
      return [];
    }
  }

  /** Opens the OS Bluetooth-MIDI pairing sheet, if the shell provides one. */
  async showPairingUI() {
    if (typeof window.SynthiaNative?.showPairingUI !== 'function') return false;
    try {
      await window.SynthiaNative.showPairingUI();
      return true;
    } catch {
      return false;
    }
  }

  /** The device the shell last connected to, if it remembers one. */
  get rememberedId() {
    try {
      return window.SynthiaNative?.rememberedId?.() || null;
    } catch {
      return null;
    }
  }

  async connect({ deviceId } = {}) {
    if (!this.available) throw new Error('No native MIDI bridge in this build.');
    if (this.isIOS) return this._connectIOS(deviceId);
    this.status = 'connecting';
    this.onStatus?.({ kind: this.kind, status: 'connecting', detail: '', name: this._name });

    /* A shell id ("ble:<address>", "midi:<n>") can be opened directly, with no
       scan: that is what makes reconnecting at launch quick. Without one, use
       whatever the shell remembers, and only then go looking. */
    const known = /^(ble|midi):/.test(deviceId || '') ? deviceId : this.rememberedId;
    if (known) {
      await window.SynthiaNative.connect(known);
      this._id = known;
      this.status = 'connected';
      this.onStatus?.({ kind: this.kind, status: 'connected', detail: '', name: this._name });
      return { id: known, name: this._name };
    }

    const devices = await this.listDevices();
    const target = devices.find((d) => d.id === deviceId) || devices[0];
    if (!target) {
      this.status = 'waiting';
      this.onStatus?.({ kind: this.kind, status: 'waiting', detail: 'No MIDI devices', name: '' });
      return null;
    }
    await window.SynthiaNative.connect(target.id);
    this._id = target.id;
    this._name = target.name;
    this.status = 'connected';
    this.onStatus?.({ kind: this.kind, status: 'connected', detail: '', name: this._name });
    return target;
  }

  async _connectIOS(deviceId) {
    if (!/^midi:-?\d+$/.test(deviceId || '') || this.status === 'connecting') return null;

    const wasConnected = this.status === 'connected';
    const previousId = this._id;
    this.status = 'connecting';
    this.onStatus?.({ kind: this.kind, status: this.status, detail: '', name: this._name });
    try {
      await window.SynthiaNative.connect(deviceId);
    } catch (err) {
      // A failed replacement leaves the current source open. An idle callback
      // during the request means that source was removed in the meantime.
      if (this.status === 'connecting') {
        this.status = wasConnected ? 'connected' : 'error';
        this.onStatus?.({ kind: this.kind, status: this.status, detail: err?.message || '', name: this._name });
      }
      return null;
    }

    if (this.status !== 'connected' && this.status !== 'connecting') return null;
    this._id = deviceId;
    if (this.status === 'connecting' && previousId !== deviceId) this._name = '';
    this.status = 'connected';
    this.onStatus?.({ kind: this.kind, status: this.status, detail: '', name: this._name });
    return { id: deviceId, name: this._name };
  }

  disconnect() {
    try {
      const pending = window.SynthiaNative?.disconnect?.();
      if (this.isIOS) pending?.catch(() => {});
    } catch {
      /* ignore */
    }
    this.status = 'idle';
    if (this.isIOS) {
      this._name = '';
      this._id = '';
    }
    this.onStatus?.({ kind: this.kind, status: 'idle', detail: '', name: '' });
  }
}
