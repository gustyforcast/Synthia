# Synthia for iPhone and iPad: feature spec

This spec is the only source for the native Swift app. It describes behaviour
in plain words. The Swift code is written from this spec and from public
references (the MIDI 1.0 and BLE-MIDI specifications, Apple's documentation and
standard DSP textbooks). It is not written from the web app's JavaScript, and no
code, preset table or wording from the web app is translated into it.

The only file reused from the web app's repository is the piano recordings in
`samples/piano/`. They come from the Versilian Community Sample Library and are
public domain (CC0).

## 1. What the app is

A synth and drum box for a Bluetooth MIDI keyboard. You play the keyboard and the
sound comes out of the iPhone or iPad. The screen is mostly for choosing and
shaping sounds. It can also be played directly with the pads and an optional
on-screen keyboard.

Bash mode hands the whole screen to a small child.

## 2. Sounds

There are six styles with three sounds each:

| Style | Sounds |
|---|---|
| Keys & Strings | Grand Piano, Tine Piano, Harp |
| Classic Synth | Saw Lead, Soft Pad, Round Bass |
| Funk | Clav, Organ, Slap Bass |
| Drum & Bass | Growl Bass, Wobble, Air Choir |
| Techno | Acid Bass, Chord Stab, Rave Lead |
| Odd | Reverse Piano, Glass Bowl, Bit Crusher |

- **Grand Piano** plays the recorded piano. It picks the nearest recorded note,
  shifts its pitch, and picks the recording dynamic from the key velocity.
- **Reverse Piano** plays the same recordings with a swelling envelope so the
  note fades in rather than striking.
- Struck and plucked sounds (Tine Piano, Harp, Clav, Slap Bass, Glass Bowl) are
  built from physical models. A plucked string is a delay line that loses energy.
  A struck bar or bowl is a few decaying sine partials at the object's mode
  ratios.
- The other sounds are subtractive or FM synthesis.
- Velocity changes brightness as well as volume on every acoustic-style sound.
- Each sound may be polyphonic or mono with glide.

Bash mode has its own gentle sounds that the picker does not show: Music Box,
Marimba, Bells, Toy Piano, Kalimba and Soft Pad.

## 3. Pad kits

There are 16 pads and seven kits: Acoustic, Orchestral, Hand Percussion, 808,
Techno, Drum & Bass and Playroom. Every drum is synthesised. A kit assigns each
pad a drum voice with its own tuning, decay and tone.

The drum voices are kick, snare, clap, rimshot, closed hat, open hat, pedal hat,
crash, ride, ride bell, tom, cowbell, shaker, tambourine, conga, bongo, timpani,
triangle, woodblock and a few playful one-shots.

A closed or pedal hat cuts off an open hat that is still ringing.

A kit can be chosen on its own, or follow the sound's style.

## 4. Performance controls

- **Four macro knobs**: Tone (filter brightness), Bite (resonance and edge),
  Space (reverb) and Echo (tempo-synced ping-pong delay).
- **Eight more sound controls** can be reached from MIDI CCs: Attack, Release,
  Sweep (filter envelope amount), Wobble Rate, Wobble Depth, Grit (drive),
  Width (stereo spread) and Volume.
- **Arpeggiator**: Up, Down, Up-Down and As Played, at 1/4, 1/8, 1/8 triplet or
  1/16 notes, over one or two octaves.
- **Hold**: notes keep playing after the keys are released, until the next
  chord is played.
- **Beat**: seven backing drum patterns played on the current kit at the current
  tempo: Boom Bap, Four on the Floor, Rock, Shuffle, Bossa, Clap Along and Half
  Time.
- **Tempo**: 60 to 180 BPM, set with a stepper or by tapping.
- One clock drives the arpeggiator and the beat so that they can never drift
  apart.
- **Octave shift**: −3 to +3, which applies to the on-screen keys and to the
  hardware keyboard.
- **Pitch bend** covers ±2 semitones. The mod wheel adds vibrato. The sustain
  pedal (CC64) holds notes unless CC64 has been mapped to a control.
- **Panic** silences everything at once.

## 5. Mix and safety

- Effects run in this order: drive, then filter (per voice), then chorus, delay
  and reverb sends, then a master limiter.
- The limiter stops dense chords from ever clipping the output.

## 6. MIDI

- **Connect**: list the MIDI sources iOS can see and connect to one or all of
  them. The app also opens Apple's Bluetooth MIDI pairing screen.
- The app reconnects to the last keyboard when it reappears.
- **Keys vs pads** are told apart by MIDI channel (the default is pads on
  channel 10). There is also a note-range mode.
- **Learn my pads**: hit each of the 16 pads in order and the app records which
  channel and note each one sends.
- **Fix one pad**: tap a slot, then hit the pad that belongs there.
- After Learn, any note on a learned pad channel counts as a pad, even if its
  note number was not learned.
- **Pads that send no velocity**: some pads send only a release (note-on with
  velocity 0, or a note-off). If a release arrives on the pad channel for a note
  that is not being held, it is treated as a hit at a set velocity.
- **Knobs and faders**: map any CC to any of the 12 controls, with Learn.
  - Defaults for the M-VAVE SMK-37: faders on CC 64–67 drive the four macros,
    and knobs K1–K8 on CC 48–55 drive the eight sound controls.
  - Endless encoders and faders are detected from what they send. A control is
    treated as absolute by default. It is treated as relative only after it has
    sent at most two distinct values over several messages. Until then the value
    is held rather than jumping. The mode can be forced either way.
- **Monitor**: a scrolling list of incoming messages with their channel and
  note or CC.

## 7. Recording

- Rec captures the master output to an .m4a file in the app's Recordings list.
  The recordings are also visible in the Files app.
- Each recording can be played back, shared, renamed or deleted.

## 8. Bash mode

- Sixteen large round buttons in four rows of four.
- Notes run from C3 upward on a major pentatonic scale, lowest at the bottom
  left. Each of the five pitch classes has its own colour.
- Notes from the hardware keyboard are bent onto the same scale.
- Volume is capped, treble is softened, and every note releases itself after a
  few seconds.
- On entering Bash mode, a parent sheet suggests turning on Guided Access and
  explains how.
- To leave, hold the small exit control at the top right for four seconds, then
  tap "Leave Bash?" within three seconds. The child's screen shows no text.

## 9. Screens (the Instrument look)

**Materials**: Graphite (dark) or Aluminium (light), with a fine grain,
engraved-style labels and an amber OLED display. The finish setting is Auto
(follows the system appearance), Graphite or Aluminium.

**Phone play screen, from top to bottom:**
1. Status strip: the connection (green, or red "No keyboard · Connect"),
   Rec ("● 0:12" while recording), Bash, and Settings.
2. OLED display:
   - The patch name, between previous and next chevrons. A horizontal swipe on
     the display also changes the sound.
   - The style line is a button ("TECHNO ▾") that opens the sound browser.
   - The BPM is a button that opens a tempo stepper with tap-tempo.
   - A live waveform scope.
   - A sound-off indicator when audio is not running.
3. Pads in a 3 × 4 grid. Bank A shows pads 1–12 and bank B shows pads 5–16.
4. Four knobs, about 72pt.
5. Function row, 48pt tall: Arp, Hold, Beat, Keys, Oct − and Oct +. When a
   toggle is on, it turns amber with dark text.
6. On-screen keys: hidden by default. They show automatically when no keyboard
   is connected, and can be turned on with Keys.

**iPad (landscape)**: pads on the left, the display, knobs and function row on
the right, and keys along the bottom.

**Sound browser**: a sheet with styles as sections and sounds as rows. Each row
has a star for favourites, and favourites are listed first.

**Accessibility**:
- Every touch target is at least 44 × 44pt, and labels are at least 11pt and
  scale with Dynamic Type. The one exception is the black keys of the phone's
  on-screen keyboard, which keep piano proportions (about 32pt wide). The
  on-screen keys are optional because the hardware keyboard is the main way
  to play.
- On-screen pads play at a fixed velocity. Tap position does not change it.
- Knobs are adjustable with VoiceOver and announce, for example, "Tone, 72
  percent".
- Bash buttons announce their note names.
- State is never shown by colour alone.

**Haptics**: a light tap on each pad hit.

## 10. Audio behaviour on iOS

- The audio session category is playback, so sound plays with the Silent switch
  on and continues with the screen locked (background audio).
- The app asks for a 5 ms I/O buffer and shows the measured output latency in
  Settings.
- It recovers after interruptions such as phone calls, and after route changes
  such as plugging in headphones.

## 11. Not in the first version

- MIDI output to the keyboard's pad lights
- Pad aftertouch
- An Audio Unit version for GarageBand
