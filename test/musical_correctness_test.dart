// XML fixtures intentionally concatenate complete measure/note fragments.
// ignore_for_file: prefer_interpolation_to_compose_strings

import 'package:flutter/material.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart' as notation;
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/main.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'music_xml_edge_cases_test.dart' show parseXml, scoreXml;

String note(
  String step, {
  int duration = 1,
  String tie = '',
  int voice = 1,
  int alter = 0,
}) =>
    '''
<note><pitch><step>$step</step><alter>$alter</alter><octave>4</octave></pitch>
<duration>$duration</duration>$tie<voice>$voice</voice><type>quarter</type><staff>1</staff></note>''';
String measure(int n, String body) => '<measure number="$n">$body</measure>';
const forward =
    '<barline location="left"><repeat direction="forward"/></barline>';
const backward =
    '<barline location="right"><repeat direction="backward"/></barline>';

void main() {
  test(
    'ties merge only practice durations and preserve every engraved note',
    () {
      final piece = parseXml(
        scoreXml(
          measure(1, note('C', tie: '<tie type="start"/>')) +
              measure(
                2,
                note('C', tie: '<tie type="stop"/><tie type="start"/>'),
              ) +
              measure(3, note('C', tie: '<tie type="stop"/>')),
        ),
      );
      expect(piece.events, hasLength(1));
      expect(piece.events.single.durationDivisions, 3);
      expect(
        piece.scoreMeasures.map((m) => m.elements.single.durationDivisions),
        [1, 1, 1],
      );
      expect(
        piece.scoreMeasures.map(
          (m) => m.elements.single.notes.single.durationDivisions,
        ),
        [1, 1, 1],
      );
    },
  );

  test('a tie in one voice never consumes an attack in another voice', () {
    final piece = parseXml(
      scoreXml(
        measure(
          1,
          note('C', tie: '<tie type="start"/>') +
              note('C', tie: '<tie type="stop"/>') +
              '<backup><duration>2</duration></backup><forward><duration>1</duration></forward>' +
              note('C', voice: 2),
        ),
      ),
    );
    expect(piece.events, hasLength(2));
    expect(piece.events.first.noteDetails.single.durationDivisions, 2);
    expect(piece.events.last.noteDetails.single.voice, '2');
  });

  test(
    'ordinary repeats preserve printed measure indices and source positions',
    () {
      final piece = parseXml(
        scoreXml(
          measure(1, forward + note('C')) + measure(2, note('D') + backward),
        ),
      );
      expect(piece.events.map((e) => e.notes.single), [60, 62, 60, 62]);
      expect(piece.events.map((e) => e.tick), [0, 1, 2, 3]);
      expect(piece.events.map((e) => e.sourceTick), [0, 1, 0, 1]);
      expect(piece.events.map((e) => e.measureIndex), [0, 1, 0, 1]);
      expect(piece.scoreMeasures, hasLength(2));
    },
  );

  test('first and second endings choose the correct pass', () {
    final piece = parseXml(
      scoreXml(
        measure(1, forward + note('C')) +
            measure(
              2,
              '<barline location="left"><ending number="1" type="start"/></barline>' +
                  note('D') +
                  '<barline location="right"><ending number="1" type="stop"/><repeat direction="backward"/></barline>',
            ) +
            measure(
              3,
              '<barline location="left"><ending number="2" type="start"/></barline>' +
                  note('E') +
                  '<barline location="right"><ending number="2" type="stop"/></barline>',
            ),
      ),
    );
    expect(piece.events.map((e) => e.notes.single), [60, 62, 60, 64]);
  });

  test('nested repeat sections restart on each outer pass', () {
    final piece = parseXml(
      scoreXml(
        measure(1, forward + note('C')) +
            measure(2, forward + note('D')) +
            measure(3, note('E') + backward) +
            measure(4, note('F') + backward),
      ),
    );
    expect(piece.events.map((e) => e.notes.single), [
      60,
      62,
      64,
      62,
      64,
      65,
      60,
      62,
      64,
      62,
      64,
      65,
    ]);
  });

  test(
    'tempo changes inside sustained notes are integrated and scale together',
    () {
      final piece = parseXml(
        scoreXml(
          measure(
            1,
            '<direction><sound tempo="60"/></direction>' +
                note('C', duration: 2) +
                '<backup><duration>1</duration></backup><direction><sound tempo="120"/></direction>',
          ),
        ),
      );
      expect(piece.secondsBetween(0, 2), closeTo(1.5, .0001));
      expect(piece.secondsBetween(0, 2, tempoScale: 2), closeTo(.75, .0001));
    },
  );

  test(
    'accidentals cancel, reappear and remain independent across octaves',
    () {
      final state = notation.AccidentalState(notation.KeySignature.cMajor);
      notation.Note n(int octave, notation.Accidental accidental) =>
          notation.Note(
            pitch: notation.Pitch(
              noteName: notation.NoteName.C,
              octave: octave,
              accidental: accidental,
            ),
            duration: const notation.NoteDuration.quarter(),
            startBeat: 0,
          );
      expect(state.shouldShow(n(4, notation.Accidental.sharp)), isTrue);
      expect(state.shouldShow(n(4, notation.Accidental.sharp)), isFalse);
      expect(state.shouldShow(n(4, notation.Accidental.natural)), isTrue);
      expect(state.shouldShow(n(4, notation.Accidental.sharp)), isTrue);
      expect(state.shouldShow(n(5, notation.Accidental.sharp)), isTrue);
    },
  );

  testWidgets('play after completion restarts the piece', (tester) async {
    final piece = parseXml(scoreXml(measure(1, '${note('C')}${note('D')}')));
    final controller = PracticeController()
      ..piece = piece
      ..tempo = 60;
    controller.setMode(PracticeMode.play);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.completed, isTrue);
    controller.togglePlayback();
    expect(controller.eventIndex, 0);
    expect(controller.playbackKeys, {60});
    controller.dispose();
    await tester.pump();
  });

  testWidgets('leading and trailing rests retain their playback time', (
    tester,
  ) async {
    final piece = parseXml(
      scoreXml(
        measure(
          1,
          '<direction><sound tempo="60"/></direction><note><rest/><duration>1</duration></note>' +
              note('C') +
              '<note><rest/><duration>1</duration></note>',
        ),
      ),
    );
    final controller = PracticeController()
      ..piece = piece
      ..tempo = 60;
    controller.setMode(PracticeMode.play);
    expect(controller.playbackKeys, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(controller.playbackKeys, {60});
    await tester.pump(const Duration(seconds: 1));
    expect(controller.playbackKeys, isEmpty);
    expect(controller.playbackPaused, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(controller.playbackPaused, isTrue);
    controller.dispose();
    await tester.pump();
  });

  testWidgets('engraving preserves C-flat, E-sharp and double accidentals', (
    tester,
  ) async {
    final piece = parseXml(
      scoreXml(
        measure(
          1,
          note('C', alter: -1) +
              note('E', alter: 1) +
              note('F', alter: 2) +
              note('B', alter: -2),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MusicNotationScoreView(
            piece: piece,
            currentIndex: 0,
            playbackNotes: const {},
            showTargets: true,
            visibleMeasureCount: 1,
            onSeekToEvent: (_) {},
          ),
        ),
      ),
    );
    final view = tester.widget<notation.GrandStaffNotationView>(
      find.byType(notation.GrandStaffNotationView),
    );
    expect(
      view.trebleMeasures.single.notes.map((n) => n.pitch.scientificName),
      ['C♭4', 'E♯4', 'F𝄪4', 'B𝄫4'],
    );
  });
}
