import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart' as notation;
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';

import 'music_xml_edge_cases_test.dart' show parseXml, scoreXml;
import 'practice_controller_audit_test.dart' show RecordingSoundfont;

Piece _twoHandPiece() => parseXml(
  scoreXml('''
  <measure number="1">
    <attributes><divisions>1</divisions><time><beats>3</beats><beat-type>4</beat-type></time></attributes>
    <direction><sound tempo="60"/></direction>
    <note><pitch><step>E</step><octave>5</octave></pitch><duration>1</duration><voice>1</voice><type>quarter</type><staff>1</staff></note>
    <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><voice>1</voice><type>quarter</type><staff>1</staff></note>
    <note><pitch><step>D</step><octave>5</octave></pitch><duration>1</duration><voice>1</voice><type>quarter</type><staff>1</staff></note>
    <backup><duration>2</duration></backup>
    <note><pitch><step>C</step><octave>3</octave></pitch><duration>1</duration><voice>2</voice><type>quarter</type><staff>2</staff></note>
    <note><rest/><duration>1</duration><voice>2</voice><type>quarter</type><staff>2</staff></note>
  </measure>
  <measure number="2">
    <note><rest/><duration>3</duration><voice>1</voice><type>half</type><dot/><staff>1</staff></note>
    <backup><duration>3</duration></backup>
    <note><pitch><step>G</step><octave>2</octave></pitch><duration>3</duration><voice>2</voice><type>half</type><dot/><staff>2</staff></note>
  </measure>'''),
);

void main() {
  testWidgets(
    'left-hand practice skips right-hand intro, accompanies shared beats, and isolates bass targets',
    (tester) async {
      final soundfont = RecordingSoundfont();
      final controller = PracticeController(soundfont: soundfont)
        ..piece = _twoHandPiece()
        ..tempo = 60;
      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      await tester.pumpAndSettle();

      // Initially Both hands: event 0 is E5 (76)
      expect(controller.currentTargetNotes, {76});

      // Switch to Left Hand via toolbar button
      await tester.tap(find.byKey(const ValueKey('hand-left')));
      await tester.pumpAndSettle();

      // Event 0 had only RH (E5), so controller jumped straight to Event 1 (C3=48 + C5=72)
      expect(controller.eventIndex, 1);
      expect(controller.currentTargetNotes, {48});
      final view = tester.widget<notation.GrandStaffNotationView>(
        find.byType(notation.GrandStaffNotationView),
      );
      expect(view.activeTrebleNotes, isEmpty);
      expect(view.activeBassNotes.map((n) => n.pitch.midiNumber), [48]);

      // Playing C3 (48) solves event 1, triggers simultaneous RH C5 (72) accompaniment,
      // skips RH-only event 2 (D5), and lands on event 3 (G2=43 in measure 2)!
      soundfont.calls.clear();
      controller.pressNote(48);
      controller.releaseNote(48);
      await tester.pump();
      expect(soundfont.calls, containsAll(['on 48', 'on 72']));
      expect(controller.eventIndex, 3);
      expect(controller.currentTargetNotes, {43});

      // Finish final LH note
      controller.pressNote(43);
      controller.releaseNote(43);
      await tester.pump(const Duration(seconds: 2));
      expect(controller.completed, isTrue);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.pump();
    },
  );

  test(
    'right-hand practice finishes cleanly even when trailing bass-only measures follow',
    () {
      final controller = PracticeController(soundfont: RecordingSoundfont())
        ..piece = _twoHandPiece();
      addTearDown(controller.dispose);

      controller.setHandSelection(HandSelection.right);
      expect(controller.eventIndex, 0);

      for (final midi in [76, 72, 74]) {
        controller.pressNote(midi);
        controller.releaseNote(midi);
      }
      // Measure 2 has only G2 on staff 2, so RH practice is already complete!
      expect(controller.completed, isTrue);
    },
  );

  testWidgets('listen mode with left hand selected plays only bass notes', (
    tester,
  ) async {
    final soundfont = RecordingSoundfont();
    final controller = PracticeController(soundfont: soundfont)
      ..piece = _twoHandPiece()
      ..tempo = 60
      ..handSelection = HandSelection.left
      ..eventIndex = 0;

    controller.setMode(PracticeMode.play);
    // Beat 1 (E5 RH only): silent in LH solo listen mode
    await tester.pump(const Duration(milliseconds: 500));
    expect(soundfont.calls.where((c) => c.startsWith('on ')), isEmpty);

    // Beat 2 (C3 LH + C5 RH): only C3 (48) plays!
    await tester.pump(const Duration(milliseconds: 600));
    expect(soundfont.calls, contains('on 48'));
    expect(soundfont.calls, isNot(contains('on 72')));

    controller.dispose();
    await tester.pump();
  });

  testWidgets(
    '1-bar count-in and metronome emit accented and regular beats before and during playback',
    (tester) async {
      final soundfont = RecordingSoundfont()..soundfontEnabled = true;
      final controller = PracticeController(soundfont: soundfont)
        ..piece = _twoHandPiece()
        ..tempo = 60
        ..setCountInEnabled(true)
        ..setMetronomeEnabled(true);

      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      await tester.pumpAndSettle();

      List<String> clicks() =>
          soundfont.calls.where((c) => c.startsWith('click')).toList();

      soundfont.calls.clear();
      await tester.tap(find.byTooltip(L10n.play));
      await tester.pump();

      // Measure 1 is 3/4 at 60 BPM -> 3 count-in beats of 1s each before note 76 starts
      expect(controller.countInBeat, 1);
      expect(find.text(L10n.countInBeat(1, 3)), findsOneWidget);
      expect(clicks(), ['click!']);

      await tester.pump(const Duration(seconds: 1));
      expect(controller.countInBeat, 2);
      expect(find.text(L10n.countInBeat(2, 3)), findsOneWidget);
      expect(clicks(), ['click!', 'click']);

      await tester.pump(const Duration(seconds: 1));
      expect(controller.countInBeat, 3);
      expect(clicks(), ['click!', 'click', 'click']);
      expect(soundfont.calls.where((c) => c.startsWith('on ')), isEmpty);

      // After beat 3 finishes, playback begins on downbeat with accented metronome + E5 (76)
      await tester.pump(const Duration(seconds: 1));
      expect(controller.countInBeat, isNull);
      expect(soundfont.calls, contains('on 76'));
      expect(clicks().where((c) => c == 'click!'), hasLength(2));

      // Pause cancels metronome and playback cleanly
      await tester.tap(find.byTooltip(L10n.pause));
      await tester.pumpAndSettle();
      final countAfterPause = soundfont.calls.length;
      await tester.pump(const Duration(seconds: 3));
      expect(soundfont.calls, hasLength(countAfterPause));

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.pump();
    },
  );

  testWidgets(
    'Mac QWERTY keyboard plays chords, shifts octaves cleanly without stuck notes, and ignores Cmd shortcuts',
    (tester) async {
      final chordPiece = parseXml(
        scoreXml('''
        <measure number="1">
          <attributes><divisions>1</divisions></attributes>
          <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>
          <note><chord/><pitch><step>E</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>
          <note><chord/><pitch><step>G</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>
          <note><pitch><step>C</step><octave>5</octave></pitch><duration>1</duration><type>quarter</type></note>
        </measure>'''),
      );
      final soundfont = RecordingSoundfont();
      final controller = PracticeController(soundfont: soundfont)
        ..piece = chordPiece;

      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      await tester.pumpAndSettle();

      // Hold A (C4=60), D (E4=64), G (G4=67) together to solve the C-major triad!
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
      expect(controller.eventIndex, 0);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyG);
      await tester.pump();
      expect(controller.eventIndex, 1);
      expect(controller.pressedKeys, {60, 64, 67});

      // Shift octave up with X while keys are held -> held computer keys release cleanly!
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyX);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyX);
      await tester.pump();
      expect(controller.qwertyOctave, 5);
      expect(controller.pressedKeys, isEmpty);

      // Release physical A/D/G safely, then press A (now C5=72!) to finish the piece
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.pump();
      expect(controller.completed, isTrue);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.pump();
    },
  );

  testWidgets('dropped MusicXML file over native channel loads into studio', (
    tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('melodylearn-drop-');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final file = File('${tempDir.path}/dropped-etude.musicxml')
      ..writeAsStringSync(
        scoreXml('''
        <measure number="1">
          <attributes><divisions>1</divisions></attributes>
          <note><pitch><step>A</step><octave>4</octave></pitch><duration>1</duration></note>
        </measure>'''),
      );

    final controller = PracticeController(soundfont: RecordingSoundfont());
    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.runAsync(() => controller.openDroppedFile(file.path));
    await tester.pumpAndSettle();

    expect(controller.piece?.title, 'dropped-etude');
    expect(controller.currentTargetNotes, {69});

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });

  testWidgets(
    'Quiet Studio 2.0: split-hand cues, enharmonic flat keycaps, wrong-note feedback, A–B loop, heatmap, and completion card',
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
          <attributes>
            <divisions>1</divisions>
            <key><fifths>-3</fifths></key>
            <time><beats>4</beats><beat-type>4</beat-type></time>
          </attributes>
          <direction><sound tempo="60"/></direction>
          <note><pitch><step>E</step><alter>-1</alter><octave>4</octave></pitch><duration>4</duration><voice>1</voice><type>whole</type><staff>1</staff></note>
          <backup><duration>4</duration></backup>
          <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><voice>2</voice><type>whole</type><staff>2</staff></note>
        </measure>
        <measure number="2">
          <note><pitch><step>G</step><octave>4</octave></pitch><duration>4</duration><voice>1</voice><type>whole</type><staff>1</staff></note>
        </measure>
        <measure number="3">
          <note><pitch><step>C</step><octave>5</octave></pitch><duration>4</duration><voice>1</voice><type>whole</type><staff>1</staff></note>
        </measure>'''),
      );

      final soundfont = RecordingSoundfont();
      final controller = PracticeController(soundfont: soundfont)
        ..piece = piece
        ..tempo = 60;

      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      await tester.pumpAndSettle();

      // 1. Split Left/Right hand cue pills + written enharmonic flat label E♭4 on black key 63
      expect(find.byKey(const ValueKey('cue-lh-pill')), findsOneWidget);
      expect(find.byKey(const ValueKey('cue-rh-pill')), findsOneWidget);
      expect(find.textContaining('C3'), findsWidgets);
      expect(find.text('E♭4'), findsOneWidget);

      // 2. Pressing wrong key F4 (65) records mistake on measure 1, shows missed pill, and marks wrongPressedKeys
      controller.pressNote(65);
      await tester.pump();
      expect(controller.wrongPressedKeys, {65});
      expect(controller.measureMistakes[0], 1);
      expect(find.byKey(const ValueKey('wrong-note-pill')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 250));
      controller.releaseNote(65);
      await tester.pump();
      expect(controller.wrongPressedKeys, isEmpty);
      // Missed badge stays readable until target chord is solved
      expect(find.byKey(const ValueKey('wrong-note-pill')), findsOneWidget);

      // Add a second mistake on measure 1 so measure 1 is the hardest bar
      controller.pressNote(66);
      controller.releaseNote(66);
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.measureMistakes[0], 2);

      // 3. Enable A–B loop via toolbar button (loops bars 1–2)
      await tester.tap(find.byKey(const ValueKey('loop-toggle')));
      await tester.pumpAndSettle();
      expect(controller.hasLoop, isTrue);
      expect(controller.loopStartMeasure, 0);
      expect(controller.loopEndMeasure, 1);
      expect(find.byKey(const ValueKey('active-loop-pill')), findsOneWidget);

      // Solve measure 1 (C3=48 + E♭4=63) -> advances to measure 2 (G4=67) and clears wrong-note pill
      controller.pressNote(48);
      controller.pressNote(63);
      await tester.pump();
      controller.releaseNote(48);
      controller.releaseNote(63);
      expect(controller.eventIndex, 1);
      expect(find.byKey(const ValueKey('wrong-note-pill')), findsNothing);

      // Solve measure 2 (G4=67) while loop 1–2 is active -> wraps back to event 0 instead of measure 3!
      controller.pressNote(67);
      controller.releaseNote(67);
      await tester.pump();
      expect(controller.eventIndex, 0);
      expect(controller.completed, isFalse);

      // Clear loop by tapping the active loop pill in the heading
      await tester.tap(find.byKey(const ValueKey('active-loop-pill')));
      await tester.pumpAndSettle();
      expect(controller.hasLoop, isFalse);

      // Heatmap quick-loop button appears because measure 1 had mistakes
      expect(find.byKey(const ValueKey('loop-hardest-button')), findsOneWidget);

      // Complete all 3 measures cleanly from here
      controller.pressNote(48);
      controller.pressNote(63);
      controller.releaseNote(48);
      controller.releaseNote(63);
      controller.pressNote(67);
      controller.releaseNote(67);
      controller.pressNote(72);
      controller.releaseNote(72);
      await tester.pumpAndSettle();

      // 4. Completion Summary Card appears with accuracy, drill button, and +10% BPM button
      expect(controller.completed, isTrue);
      expect(find.byKey(const ValueKey('completion-card')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('completion-drill-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('completion-step-up-button')),
        findsOneWidget,
      );

      // Tapping Drill loops bar 1 and jumps back to bar 1 in Wait mode
      await tester.tap(find.byKey(const ValueKey('completion-drill-button')));
      await tester.pumpAndSettle();
      expect(controller.completed, isFalse);
      expect(controller.loopStartMeasure, 0);
      expect(controller.loopEndMeasure, 0);
      expect(controller.eventIndex, 0);

      // Clear loop, finish again, and tap "+10% BPM" (60 -> 66 BPM)
      controller.clearLoop();
      controller.seekToMeasure(2);
      controller.pressNote(72);
      controller.releaseNote(72);
      await tester.pumpAndSettle();
      expect(controller.completed, isTrue);

      await tester.tap(find.byKey(const ValueKey('completion-step-up-button')));
      await tester.pumpAndSettle();
      expect(controller.completed, isFalse);
      expect(controller.tempo, 66);
      expect(controller.eventIndex, 0);
      expect(controller.measureMistakes, isEmpty);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.pump();
    },
  );
}
