import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/app/studio_preferences.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';
import 'package:melodylearn/services/soundfont_service.dart';

class _TestSoundfont extends SoundfontService {
  final List<String> calls = [];

  @override
  Future<void> setSoundfontEnabled(bool enabled) async {
    soundfontEnabled = enabled;
    soundfontReady = enabled;
    notifyListeners();
  }

  @override
  Future<void> setInstrumentProgram(int program) async {
    selectedProgram = program;
    calls.add('program $program');
    notifyListeners();
  }

  @override
  Future<void> playSound(int midi, int velocity) async {
    calls.add('piano $midi');
  }

  @override
  Future<void> stopSound(int midi) async {}

  @override
  Future<void> playBackingNote({
    required int midi,
    required int velocity,
    required int program,
    required bool isPercussion,
  }) async {
    calls.add('backing $midi prog=$program drum=$isPercussion');
  }

  @override
  Future<void> stopBackingNote({
    required int midi,
    required int program,
    required bool isPercussion,
  }) async {}

  @override
  Future<void> stopAllSounding() async {}

  @override
  Future<void> close() async {}
}

/// Builds a valid Format 1 multi-track Standard MIDI File in memory:
/// - Track 0: Tempo 120 BPM, 4/4, Key G major (1 sharp), title "Synth Wave"
/// - Track 1: Piano (program 0, ch 0): C3 (48) + E5 (76) on beat 1, G5 (79) on beat 2
/// - Track 2: Strings (program 48, ch 1): G3 (55) backing pad on beat 1
/// - Track 3: Drums (ch 9): Kick 36 on beat 1
Uint8List _sampleMultiTrackMidi() {
  List<int> chunk(String id, List<int> body) {
    final l = body.length;
    return [
      ...id.codeUnits,
      (l >> 24) & 0xff,
      (l >> 16) & 0xff,
      (l >> 8) & 0xff,
      l & 0xff,
      ...body,
    ];
  }

  // Ticks per quarter = 96 (0x0060). Vlq 96 = [0x60].
  final header = chunk('MThd', [0x00, 0x01, 0x00, 0x04, 0x00, 0x60]);
  final nameBytes = 'Synth Wave'.codeUnits;
  final track0 = chunk('MTrk', [
    0x00, 0xff, 0x03, nameBytes.length, ...nameBytes,
    // Tempo 500000 us/qn = 120 BPM
    0x00, 0xff, 0x51, 0x03, 0x07, 0xa1, 0x20,
    // Time sig 4/4
    0x00, 0xff, 0x58, 0x04, 0x04, 0x02, 0x18, 0x08,
    // Key sig +1 sharp (G major)
    0x00, 0xff, 0x59, 0x02, 0x01, 0x00,
    0x00, 0xff, 0x2f, 0x00,
  ]);
  final track1Piano = chunk('MTrk', [
    0x00, 0xc0, 0x00, // Program 0 (Grand Piano)
    0x00, 0x90, 48, 100, // C3 (LH)
    0x00, 0x90, 76, 105, // E5 (RH)
    0x60, 0x80, 48, 0, // off after 1 beat
    0x00, 0x80, 76, 0,
    0x00, 0x90, 79, 100, // G5 (RH) on beat 2
    0x60, 0x80, 79, 0,
    0x00, 0xff, 0x2f, 0x00,
  ]);
  final track2Strings = chunk('MTrk', [
    0x00, 0xc1, 48, // Program 48 (Strings)
    0x00, 0x91, 55, 85, // G3 backing
    0x81, 0x40, 0x81, 55, 0, // VLQ 192 ticks (2 beats)
    0x00, 0xff, 0x2f, 0x00,
  ]);
  final track3Drums = chunk('MTrk', [
    0x00, 0x99, 36, 110, // Ch 10 (index 9) Kick drum
    0x30, 0x89, 36, 0,
    0x00, 0xff, 0x2f, 0x00,
  ]);

  return Uint8List.fromList([
    ...header,
    ...track0,
    ...track1Piano,
    ...track2Strings,
    ...track3Drums,
  ]);
}

void main() {
  setUpAll(() async {
    await (FontLoader('packages/flutter_music_notation/Bravura')..addFont(
          rootBundle.load(
            'packages/flutter_music_notation/assets/fonts/Bravura.otf',
          ),
        ))
        .load();
    await (FontLoader('packages/flutter_music_notation/Petaluma')..addFont(
          rootBundle.load(
            'packages/flutter_music_notation/assets/fonts/Petaluma.otf',
          ),
        ))
        .load();
    await (FontLoader('Georgia')..addFont(
          File(
            '/System/Library/Fonts/Supplemental/Georgia.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
    await (FontLoader('Arial')..addFont(
          File(
            '/System/Library/Fonts/Supplemental/Arial.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });

  test('MidiFileParser parses multi-track SMF, splits hands, and extracts GM backing', () {
    final parsed = MidiFileParser.parseFile(_sampleMultiTrackMidi(), 'wave.mid');
    expect(parsed.title, 'Synth Wave');
    expect(parsed.fifths, 1);
    expect(parsed.tracks, hasLength(3));

    final piece = parsed.buildPiece();
    expect(piece.tempo, 120);
    expect(piece.timeSignature, '4/4');
    expect(piece.events, hasLength(2));

    // Beat 1: C3 (48) on staff 2 (LH), E5 (76) on staff 1 (RH)
    final first = piece.events[0];
    expect(
      first.noteDetails.where((n) => n.staff == 2).map((n) => n.midi),
      [48],
    );
    expect(
      first.noteDetails.where((n) => n.staff == 1).map((n) => n.midi),
      [76],
    );

    // Backing notes contain Strings (program 48, midi 55) and Drums (isPercussion, midi 36)
    expect(
      piece.backingNotes.any((b) => b.midi == 55 && b.program == 48 && !b.isPercussion),
      isTrue,
    );
    expect(
      piece.backingNotes.any((b) => b.midi == 36 && b.isPercussion),
      isTrue,
    );

    // Shifting splitPoint above E5 (78) moves E5 (76) into Left Hand (staff 2)!
    final shifted = parsed.buildPiece(
      config: piece.midiMetadata!.config.copyWith(splitPointMidi: 78),
    );
    expect(
      shifted.events[0].noteDetails.every((n) => n.staff == 2),
      isTrue,
    );
  });

  testWidgets('MIDI import plays backing ensemble, renders MIDI arrangement menu, and toggles Piano Roll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final tempDir = Directory.systemTemp.createTempSync('melodylearn_midi_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final midiFile = File('${tempDir.path}/synth_wave.mid')
      ..writeAsBytesSync(_sampleMultiTrackMidi());

    final soundfont = _TestSoundfont()..soundfontEnabled = true;
    final controller = PracticeController(soundfont: soundfont);
    await tester.runAsync(() => controller.loadScoreFile(midiFile.path));

    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(controller.piece?.title, 'Synth Wave');
    expect(find.byKey(const ValueKey('midi-arrangement-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('piano-roll-view')), findsNothing);

    // Solve beat 1 (48 + 76) in Wait mode -> triggers backing Strings + Drum!
    controller.pressNote(48);
    controller.pressNote(76);
    await tester.pump();
    controller.releaseNote(48);
    controller.releaseNote(76);
    expect(controller.eventIndex, 1);
    expect(soundfont.calls, contains('backing 55 prog=48 drum=false'));
    expect(soundfont.calls, contains('backing 36 prog=0 drum=true'));

    // Toggle Piano Roll via StudioPreferences (or ⌘R) -> PianoRollLookaheadView appears and closes cleanly
    final prefs = StudioScope.of(tester.element(find.byType(MelodyLearnHome)));
    prefs.setPianoRollVisible(true);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('piano-roll-view')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('close-piano-roll')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('piano-roll-view')), findsNothing);

    // Select Rhodes Electric Piano (program 4) in Sound settings
    await controller.setInstrumentProgram(4);
    expect(controller.selectedInstrumentProgram, 4);
    expect(soundfont.calls, contains('program 4'));

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('Trainer 2.0 supports Grand Staff, polyphonic chords, and adaptive slow-note weighting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var nowMs = 1000;
    final trainer = SightReadingController(
      random: Random(11),
      clockMs: () => nowMs,
    );

    // 1. Adaptive reaction-time & miss boost
    const hesitantNote = TrainerQuizNote(
      pitch: TrainerPitch(letter: TrainerNoteLetter.a, octave: 3),
      staffPosition: -4,
      clef: TrainerClef.treble,
      keySignature: 0,
    );
    trainer.currentNote = hesitantNote;
    nowMs += 4500; // 4.5s hesitation + 1 miss
    expect(trainer.handleNoteInput(60), isFalse);
    expect(trainer.handleNoteInput(57), isTrue); // A3 = 57
    expect(
      trainer.adaptiveWeights[(TrainerClef.treble, -4)],
      greaterThan(2.5),
    );

    // 2. Chords mode + Grand Staff rendering & multi-note solving
    trainer.setGrandStaff(true);
    trainer.setExerciseMode(TrainerExerciseMode.chords);
    trainer.applySettings(
      trainer.settings.copyWith(autoAdvance: false),
      regenerate: true,
    );
    expect(trainer.settings.grandStaff, isTrue);
    expect(trainer.currentNote, isNotNull);
    expect(trainer.currentNote!.allNotes.length, 3);

    final controller = PracticeController(soundfont: _TestSoundfont())
      ..setWorkspace(StudioWorkspace.trainer);
    controller.trainer.restoreSnapshot(trainer.toSnapshot());
    // Deterministic C major triad (C4=60, E4=64, G4=67) on Grand Staff
    controller.trainer.currentNote = const TrainerQuizNote(
      pitch: TrainerPitch(letter: TrainerNoteLetter.c, octave: 4),
      staffPosition: -2,
      clef: TrainerClef.treble,
      keySignature: 0,
      extraNotes: [
        TrainerVoicedNote(
          pitch: TrainerPitch(letter: TrainerNoteLetter.e, octave: 4),
          staffPosition: 0,
          clef: TrainerClef.treble,
        ),
        TrainerVoicedNote(
          pitch: TrainerPitch(letter: TrainerNoteLetter.g, octave: 4),
          staffPosition: 2,
          clef: TrainerClef.treble,
        ),
      ],
    );

    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Reveal highlights all 3 chord tones on PianoKeyboard!
    controller.trainer.toggleReveal();
    await tester.pump();
    expect(controller.trainer.highlightedTargetNotes, {60, 64, 67});

    // Playing first two chord tones keeps waiting; third tone completes the chord!
    controller.pressNote(60);
    expect(controller.trainer.lastAttemptCorrect, isNull);
    controller.pressNote(64);
    expect(controller.trainer.lastAttemptCorrect, isNull);
    controller.pressNote(67);
    expect(controller.trainer.lastAttemptCorrect, isTrue);
    expect(controller.trainer.streak, 1);

    trainer.dispose();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });
}
