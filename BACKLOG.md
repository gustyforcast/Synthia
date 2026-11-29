# Synthia backlog

The UI review used `main` at [`f7d160e`](https://github.com/gustyforcast/Synthia/commit/f7d160eb02e9a5f9cb2db4200a59cd3a2a82f237).

## P1

- [ ] **Keep recordings after reload.** Store completed takes on the device. Show playback and Save or Share when a take is ready, and report failed or discarded takes accurately.
- [x] **Make Bash exit accessible.** Keep the three-second pointer guard, support keyboard holds and guarded activation without a pointer, provide a persistent exit instruction, and isolate focus from Play.
- [x] **Enforce Bash limits in the shared app.** Keep the master volume cap active through subsequent changes and ignore performance controls that can bypass Bash settings.
- [x] **Fix keyboard navigation.** Keep focused controls and dialog interactions separate from instrument shortcuts. Move focus into sheets, contain it while open, and restore it on dismissal.
- [ ] **Verify Bash on a device.** Exercise the gain cap and auto-release with a physical MIDI controller. Verify the guarded exit with VoiceOver.

## P2

- [ ] **Make the phone header and captions readable.** Show a visible Bash label and usable connection status at narrow widths. Improve secondary caption size and contrast, and verify zoom and playing gestures together.
- [x] **Preserve Play settings across Bash.** Return to the active Play sound with the same knob and arpeggiator settings.
- [ ] **Prototype iPhone Bluetooth MIDI.** Reuse the web UI and audio engine with a thin iOS shell. Verify pairing, explicit device selection, keys and pads, disconnect and reconnect, and recovery from an audio interruption on an iPhone.
