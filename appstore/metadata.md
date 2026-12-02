# App Store metadata (draft)

Paste these into App Store Connect. Character limits are Apple's, and every field below fits
(`node appstore/check-metadata.mjs` counts them). Nothing here has been entered into App Store
Connect.

## App information

| Field | Value |
|---|---|
| Name (30) | Synthia |
| Subtitle (30) | Synth & drums for MIDI keys |
| Bundle ID | com.timdeacon.synthia |
| SKU | synthia-ios |
| Primary category | Music |
| Secondary category | Entertainment |
| Content rights | Contains no third-party content needing rights, other than the CC0 piano recordings (see below) |
| Age rating | 4+ (answer every question "None" or "No"; see below) |
| Made for Kids | No. Do not pick the Kids category |

If the name "Synthia" is already taken on the App Store, Connect will say so when you create
the app. A fallback that keeps the name is "Synthia – MIDI Synth". Changing the name is your
call.

## Version 1.0

### Promotional text (170)

<!-- field:promo -->
Play 18 hand-built sounds and seven drum kits on screen, or plug in your Bluetooth MIDI keyboard and pads. Works offline, with no account and no ads.
<!-- /field -->

### Description (4000)

<!-- field:description -->
Synthia turns your iPhone or iPad into a synth and drum box. Play it on the screen, or connect a Bluetooth or USB MIDI keyboard and it plays through your device's speaker or headphones.

PLAY
• 18 sounds in six styles: classical and easy listening, classic synth, funky, drum & bass, techno, and fun and strange.
• Seven pad kits to match: acoustic, orchestral, hand percussion, 808, techno, drum & bass and playroom.
• An arpeggiator, backing beats, four macro knobs and an octave shift.
• A recorder for keeping the good bits.

SOUNDS THAT RESPOND
The grand piano is a recorded Steinway B at three dynamics. Everything else is made live: electric piano and singing bowl from their real resonant modes, harp, clavinet and funk bass from modelled strings, and drums from modelled skins, bars and cymbals. Hit harder and the sound gets brighter, as it does on the real instrument.

CONNECT YOUR KEYBOARD
Pair a Bluetooth MIDI keyboard from inside the app, or plug one in over USB. Synthia learns your pads in one pass: hit each pad once and it knows them. Knobs and faders can be assigned the same way, and endless encoders are handled as well as faders. A built-in MIDI monitor shows exactly what your keyboard sends.

BASH MODE
One tap hands the whole screen to a small child. Every note is bent onto a scale so nothing sounds wrong, the volume is capped, held notes let go on their own, and getting out takes a three-second hold.

PRIVATE AND OFFLINE
Everything is built into the app, so it works with no internet connection. No account, no ads, no tracking, and no data collected.
<!-- /field -->

### Keywords (100, comma separated, no spaces)

<!-- field:keywords -->
midi,synthesizer,keyboard,drum,pads,bluetooth,piano,arpeggiator,beat,808,controller,techno,toddler
<!-- /field -->

Apple already indexes the app name and category, so "Synthia" and "music" are left out.

### What's New

Not shown for a first version.

### URLs

| Field | Value |
|---|---|
| Support URL | https://gustyforcast.github.io/Synthia/support.html |
| Privacy Policy URL | https://gustyforcast.github.io/Synthia/privacy.html |
| Marketing URL | Leave blank. The site's home page is the browser version, which talks about Android and other browsers. |

Both pages go live when this PR is merged and the Pages workflow deploys `main`. See
[README.md](README.md) for checking that.

### Copyright

`2026 Tim Deacon`. Hold this until the upstream licence is confirmed, because much of the
code is the original author's. If their licence requires it, credit them here too, for
example `2026 Tim Deacon, based on Synthia by <original author>`.

### Price

Free (AUD 0.00). Any paid tier or in-app purchase waits for the licence answer and your
decision.

## App Privacy

Answer **"No, we do not collect data from this app."** The label then reads
**Data Not Collected**. This holds because:

- settings are kept in local storage on the device and never sent anywhere;
- recordings stay in memory unless the user shares one through the iOS share sheet;
- MIDI from the keyboard is played and discarded;
- the app makes no network requests; all code, sounds and samples are bundled;
- there are no analytics, ads, crash reporters or third-party SDKs.

Tracking: **No**.

## Age rating answers

Apple's questionnaire, every answer:

- In-app controls (parental controls, age assurance): None
- Capabilities (unrestricted web access, user-generated content, messaging and chat,
  advertising): No
- Mature themes (violence, horror, profanity, mature or suggestive themes): None
- Medical or wellness topics: None
- Sexuality or nudity: None
- Gambling, contests, simulated gambling, loot boxes: None / No
- Alcohol, tobacco, drugs: None

Expected result: 4+.

## Export compliance

The app uses no encryption beyond what iOS provides. Answer **"None of the algorithms
mentioned above"**. The Info.plist key `ITSAppUsesNonExemptEncryption = NO` (added in the
iOS-to-main PR) makes Connect skip this question on each build.

## Credits for the piano recordings

The Steinway B recordings come from the Versilian Community Sample Library (CC0). No credit
is required; the README gives it anyway.
