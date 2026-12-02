# Working on Synthia

Synthia is a browser synth and drum box for Bluetooth MIDI keyboards. The same
web app ships three ways: as a PWA (GitHub Pages), as an Android app
(`android/`, a WebView with native MIDI) and as an iOS app (`ios/`, Capacitor
with a CoreMIDI plugin). The current goal is getting the iOS app through App
Store review; improvements come after.

Read `README.md` for how the app works and `docs/IOS.md` for the iOS build.

## Ground rules

- Branch from `main` and open one draft pull request per piece of work. The
  owner merges every PR.
- Ask the owner before changing the licence or the app name, adding paid
  features or pricing, changing signing or CI, or submitting anything to App
  Store Connect.
- This repository is a fork of `cwale/Synthia` and has no licence file.
  Do not prepare a paid release until the upstream licence is confirmed.
- When you say something works, say how you checked it. Anything that needs
  Xcode or a device can't be checked in a cloud session: say so and give the
  exact commands to run on a Mac.
- The owner works from a phone or iPad. Give commands ready to paste, and
  prices in AUD.

## Checks

There is no build step for the web app. After changing anything under `js/`,
`css/`, `index.html` or the manifest, restamp the build or CI fails:

```sh
node tools/stamp.mjs
```

Then run what CI runs:

```sh
node tools/stamp.mjs --check
npm install && npx playwright install chromium
node tools/smoke-test.mjs
node tools/sound-check.mjs
```

Every new file under `js/` must also be listed in `sw.js`'s precache list.

## iOS

- Bundle ID `com.timdeacon.synthia`. The version (`MARKETING_VERSION`) and build
  number (`CURRENT_PROJECT_VERSION`) live in `ios/App/App.xcodeproj`. Raise the
  build number for every App Store Connect upload.
- `npm run ios:sync` copies the web app into `.ios-web/` and syncs it into the
  Xcode project. Run it after any web change, before building in Xcode.
- The web app knows it is inside the iOS app when
  `window.SynthiaNative.platform === 'ios'` (and `caps.native` in the hub).
  Don't show browser-only guidance there: no "Add to Home Screen", no Safari or
  Chrome advice, no links to the Android APK. App Review rejects apps that point
  to other platforms or look like a website in a wrapper.
- `AppDelegate` sets the audio session to `.playback` so the app sounds when the phone is on Silent. Keep it.
- The app collects no data and makes no network requests beyond its own bundled
  files. `ios/App/App/PrivacyInfo.xcprivacy` declares that; update it if that
  ever changes.
- Signing is set per machine in Xcode (Signing & Capabilities). No team ID is
  committed.
