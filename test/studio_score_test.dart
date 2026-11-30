import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart' as notation;
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/main.dart';

Piece _score({String metadata = ''}) => MxlParser.parse(
  Uint8List.fromList(
    utf8.encode('''<?xml version="1.0"?>
<score-partwise version="4.0">
  $metadata
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">
    ${['C', 'D', 'E'].indexed.map((item) => '''
    <measure number="${item.$1 + 1}">
      <attributes><divisions>1</divisions></attributes>
      <note><pitch><step>${item.$2}</step><octave>4</octave></pitch>
        <duration>4</duration><type>whole</type></note>
    </measure>''').join()}
  </part>
</score-partwise>'''),
  ),
  'Imported score.musicxml',
);

void main() {
  test(
    'score heading uses source metadata and leaves absent composer unset',
    () {
      final cases = [
        (
          '''<work><work-title>Gymnopédie No. 1</work-title></work>
        <identification><creator type="composer"> Erik Satie </creator>
          <creator type="arranger">Someone else</creator></identification>''',
          'Gymnopédie No. 1',
          'Erik Satie',
        ),
        (
          '''<movement-title>Adagio</movement-title>
        <credit page="1"><credit-type>composer</credit-type>
          <credit-words>Source composer</credit-words></credit>''',
          'Adagio',
          'Source composer',
        ),
        (
          '''<work><work-title>Complete work</work-title></work>
        <credit page="1"><credit-type>title</credit-type>
          <credit-words>Printed title</credit-words></credit>''',
          'Printed title',
          null,
        ),
        ('', 'Imported score', null),
      ];
      for (final (metadata, title, composer) in cases) {
        final piece = _score(metadata: metadata);
        expect(piece.title, title);
        expect(piece.composer, composer);
      }
    },
  );

  testWidgets('score page stays stable, follows notes and seeks across pages', (
    tester,
  ) async {
    final piece = _score();
    int? soughtEvent;
    Future<void> showEvent(int index) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                height: 280,
                child: MusicNotationScoreView(
                  piece: piece,
                  currentIndex: index,
                  playbackNotes: const {},
                  showTargets: true,
                  showHeader: false,
                  visibleMeasureCount: 2,
                  onSeekToEvent: (value) => soughtEvent = value,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    notation.GrandStaffNotationView notationView() =>
        tester.widget(find.byType(notation.GrandStaffNotationView));
    Finder horizontalViewport() => find.descendant(
      of: find.byType(notation.GrandStaffNotationView),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      ),
    );

    await showEvent(0);
    expect(notationView().measureLabels, ['1', '2', '3']);
    expect(notationView().activeTrebleNotes.single.pitch.midiNumber, 60);
    await showEvent(1);
    expect(notationView().measureLabels, ['1', '2', '3']);
    expect(notationView().activeTrebleNotes.single.pitch.midiNumber, 62);
    final offsetAtEvent1 = tester
        .widget<SingleChildScrollView>(horizontalViewport())
        .controller!
        .offset;
    expect(
      offsetAtEvent1,
      greaterThan(0),
      reason: 'Continuous ribbon scrolls smoothly to keep lookahead visible.',
    );
    await tester.tapAt(tester.getRect(horizontalViewport()).centerLeft + const Offset(90, 0));
    expect(soughtEvent, isNotNull);

    await showEvent(2);
    expect(notationView().measureLabels, ['1', '2', '3']);
    expect(notationView().activeTrebleNotes.single.pitch.midiNumber, 64);
    expect(
      tester
          .widget<SingleChildScrollView>(horizontalViewport())
          .controller!
          .offset,
      greaterThanOrEqualTo(offsetAtEvent1),
    );
    await tester.tapAt(tester.getRect(horizontalViewport()).centerRight - const Offset(30, 0));
    expect(soughtEvent, 2);
    expect(tester.takeException(), isNull);
  });
}
