# App Store submission pack

Everything needed to fill in App Store Connect for Synthia 1.0 on iPhone and iPad.
Nothing here has been submitted, and nothing should be until the upstream licence is
confirmed.

| File | What it is |
|---|---|
| [metadata.md](metadata.md) | Name, subtitle, description, keywords, URLs, category, age rating, privacy label answers |
| [review-notes.md](review-notes.md) | Notes for the reviewer: how to test with no MIDI keyboard |
| [screenshots/iphone-6.9/](screenshots/iphone-6.9/) | Five 1320 × 2868 screenshots (6.9" iPhone), JPEG |
| [screenshots/ipad-13/](screenshots/ipad-13/) | Five 2064 × 2752 screenshots (13" iPad), JPEG |
| [make-screenshots.mjs](make-screenshots.mjs) | Regenerates the screenshots |
| [check-metadata.mjs](check-metadata.mjs) | Checks every field against Apple's character limits |
| [../privacy.html](../privacy.html) | Privacy policy, served at https://gustyforcast.github.io/Synthia/privacy.html |
| [../support.html](../support.html) | Support page, served at https://gustyforcast.github.io/Synthia/support.html |

## Before submitting

1. **Licence.** Confirm the original project's licence or get the author's written
   permission. Update the copyright line in metadata.md to match.
2. **Publish the two pages.** After this PR merges, GitHub Pages must be on for the repo.
   On GitHub: **Settings › Pages › Source: GitHub Actions**, and **Actions** must be enabled
   for the fork (**Settings › Actions › General**). Then open both URLs above on your phone.
   They must load before you paste them into App Store Connect.
3. **The iOS PR is merged** with `ITSAppUsesNonExemptEncryption`, arm64 and the privacy
   manifest.
4. **Check these on a real iPhone**, because the cloud can't:
   - With the side switch on Silent, tap Tap to start and play a key. If there is no sound,
     a reviewer in Silent mode will reject the app as broken. The fix is to set the audio
     session to playback in the app; tell Claude and it will open a PR.
   - Make a recording, then try to share or save it from Settings › Audio.
   - Open Settings › About. It currently tells you to "Add to Home Screen" in Safari,
     which makes no sense in the App Store app and may be flagged.
   - Tap Pair and confirm the Bluetooth permission prompt appears then, with the text
     "Synthia connects to your Bluetooth MIDI keyboard."
5. **Screenshots.** Upload the five in each folder: iPhone ones under the 6.9" display,
   iPad ones under the 13" display. Apple scales them down for smaller devices.

## Regenerating the screenshots

The screenshots are renders of the bundled web app with the iOS shell's bridge in place, so
the screens match what the app shows (for example "Running in the native shell" on the
Keyboard screen). They have no iOS status bar, which Apple accepts.

On your Mac, from the repository root, on a branch that has the iOS app:

```sh
npm ci
npx playwright install chromium
node appstore/make-screenshots.mjs
```

### From the iOS Simulator instead

If you prefer real device captures, which include the status bar:

```sh
npm ci
npm run ios:sync
xcrun simctl boot "iPhone 16 Pro Max"
xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
npm run ios:open
```

In Xcode, pick the **App** scheme and the **iPhone 16 Pro Max** simulator, press Run, set
up each screen, then for each one:

```sh
xcrun simctl io booted screenshot ~/Desktop/synthia-iphone-1.png
```

For the iPad, repeat with `"iPad Pro 13-inch (M4)"`. `xcrun simctl list devices` shows the
exact simulator names your Xcode has.
