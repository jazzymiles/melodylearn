import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';

import 'music_xml_edge_cases_test.dart' show parseXml, scoreXml;
import 'practice_controller_audit_test.dart' show RecordingSoundfont;

void main() {
  setUpAll(() async {
    await (FontLoader('packages/flutter_music_notation/Bravura')..addFont(
          rootBundle.load(
            'packages/flutter_music_notation/assets/fonts/Bravura.otf',
          ),
        ))
        .load();
    await (FontLoader('Arial')..addFont(
          File(
            '/System/Library/Fonts/Supplemental/Arial.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });

  test(
    'trainer music theory supports 4 clefs, 15 key signatures, 5 notations, and German B/H/Es/As',
    () {
      expect(
        const TrainerPitch(
          letter: TrainerNoteLetter.b,
          octave: 4,
          accidental: 0,
        ).displayName(TrainerNotation.german),
        'H4',
      );
      expect(
        const TrainerPitch(
          letter: TrainerNoteLetter.b,
          octave: 4,
          accidental: -1,
        ).displayName(TrainerNotation.german),
        'B4',
      );
      expect(
        const TrainerPitch(
          letter: TrainerNoteLetter.e,
          octave: 4,
          accidental: -1,
        ).displayName(TrainerNotation.german),
        'Es4',
      );
      expect(
        const TrainerPitch(
          letter: TrainerNoteLetter.f,
          octave: 4,
          accidental: 1,
        ).displayName(TrainerNotation.russian),
        'Фа♯4',
      );

      final random = Random(42);
      final settings = TrainerSettings(
        clefs: TrainerClef.values,
        keySignatures: [for (var k = -7; k <= 7; k++) k],
        notation: TrainerNotation.solfege,
        lowerStaffRange: -2,
        upperStaffRange: 2,
        advanceDelayMs: 500,
      );
      for (var i = 0; i < 40; i++) {
        final note = generateTrainerQuizNote(settings, random);
        expect(note, isNotNull);
        expect(note!.pitch.midiNumber, inInclusiveRange(21, 108));
      }
    },
  );

  test(
    'trainer controller handles exact/anyOctave validation, octave hints, manual review, and 2-key calibration',
    () {
      final trainer = SightReadingController(random: Random(7));
      addTearDown(trainer.dispose);

      trainer.applySettings(
        TrainerSettings(
          clef: TrainerClef.treble,
          keySignature: 1, // G major (F#4)
          notation: TrainerNotation.english,
          lowerStaffRange: 0,
          upperStaffRange: 0,
          advanceDelayMs: 0,
          autoAdvance: false,
        ),
      );
      // Force deterministic target note F#4 (MIDI 66)
      trainer.currentNote = const TrainerQuizNote(
        pitch: TrainerPitch(
          letter: TrainerNoteLetter.f,
          octave: 4,
          accidental: 1,
        ),
        staffPosition: 1,
        clef: TrainerClef.treble,
        keySignature: 1,
      );

      // Same letter natural F4 (65) triggers key-signature coaching
      expect(trainer.handleNoteInput(65), isFalse);
      expect(trainer.feedbackText, contains('key signature'));

      // Right pitch class one octave lower F#3 (54) triggers octave-higher hint
      expect(trainer.handleNoteInput(54), isFalse);
      expect(trainer.feedbackText, contains('↑'));

      // Correct exact pitch F#4 (66) succeeds and waits in manual mode
      expect(trainer.handleNoteInput(66), isTrue);
      expect(trainer.streak, 1);
      expect(trainer.lastAttemptCorrect, isTrue);
      // Subsequent keys during manual review return null without breaking streak
      expect(trainer.handleNoteInput(60), isNull);
      expect(trainer.streak, 1);

      trainer.nextNote();
      expect(trainer.lastAttemptCorrect, isNull);

      // 2-key calibration restricts generated notes to C4..G4 (60..67)
      trainer.startCalibration();
      expect(
        trainer.calibrationStep,
        TrainerCalibrationStep.waitingForLowest,
      );
      expect(trainer.handleNoteInput(60), isNull);
      expect(
        trainer.calibrationStep,
        TrainerCalibrationStep.waitingForHighest,
      );
      expect(trainer.handleNoteInput(67), isNull);
      expect(trainer.calibrationStep, TrainerCalibrationStep.idle);
      expect(trainer.validationMode, TrainerValidationMode.calibratedRange);
      expect(trainer.activeCalibratedRange, (60, 67));

      for (var i = 0; i < 20; i++) {
        trainer.nextNote();
        expect(
          trainer.currentNote!.pitch.midiNumber,
          inInclusiveRange(60, 67),
        );
      }
    },
  );

  testWidgets(
    'workspace switcher preserves score session while sight-reading trainer shares SoundFont, QWERTY, and piano',
    (tester) async {
      tester.view.physicalSize = const Size(1031, 827);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final piece = parseXml(
        scoreXml('''
        <measure number="1">
          <attributes><divisions>1</divisions></attributes>
          <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note>
          <note><pitch><step>D</step><octave>4</octave></pitch><duration>1</duration></note>
          <note><pitch><step>E</step><octave>4</octave></pitch><duration>1</duration></note>
        </measure>'''),
      );
      final soundfont = RecordingSoundfont();
      final controller = PracticeController(soundfont: soundfont)
        ..piece = piece;

      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      await tester.pumpAndSettle();

      // Advance score to event 1 (D4)
      controller.pressNote(60);
      controller.releaseNote(60);
      await tester.pump();
      expect(controller.eventIndex, 1);

      // Switch to Sight-Reading Trainer via top studio tab
      await tester.tap(find.byKey(const ValueKey('workspace-trainer')));
      await tester.pumpAndSettle();
      expect(controller.workspace, StudioWorkspace.trainer);
      expect(find.byKey(const ValueKey('trainer-staff')), findsOneWidget);

      // Set manual advance and deterministic C4 (60) target in trainer
      controller.trainer.applySettings(
        controller.trainer.settings.copyWith(autoAdvance: false),
        regenerate: false,
      );
      controller.trainer.currentNote = const TrainerQuizNote(
        pitch: TrainerPitch(letter: TrainerNoteLetter.c, octave: 4),
        staffPosition: -2,
        clef: TrainerClef.treble,
        keySignature: 0,
      );
      controller.update(() {});
      await tester.pump();

      // Reveal target -> highlights MIDI 60 on shared PianoKeyboard
      await tester.tap(find.byKey(const ValueKey('trainer-reveal')));
      await tester.pump();
      expect(
        tester.widget<PianoKeyboard>(find.byType(PianoKeyboard)).targetNotes,
        {60},
      );

      // Play wrong key D4 (keyS = 62) on Mac QWERTY -> sounds piano, shakes key, does NOT advance score!
      soundfont.calls.clear();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      expect(soundfont.calls, contains('on 62'));
      expect(controller.wrongPressedKeys, {62});
      expect(controller.eventIndex, 1); // Score stayed untouched!
      await tester.pump(const Duration(milliseconds: 250));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyS);
      await tester.pump();

      // Play right key C4 (keyA = 60) on Mac QWERTY -> solves trainer note!
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.pump();
      expect(controller.trainer.lastAttemptCorrect, isTrue);
      expect(controller.trainer.streak, 1);

      // Open Exercise Settings dialog, pick First 5 Notes preset
      await tester.tap(find.byKey(const ValueKey('open-trainer-settings')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('trainer-settings-dialog')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('trainer-preset-firstNotes')),
      );
      await tester.pumpAndSettle();
      expect(controller.trainer.settings.preset, TrainerPreset.firstNotes);

      // Switch back to Scores workspace -> score is still at event 1 with 0 score mistakes!
      await tester.tap(find.byKey(const ValueKey('workspace-scores')));
      await tester.pumpAndSettle();
      expect(controller.workspace, StudioWorkspace.scores);
      expect(controller.eventIndex, 1);
      expect(controller.measureMistakes, isEmpty);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.pump();
    },
  );

  for (final language in ['en', 'ru', 'it', 'fr', 'de', 'es']) {
    for (final size in [const Size(800, 600), const Size(1031, 827)]) {
      testWidgets('trainer view and setup dialog fit $size in $language', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.binding.platformDispatcher.localesTestValue = [Locale(language)];
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.binding.platformDispatcher.clearLocalesTestValue();
        });

        final controller = PracticeController(soundfont: RecordingSoundfont())
          ..workspace = StudioWorkspace.trainer;
        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('open-trainer-settings')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text(L10n.done()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        await tester.pump();
      });
    }
  }
}
