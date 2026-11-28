# MelodyLearn

macOS Flutter application for practicing piano from MusicXML (`.musicxml`, `.xml`) and compressed `.mxl` scores, with a built-in sight-reading note trainer.

![Score practice](docs/screenshots/practice.png)

| Tempo & metronome | Dark theme & focus mode |
| --- | --- |
| ![Tempo controls](docs/screenshots/tempo.png) | ![Focus dark mode](docs/screenshots/focus-dark.png) |

## Features

- **Score import:** MusicXML and `.mxl` grand-staff scores via file picker or drag-and-drop (3 public-domain scores bundled).
- **Practice & playback:** Wait mode (advances on expected notes) and continuous playback, right/left/both-hand selection, A–B measure loop, tempo scaling, woodblock metronome, and 1-bar count-in.
- **Note trainer:** Single-note sight-reading drills across treble, bass, alto, and tenor clefs, key signatures (`7♭`–`7♯`), ledger-line ranges, and 5 note-naming systems.
- **Input & audio:** USB MIDI (including sustain pedal CC 64), Mac QWERTY keyboard (`A–L` / `W–P`, `Z/X` octave shift), 88-key on-screen piano, bundled `TimGM.sf2`, and custom `.sf2` SoundFont loading.
- **Localization:** English, Russian, Italian, French, German, and Spanish (`en`, `ru`, `it`, `fr`, `de`, `es`).

## Requirements

- macOS 12.0+
- Flutter 3.41.7 (Dart `^3.10.0`), Xcode, CocoaPods

## Run

```sh
flutter pub get
flutter run -d macos
```

## Build & Verify

```sh
./scripts/verify.sh
```

Runs `flutter analyze`, unit/widget/golden tests, a release macOS build (`build/macos/Build/Products/Release/MelodyLearn.app`), and native XCTest checks.

For signed Xcode archives (`macos/MelodyLearn.xcworkspace`, scheme `MelodyLearn`), put local signing overrides in `macos/Runner/Configs/LocalSigning.xcconfig` (ignored by Git):

```xcconfig
DEVELOPMENT_TEAM = YOUR_TEAM_ID
PRODUCT_BUNDLE_IDENTIFIER = com.yourdomain.melodylearn
LOCAL_CODE_SIGN_IDENTITY = Apple Development
```

## Documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Localization](docs/LOCALIZATION.md)
- [Assets & SoundFonts](docs/ASSETS.md)
