# MelodyLearn architecture

MelodyLearn is a Flutter macOS piano-practice app. It opens MusicXML/MXL scores,
receives external MIDI, renders a grand staff, and provides an 88-key virtual
piano plus wait and timed-playback modes.

## Modules

- `lib/main.dart`: entry point and compatibility exports for existing consumers.
- `lib/app/`: application theme, design tokens, localization and accessible icon buttons.
- `lib/models/piece.dart`: independent engraving and practice models, tempo marks,
  source pitch spelling and repeat metadata.
- `lib/services/mxl_parser.dart`: archive selection, XML parsing, normalized tick units.
- `lib/services/score_timeline.dart`: expands barline repeats/endings, merges tied
  practice durations, maps playback ticks to source ticks and expands tempo marks.
- `lib/features/practice/practice_controller.dart`: loaded piece, mode, input,
  seeking, cursor and playback scheduling. It is a ChangeNotifier with no build method.
- `lib/features/practice/practice_screen.dart` and `practice_toolbar.dart`: responsive
  presentation and actions connected to the controller.
- `lib/features/score/score_view.dart`: adapts source measures to the notation library,
  keeps source spelling, maps click positions to the closest playback visit,
  and sizes the grand staff to the viewport.
- `lib/features/piano/piano_keyboard.dart`: 52 white and 36 black keys, optional fit
  mode, horizontal scrolling, zoom, named semantics and keyboard activation.
- `lib/services/midi_decoder.dart`: per-device streaming MIDI decoding, including
  packet fragmentation, running status and interleaved realtime bytes.
- `lib/services/playback_notes.dart`: independent note-off lifetimes across events.
- `lib/services/soundfont_service.dart`: SF2 loading, selection and teardown,
  serialized note/controller calls and native synthesizer state.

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
event. Input ownership is tracked separately for on-screen keys and MIDI
device/channel pairs, so releasing one source preserves another source's hold.
Pedal holds use the same ownership rule. Disconnecting a MIDI device releases
only its notes, pedal holds and decoder state. Overlapping playback voices on
the same pitch retain their independent note-off lifetimes.

Imported pitches must fit the supported A0–C8 piano range. Integral MusicXML
semitone decimals (for example, `-1.0`) retain their alteration; unsupported
microtonal pitches produce an import error. Grace elements remain in the source
score with zero metrical duration and are excluded from playback/practice events.

## UI and assets

The Quiet Studio shell separates document navigation, score reading, session
transport, and instrument setup. SoundFont selection and MIDI devices live in a
separate Settings dialog. Their statuses remain accessible from the quiet footer;
import errors stay with the document. Settings pauses active playback.
The footer explicitly identifies sound errors and opens their details. SoundFont
replacement retains the current bank until a replacement loads and selects
successfully; failed replacement preserves the working bank and path.

Display state is held by `StudioPreferences`: system/light/dark appearance,
focus mode, and keyboard visibility. These choices last for the current app
session. `AppPalette` supplies matching paper, notation, control, and piano colors.
Focus mode keeps document/settings actions accessible alongside the score.

The score shows stable groups of measures, source measure labels and automatic
horizontal following when the current beat would leave the viewport. MusicXML
composer and title metadata are preserved; absent composer metadata stays absent.
The notation renderer and the existing practice/playback timeline are retained.

Transport sits below the score. Tempo and presets open from the BPM control;
position, practice/listen, play/pause, restart, and hints stay directly accessible.
The keyboard retains all 88 keys, fit, zoom, scrolling, held chords, accessibility,
and auto-follow. Its range navigator provides direct panning. Collapsing the
keyboard preserves its state and gives the score additional space.
Practice cues retain the score's original pitch spelling and octave. The native
window has a minimum content size of 800×600, matching the compact layout checks.

Only TimGM.sf2 is bundled. See `ASSETS.md` for optional fonts and Git exclusions.
No dependencies were upgraded for this redesign.

## Verification

Run `./scripts/verify.sh` on macOS with Flutter 3.41.7. It resolves the locked
packages, runs analysis and tests, and builds Release. The GitHub Actions workflow
runs the same command after checkout. Remote CI has not run until the repository
is hosted and the workflow is triggered.

The suite covers bundled score fixtures, tempo/tie/repeat cases, MIDI packets,
audio lifecycle, practice interactions, keyboard semantics, layout and goldens.
New shell goldens cover 800×600, 1031×827 and 1440×900. Shell overflow tests cover
Russian and English. Visual tests load system Arial and bundled notation fonts;
they target macOS, like the application and CI runner.

## Remaining limits

- The first part is used; orchestral part selection and non-piano clefs need more work.
- Repeats cover barline repeats, nesting and numbered endings. Navigation instructions
  such as D.C., D.S., segno and coda are not expanded.
- Fermata timing, grace-note performance and arbitrary mid-measure attribute
  changes are not fully modeled. Grace notes no longer become mandatory chords;
  their playback timing and small-note engraving still need dedicated support.
- Pause/seek resumes from the selected attack rather than restoring a sampled audio
  envelope in the middle of a note. Tempo-slider changes apply to newly scheduled
  intervals; already-started notes retain their scheduled duration.
- Physical MIDI disconnect/pedal handling still needs hardware verification;
  source ownership and device-list changes are covered with simulated events.
- Slurs, cross-staff beams and advanced collision avoidance remain engraving work.
