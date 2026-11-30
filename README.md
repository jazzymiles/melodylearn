# MelodyLearn

macOS Flutter studio (**Easy Melody Learn** on the Mac App Store) for practicing piano from MusicXML (`.musicxml`, `.xml`), compressed `.mxl`, and Standard MIDI (`.mid`, `.midi`) scores, with a built-in Grand Staff sight-reading trainer.

![1-line score practice](docs/screenshots/practice.png)

| 2-line Sheet View & draggable A–B loop | Full-space Piano Roll |
| --- | --- |
| ![2-line Sheet View and loop](docs/screenshots/sheet-loop.png) | ![Full-space Piano Roll](docs/screenshots/piano-roll.png) |
| **Flow, Tempo Ladder & split Piano Roll** | **Dark theme & Focus mode** |
| ![Tempo, Flow and split Piano Roll](docs/screenshots/tempo.png) | ![Dark Focus mode](docs/screenshots/focus-dark.png) |

## Features

- **Score & MIDI import:** Open MusicXML (`.musicxml`, `.xml`), `.mxl`, and Standard MIDI (`.mid`, `.midi`) files via file picker (`⌘O`), Finder *Open With*, or drag-and-drop, with smart Piano/Keys part and track selection by default, interactive hand split point, multi-track General MIDI backing ensemble (including channel-10 percussion), MusicXML `<fingering>` (`1–5`) engraving, and three bundled practice scores. See [score credits](docs/ASSETS.md).
- **Practice, accompaniment & loops:** Step-by-step **Wait** mode, real-time **Flow ("Go in tempo")** mode with full automatic non-selected-hand accompaniment (including intro/outro measures, ornaments, and full note durations) plus a one-click **accompaniment mute** toggle, **Listen** mode, right/left/both-hand selection, directly draggable **A–B loop handles** on both the staff and the measure strip, automatic **Tempo Ladder** (`+4 BPM` after clean passes), woodblock metronome, and 1-bar count-in.
- **Flexible reading views & two-way canvas drag:** Switch cleanly from the unified **View** menu between:
  - **1-line continuous ribbon** with ~76% forward lookahead and a pinned clef/key-signature overlay,
  - **2-line Sheet View** (`⌘L`) fitting bars cleanly to the window width with zero horizontal row jumps, automatic second-row vertical lookahead, and dynamic bar-count clamping as the window resizes,
  - **Piano Roll** (`⌘R`) either split beneath the 1-line staff or expanded to the full upper workspace when sheet notation is turned off, with uniform semitone columns aligned over the 88-key piano,
  - **Two-way mouse/trackpad dragging** across 1-line (horizontal), 2-line (vertical), and Piano Roll (vertical time scrub + horizontal 88-key pan) synchronized with playback position.
- **Hands-free MIDI & live Chord HUD:** Live **Chord & Inversion Detector** (`Cmaj7`, `G7/B`, `Am7` vs `C6`) as you hold keys, piano **Command Key** modifier (lowest key + `C..B` white keys with live keycap badges), and **MIDI Learn** (`CC` buttons) to rewind, change tempo, toggle loop, switch hands, or toggle metronome without touching the trackpad.
- **Sight-reading trainer 2.0:** Single notes, harmonic intervals, and triads across single clefs (treble, bass, alto, tenor) or two-hand **Grand Staff**, key signatures (`7♭`–`7♯`), 5 note-naming systems, MIDI range calibration, and adaptive weighting toward slower or missed positions.
- **Quiet Studio persistence & audio:** Automatic sandbox-safe session persistence (`~/Library/Application Support/MelodyLearn/`, restoring recent files, measure, tempo, loop, view state, and settings), unified `6 / 8 / 12 px` Quiet Studio geometry with stable right-aligned Focus toggle, USB MIDI (including sustain CC 64), Mac QWERTY keyboard (`A–L` / `W–P`, `Z/X` octave shift), curated General MIDI instrument presets on built-in `FluidR3_GM.sf2`, and custom `.sf2` SoundFont support.
- **Play through a DAW:** Select `MelodyLearn` as the MIDI input on a software instrument track and enable input monitoring. Turning off the built-in piano in MelodyLearn keeps MIDI notes and sustain flowing to the track.
- **Localization:** English, Russian, German, French, Italian, and Spanish (`en`, `ru`, `de`, `fr`, `it`, `es`).

![Grand Staff sight-reading trainer](docs/screenshots/trainer.png)

## Requirements

- macOS 12.0+
- Flutter 3.41.7 (Dart `^3.10.0`), Xcode, CocoaPods

## Run

```sh
flutter pub get
flutter run -d macos
```

## Build, Notarize & Verify

```sh
# Analyze, unit/widget/golden tests, Release macOS build, and native XCTests
./scripts/verify.sh

# Build Developer ID signed + Apple-notarized macOS app & distribution zip
./scripts/build_notarized_macos.sh
```

Notarized distribution artifacts are written to `build/distribution/MelodyLearn.app` and `build/distribution/MelodyLearn-<version>-build.<n>-macOS-<arch>.zip`.

For local Xcode signing overrides (`macos/MelodyLearn.xcworkspace`, scheme `MelodyLearn`), configure `macos/Runner/Configs/LocalSigning.xcconfig` (ignored by Git):

```xcconfig
DEVELOPMENT_TEAM = YOUR_TEAM_ID
PRODUCT_BUNDLE_IDENTIFIER = com.yourdomain.melodylearn
LOCAL_CODE_SIGN_IDENTITY = Apple Development
```

## Documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Localization](docs/LOCALIZATION.md)
- [Assets & SoundFonts](docs/ASSETS.md)
