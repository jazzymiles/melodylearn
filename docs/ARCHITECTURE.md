# MelodyLearn architecture

MelodyLearn is a Flutter macOS piano-practice studio. It opens MusicXML/MXL and
Standard MIDI (`.mid`/`.midi`) scores, receives external MIDI, renders 1-line
continuous or 2-line exact-fit grand staffs alongside a full-space or split
Piano Roll, and provides an 88-key virtual piano with step-by-step Wait,
real-time Flow, Listen, and Grand Staff Sight-Reading Trainer modes.

## Modules

- `lib/main.dart`: entry point and compatibility exports for existing consumers.
- `lib/app/`: application theme, `AppPalette` & `AppRadii` (`6 / 8 / 12 px` architectural radius tokens), 6-locale localization (`en`, `ru`, `de`, `fr`, `it`, `es`), `StudioPreferences` (`ScoreViewMode { off, singleLine, sheet }` + `pianoRollVisible` state machine), and accessible controls.
- `lib/models/piece.dart`: independent engraving and practice models, MusicXML part summaries, MIDI track/backing metadata, `<fingering>` annotations, tempo marks, source pitch spelling, and repeat metadata.
- `lib/services/mxl_parser.dart`: archive selection, UTF-8/UTF-16 XML parsing, multi-part `<score-part>` inspection with smart Piano/Keys default selection, `<fingering>` extraction, fallback system-tempo inheritance, and normalized tick units.
- `lib/services/midi_file_parser.dart`: binary SMF Format 0/1 parser, tempo/time/key meta extraction, smart Piano/Keys & RH/LH track role detection, 16th-grid score quantization, chord-aware hand split, and GM backing track extraction.
- `lib/services/chord_detector.dart`: real-time harmonic analyzer naming triads, 7ths, 9ths, 6ths, suspended/added-tone voicings, and slash bass inversions (`Cmaj7`, `G7/B`, `Am7` vs `C6`) with key-signature enharmonic spelling.
- `lib/services/studio_storage.dart`: atomic JSON session persistence and App-Sandbox-safe recent score caching inside `~/Library/Application Support/MelodyLearn/`.
- `lib/services/score_timeline.dart`: expands barline repeats/endings, merges tied practice durations, maps playback ticks to source ticks, and schedules ornament windows.
- `lib/features/practice/practice_controller.dart`: loaded piece, mode (`Wait`, `Flow`, `Listen`), automatic non-selected-hand accompaniment with optional silent mute (`muteAccompanimentHand`), hands-free MIDI transport (`Command Key` modifier + `CC` learn), draggable A–B loop & Tempo Ladder, input tracking, and playback scheduling.
- `lib/features/practice/practice_screen.dart` and `practice_toolbar.dart`: responsive Quiet Studio shell, unified `Part` / `MIDI` / `View` outlined controls, stable right-aligned `[Open] -> [Settings] -> [Focus]` header order, live Chord HUD, and transport controls with draggable loop handles on the measure strip.
- `lib/features/score/score_view.dart` and `packages/music_notation/`: adapts source measures to `GrandStaffNotationView` in either:
  - **1-line continuous ribbon** (`singleLine`) with ~76% forward lookahead, quantized viewport measure culling (`visibleMeasuresInViewport`), and pinned `_StickyClefOverlayPainter`, or
  - **2-line Sheet View** (`sheet`, `⌘L`) using `exactContentWidth` so every system fits the viewport width with zero horizontal overflow, dynamic window-width measure count clamping (`maxMeasuresForWidth`), and second-row vertical lookahead.
  Supports direct `A` and `B` loop handle dragging on the staff, two-way mouse/trackpad canvas dragging synchronized with playback cursor position, and non-pointer-blocking `AnimationController` + `ScrollController.jumpTo` auto-follow.
- `lib/features/piano/piano_keyboard.dart` and `piano_roll_view.dart`: 88-key virtual keyboard with live command-key badges and shared `_pianoScrollController` / `PianoViewportMetrics` driving `PianoRollLookaheadView` (`⌘R`). Piano Roll computes uniform non-overlapping semitone column centers (`_laneCenterInWhiteUnits`), expands to full upper workspace when `scoreViewMode == ScoreViewMode.off`, and supports 2D dragging (vertical time scrub + horizontal 88-key scroll).
- `lib/features/trainer/`: sight-reading trainer 2.0 supporting single notes, harmonic intervals, and triads across single clefs or two-hand Grand Staff, key signatures, 5 note-naming systems, MIDI keyboard range calibration, and reaction-time adaptive note weighting.
- `lib/services/midi_decoder.dart`: per-device streaming MIDI decoding (Note On/Off, sustain CC 64, optional arbitrary CC messages, running status, and interleaved realtime bytes).
- `lib/services/playback_notes.dart`: independent note-off lifetimes across events.
- `lib/services/soundfont_service.dart`: SF2 loading, curated GM instrument preset switching, auxiliary multi-sampler pool for GM backing tracks and channel-10 percussion (`kAUSampler_DefaultPercussionBankMSB`), serialized note/controller calls, and native synthesizer state.

## Time and notation

`ScoreMeasure`/`ScoreElement` describe the original printed score. Their durations
are never extended to represent a tie and their measures are never duplicated to
represent a repeat. All source duration units are normalized to one integer scale.

`PracticeEvent.tick` is time along the expanded performance; `sourceTick` and
`measureIndex` point back into the original score. Tie chains are merged only in
practice events and only when voice, staff, pitch and contiguous time match.

`Piece.secondsBetween` integrates tempo changes across an interval. The tempo
control scales the score's tempo map relative to its initial tempo. Note lifetimes
and cursor intervals use that map. Starting at the beginning includes leading
rests; completion includes the final score duration and sustained voices.

Pitch step, alteration and octave are preserved through engraving. The vendored
renderer maintains accidental state per written note/octave within each staff's
measure, including naturals and reintroduced alterations.

MusicXML and MXL entries accept UTF-8 and UTF-16. Explicit sound tempos take
precedence over metronome markings; metronome beat units and dots are converted
to quarter-note BPM. Forward skips over numbered endings retain the tempo from
the performed route rather than applying markings in skipped measures.

Wait mode requires a fresh attack for each untied target pitch in the current
event. In single-hand Flow mode, the non-selected hand plays automatically with
full written durations unless `muteAccompanimentHand` is enabled. Input ownership
is tracked separately for on-screen keys and MIDI device/channel pairs, so
releasing one source preserves another source's hold. Pedal holds use the same
ownership rule. Disconnecting a MIDI device releases only its notes, pedal holds
and decoder state. Overlapping playback voices on the same pitch retain their
independent note-off lifetimes.

Imported pitches must fit the supported A0–C8 piano range. Integral MusicXML
semitone decimals (for example, `-1.0`) retain their alteration; unsupported
microtonal pitches produce an import error. Grace elements remain in the source
score with zero metrical duration and are excluded from playback/practice events.

## UI, view state machine, and assets

The Quiet Studio shell separates document navigation, upper reading workspace,
session transport, and instrument setup. SoundFont selection, MIDI devices, and
hands-free MIDI shortcuts live in the Settings dialog; statuses remain accessible
from the quiet footer while import errors stay inline with the document.
`AppPalette` and `AppRadii` (`xs: 6`, `sm: 8`, `md: 12`) keep surfaces, menus,
buttons, and dialogs visually calm without loud multi-colored fills or key-press
bounce animations; held keys stay highlighted cleanly until released.

Workspace display state is coordinated by `StudioPreferences` and persisted across
launches by `StudioStorage`:

1. **1-line score (`ScoreViewMode.singleLine`) + optional Piano Roll**: renders
   continuous horizontal notation on top and, if enabled, the split Piano Roll strip
   below.
2. **2-line score (`ScoreViewMode.sheet`)**: hides Piano Roll automatically so two
   stacked grand-staff systems get full vertical reading room. Enabling Piano Roll
   from 2-line mode switches notation back to 1-line mode.
3. **Score off (`ScoreViewMode.off`) + Piano Roll on**: Piano Roll expands to fill
   the entire upper workspace above the transport bar.
4. **Score off + Piano Roll off**: renders a calm empty upper workspace while
   keeping transport and the 88-key piano active.

Focus mode preserves the exact right-side button order (`[Open] -> [Settings] ->
[Focus]`, with `Focus` always rendered as a text-only button on the far right) so
entering or exiting Focus mode never shifts icon positions. The native window
enforces a minimum content size of `800×600`, and `visibleMeasureCount`
automatically clamps to `maxMeasuresForWidth(viewportWidth)` when resizing narrower.

The native sampler loads piano preset 0 from FluidR3 GM in `Contents/Resources`.
See [Assets and SoundFonts](ASSETS.md) for packaging and attribution.

## Verification & distribution

- `./scripts/verify.sh`: resolves locked packages, runs `flutter analyze`,
  unit/widget/golden tests, builds `Release`, and runs native macOS XCTests.
- `./scripts/build_notarized_macos.sh`: builds a Developer ID Application signed,
  Apple-notarized, and stapled `build/distribution/MelodyLearn.app` plus a
  distributable `.zip` archive.
- `./scripts/prepare_app_store.sh`: audits release assets, renders 48 localized
  `2560×1600` RGB screenshots (`8 scenes × 6 locales`) via
  `tool/app_store/capture_test.dart`, validates all metadata byte/character limits,
  and packages `build/app_store/MelodyLearn-App-Store-1.0.0.zip`.

## Remaining limits

- Multi-part MusicXML files expose part selection (defaulting to Piano/Keys) and render one selected part at a time rather than a full orchestral conductor score.
- Repeats cover barline repeats, nesting and numbered endings. Navigation instructions
  such as D.C., D.S., segno and coda are not expanded.
- Fermata timing and arbitrary mid-measure clef/attribute changes are not fully modeled.
- Pause/seek resumes from the selected attack rather than restoring a sampled audio
  envelope in the middle of a note. Tempo-slider changes apply to newly scheduled
  intervals; already-started notes retain their scheduled duration.
- Slurs, cross-staff beams and advanced collision avoidance remain engraving work.
