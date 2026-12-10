# Synthia (native)

A native SwiftUI rewrite of Synthia, with the "Instrument" look. The rewrite is written from [SPEC.md](SPEC.md), a plain-English description of what the app does, and not from the JavaScript.

It uses the bundle id `com.timdeacon.synthia`, so it replaces the earlier Capacitor test build on your device and becomes the next version of the same App Store app. Version 1.0, build 2. Raise the build number for every upload.

## Credit

Based on [Synthia](https://github.com/cwale/Synthia) by cwale, used with permission.

## Layout

- `SynthiaCore/` is a Swift package with the sound engine, the MIDI rules, the arpeggiator and the beat. It has no UI and runs its tests on a Mac or on Linux.
- `App/Synthia/` is the iPhone and iPad app: the audio host, CoreMIDI and Bluetooth MIDI, recording, and the screens.
- `project.yml` describes the Xcode project for [XcodeGen](https://github.com/yonaskolb/XcodeGen). The `.xcodeproj` is generated and is not committed.
- The grand piano uses the CC0 Versilian Community Sample Library recordings in `../samples/piano`.

## Build and run on your Mac

You need Xcode 16 or later and Homebrew.

```sh
brew install xcodegen
cd ~/path/to/Synthia            # your clone of the repo
git fetch origin
git checkout claude/project-thread-etl4n3
cd native
xcodegen generate
open Synthia.xcodeproj
```

In Xcode:

1. Click the Synthia project in the sidebar, then the Synthia target, then **Signing & Capabilities**, and pick your team.
2. Plug in your iPhone or iPad (or pick a simulator) from the device menu at the top.
3. Press **⌘R**.

A simulator plays sound but has no Bluetooth MIDI, so use a real device to test a keyboard.

## Test the sound engine

```sh
cd native/SynthiaCore
swift test
```

This runs the 28 tests. They check that every sound starts and ends, stays in tune, doesn't clip, gets brighter when played harder, and that the MIDI, arpeggiator, beat and Bash rules work. It takes about a minute and a half.

If you change `project.yml` or add files, run `xcodegen generate` again.
