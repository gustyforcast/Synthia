# Synthia for iPhone and iPad

The iOS prototype packages the shared Synthia web app and its piano samples in a Capacitor app. A Swift plugin connects physical keyboards through CoreMIDI. The app runs from its bundled assets and supports foreground play.

## Run in Xcode

Use a Mac with Xcode 16 or newer and Node.js 20 or newer. The app targets iOS and iPadOS 15.4 or newer. The project uses Swift Package Manager.

1. Run these commands from the repository root.

   ```sh
   npm ci
   npm run ios:sync
   npm run ios:open
   ```

2. Choose the **App** scheme and an iPhone simulator, then click **Run**. The on-screen keys, pads, sounds, and Bash mode are available without a keyboard.
3. To run on an iPhone, select your team under **App → Signing & Capabilities** and choose the device as the run destination. The prototype bundle ID is `com.timdeacon.synthia`. Use a bundle ID registered to your team if Xcode requires one.

Run `npm run ios:sync` again after changing web assets. The command stages only the app's HTML, CSS, JavaScript, icons, samples, manifest, service worker, and version file.

## Connect a keyboard

1. On an iPhone or iPad, open Synthia, tap **Tap to start**, and open the **Keyboard** sheet.
2. Put the keyboard in Bluetooth MIDI pairing mode. Tap **Pair**, allow Bluetooth access when prompted, and select the keyboard in the system sheet. Tap **Done** if the sheet stays open.
3. Select the keyboard by name in Synthia. Refresh the inputs if the keyboard takes a moment to appear. Wired MIDI sources appear in the same list.
4. Play keys and pads. Use **Monitor** to verify the MIDI messages and **Mapping** if the pads need to be learned.

## Verify on a device

- Pair a Bluetooth MIDI keyboard and confirm that Synthia displays the selected input by name.
- Check notes, pads, sustain, pitch bend, and rapid playing. Power the keyboard off while holding a note and check that the app silences it. Power the keyboard on, then refresh and reconnect.
- Test headphone changes and backgrounding or interrupting the app. Confirm audio resumes on returning to Play.
- Test a first launch offline and select Grand Piano to verify the packaged samples.

The simulator is suitable for launching the app and testing the on-screen instrument. Bluetooth pairing, timing, and reconnect need a physical device. Background playback and distribution signing are outside this prototype.

## How the bridge works

`SynthiaViewController.swift` registers the local Capacitor plugin and installs `window.SynthiaNative` before the web app starts. `SynthiaMidiPlugin.swift` lists CoreMIDI sources by stable unique ID, presents Apple's Bluetooth MIDI sheet, and forwards MIDI 1.0 channel messages through the existing `window.__synthiaMidi` callback. When the selected source disappears, the plugin reports idle so the shared app can release held notes.

## Before an App Store upload

- Raise **Build** (`CURRENT_PROJECT_VERSION`) under **App → General** for every upload, and **Version** (`MARKETING_VERSION`) for every release.
- `Info.plist` declares `ITSAppUsesNonExemptEncryption = NO`, so uploads don't ask about export compliance. The app uses no encryption of its own.
- `App/PrivacyInfo.xcprivacy` declares no tracking and no data collected. In App Store Connect the matching privacy answer is **Data Not Collected**. Check **Product → Archive**, then **Generate Privacy Report** in the Organizer, before each submission.
- Inside the app, the web code hides its browser-only guidance (Add to Home Screen, Safari and Android advice). `tools/smoke-test.mjs` fails if any of it comes back.
- `AppDelegate` sets the audio session to `.playback` at launch, so Synthia plays with the Ring/Silent switch on Silent. Check this on a device before each submission.
