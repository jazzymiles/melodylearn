import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final bravura = FontLoader('packages/flutter_music_notation/Bravura')
      ..addFont(
        rootBundle.load(
          'packages/flutter_music_notation/assets/fonts/Bravura.otf',
        ),
      );
    final petaluma = FontLoader('packages/flutter_music_notation/Petaluma')
      ..addFont(
        rootBundle.load(
          'packages/flutter_music_notation/assets/fonts/Petaluma.otf',
        ),
      );
    await Future.wait([bravura.load(), petaluma.load()]);
  });

  const time = TimeSignature.threeFour;
  const key = KeySignature.cMajor;

  Note note(int midi, double beat, [NoteDuration? duration]) {
    return Note(
      pitch: Pitch.fromMidiNumber(midi),
      duration: duration ?? const NoteDuration.quarter(),
      startBeat: beat,
    );
  }

  test('grand staff uses one shared rhythmic column map', () {
    final treble = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: key,
        notes: [note(72, 0), note(74, 0.5), note(76, 2)],
      ),
    ];
    final bass = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: key,
        notes: [note(48, 0), note(50, 1)],
      ),
    ];

    final layout = GrandStaffLayoutEngine.calculate(
      trebleMeasures: treble,
      bassMeasures: bass,
      staffSpaceSize: 10,
      leftMargin: 18,
      pixelsPerBeat: 50,
      measureSpacing: 18,
    );
    final measure = layout.measures.single;

    expect(measure.columns.map((column) => column.beat), [0, 0.5, 1, 2]);
    expect(measure.xForBeat(1), isNotNull);
    expect(measure.endX, greaterThan(measure.xForBeat(2)!));
  });

  test('rhythmic distance grows with beat distance', () {
    final measures = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: key,
        notes: [note(72, 0), note(74, 0.5), note(76, 2)],
      ),
    ];
    final layout = GrandStaffLayoutEngine.calculate(
      trebleMeasures: measures,
      bassMeasures: measures,
      staffSpaceSize: 10,
      leftMargin: 18,
      pixelsPerBeat: 50,
      measureSpacing: 18,
    );
    final measure = layout.measures.single;
    final shortDistance = measure.xForBeat(0.5)! - measure.xForBeat(0)!;
    final longDistance = measure.xForBeat(2)! - measure.xForBeat(0.5)!;

    expect(longDistance, greaterThan(shortDistance));
  });

  test('hit testing uses the same calculated beat columns', () {
    final measures = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: key,
        notes: [note(72, 0), note(74, 1), note(76, 2)],
      ),
    ];
    final layout = GrandStaffLayoutEngine.calculate(
      trebleMeasures: measures,
      bassMeasures: measures,
      staffSpaceSize: 10,
      leftMargin: 18,
      pixelsPerBeat: 50,
      measureSpacing: 18,
    );
    final beatTwoX = layout.measures.single.xForBeat(2)!;

    expect(layout.nearestBeatForX(beatTwoX + 2), 2);
  });

  test('visible measures justify to the score viewport', () {
    final measures = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: key,
        notes: [note(72, 0), note(74, 1), note(76, 2)],
      ),
    ];
    final layout = GrandStaffLayoutEngine.calculate(
      trebleMeasures: measures,
      bassMeasures: measures,
      staffSpaceSize: 10,
      leftMargin: 18,
      pixelsPerBeat: 50,
      measureSpacing: 18,
      minimumContentWidth: 900,
    );

    expect(layout.contentWidth, 900);
    expect(layout.measures.single.endX, 880);
    expect(layout.nearestBeatForX(layout.measures.single.xForBeat(1)!), 1);
  });

  test('pickup measure remains narrower than a full measure', () {
    final measures = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: key,
        notes: [note(72, 0, const NoteDuration.eighth())],
      ),
      Measure(
        number: 1,
        timeSignature: time,
        keySignature: key,
        notes: [note(72, 0.5), note(74, 1.5), note(76, 2.5)],
      ),
    ];
    final layout = GrandStaffLayoutEngine.calculate(
      trebleMeasures: measures,
      bassMeasures: measures,
      staffSpaceSize: 10,
      leftMargin: 18,
      pixelsPerBeat: 50,
      measureSpacing: 18,
      minimumContentWidth: 900,
    );
    final pickupWidth =
        layout.measures.first.endX - layout.measures.first.startX;
    final fullWidth = layout.measures.last.endX - layout.measures.last.startX;

    expect(fullWidth, greaterThan(pickupWidth * 2));
  });

  testWidgets('grand staff view renders and reports a tapped beat', (
    tester,
  ) async {
    final measures = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: key,
        notes: [note(72, 0), note(74, 1), note(76, 2)],
      ),
    ];
    double? tappedBeat;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GrandStaffNotationView(
            trebleMeasures: measures,
            bassMeasures: measures,
            config: const NotationConfig(
              width: 900,
              height: 280,
              staffSpaceSize: 10,
              leftMargin: 18,
              noteWidth: 50,
              measureSpacing: 18,
            ),
            onBeatTap: (beat) => tappedBeat = beat,
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(220, 140));
    await tester.pump();
    expect(tappedBeat, isNotNull);
  });

  testWidgets('grand staff visual baseline', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1031, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final treble = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: const KeySignature(accidentals: 2),
        notes: [
          note(66, 0, const NoteDuration.eighth()),
          note(69, 0.5, const NoteDuration.eighth()),
          note(71, 1, const NoteDuration.quarter()),
          note(74, 2, const NoteDuration.quarter()),
        ],
      ),
      Measure(
        number: 1,
        timeSignature: time,
        keySignature: const KeySignature(accidentals: 2),
        notes: [
          note(73, 3, const NoteDuration.half()),
          note(74, 5, const NoteDuration.quarter()),
        ],
        endBarline: BarlineType.final_,
      ),
    ];
    final bass = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: const KeySignature(accidentals: 2),
        notes: [
          note(38, 0, const NoteDuration.half()),
          note(45, 2, const NoteDuration.quarter()),
        ],
      ),
      Measure(
        number: 1,
        timeSignature: time,
        keySignature: const KeySignature(accidentals: 2),
        notes: [
          note(42, 3, const NoteDuration.half()),
          note(45, 5, const NoteDuration.quarter()),
        ],
        endBarline: BarlineType.final_,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ColoredBox(
          color: const Color(0xfff9fafb),
          child: Center(
            child: GrandStaffNotationView(
              trebleMeasures: treble,
              bassMeasures: bass,
              activeTrebleNotes: {treble.first.notes[1]},
              config: const NotationConfig(
                width: 1000,
                height: 320,
                padding: EdgeInsets.all(12),
                staffSpaceSize: 10,
                leftMargin: 18,
                noteWidth: 54,
                measureSpacing: 18,
                activeNoteColor: Color(0xff4f39f6),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(GrandStaffNotationView),
      matchesGoldenFile('goldens/grand_staff_baseline.png'),
    );
  });

  testWidgets('beams and ties visual baseline', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1031, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const eighth = NoteDuration.eighth();
    const sixteenth = NoteDuration.sixteenth();
    const begin = BeamMark(number: 1, state: BeamState.begin);
    const continuing = BeamMark(number: 1, state: BeamState.continue_);
    const end = BeamMark(number: 1, state: BeamState.end);
    const secondBegin = BeamMark(number: 2, state: BeamState.begin);
    const secondContinue = BeamMark(number: 2, state: BeamState.continue_);
    const secondEnd = BeamMark(number: 2, state: BeamState.end);

    Note engravedNote(
      int midi,
      double beat,
      NoteDuration duration, {
      List<BeamMark> beams = const [],
      bool tieStart = false,
      bool tieStop = false,
      String voice = '1',
    }) {
      return Note(
        pitch: Pitch.fromMidiNumber(midi),
        duration: duration,
        startBeat: beat,
        beams: beams,
        tieStart: tieStart,
        tieStop: tieStop,
        voice: voice,
      );
    }

    final treble = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: const KeySignature(accidentals: 2),
        notes: [
          engravedNote(72, 0, eighth, beams: const [begin], tieStart: true),
          engravedNote(76, 0.5, eighth, beams: const [end]),
          engravedNote(72, 1, const NoteDuration.quarter(), tieStop: true),
          engravedNote(69, 2, sixteenth, beams: const [begin, secondBegin]),
          engravedNote(
            71,
            2.25,
            sixteenth,
            beams: const [continuing, secondContinue],
          ),
          engravedNote(
            74,
            2.5,
            sixteenth,
            beams: const [continuing, secondContinue],
          ),
          engravedNote(73, 2.75, sixteenth, beams: const [end, secondEnd]),
        ],
        endBarline: BarlineType.final_,
      ),
    ];
    final bass = [
      Measure(
        number: 0,
        timeSignature: time,
        keySignature: const KeySignature(accidentals: 2),
        notes: [
          engravedNote(45, 0, const NoteDuration.half()),
          engravedNote(52, 0, const NoteDuration.quarter(), voice: '2'),
          engravedNote(50, 2, const NoteDuration.quarter()),
        ],
        endBarline: BarlineType.final_,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ColoredBox(
          color: const Color(0xfff9fafb),
          child: Center(
            child: GrandStaffNotationView(
              trebleMeasures: treble,
              bassMeasures: bass,
              config: const NotationConfig(
                width: 1000,
                height: 320,
                padding: EdgeInsets.all(12),
                staffSpaceSize: 10,
                leftMargin: 18,
                noteWidth: 70,
                measureSpacing: 18,
                activeNoteColor: Color(0xff4f39f6),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(GrandStaffNotationView),
      matchesGoldenFile('goldens/grand_staff_beams_ties.png'),
    );
  });
}
