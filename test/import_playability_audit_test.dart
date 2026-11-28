import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/main.dart';

Piece _parse(String notes) => MxlParser.parse(
  Uint8List.fromList(
    utf8.encode('''<?xml version="1.0"?>
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1"><measure number="1">
    <attributes><divisions>4</divisions></attributes>
    $notes
  </measure></part>
</score-partwise>'''),
  ),
  'exercise.musicxml',
);

String _note(
  String step, {
  String? alter,
  int octave = 4,
  bool grace = false,
  bool chord = false,
}) =>
    '''<note>
  ${grace ? '<grace slash="yes"/>' : ''}
  ${chord ? '<chord/>' : ''}
  <pitch><step>$step</step>${alter == null ? '' : '<alter>$alter</alter>'}<octave>$octave</octave></pitch>
  ${grace ? '' : '<duration>4</duration>'}
  <voice>1</voice><type>${grace ? 'eighth' : 'quarter'}</type><staff>1</staff>
</note>''';

void main() {
  for (final (alter, midi, accidental) in [
    ('-2.0', 58, '𝄫'),
    ('-1.0', 59, '♭'),
    ('0.0', 60, null),
    ('1.0', 61, '♯'),
    ('2.0', 62, '𝄪'),
  ]) {
    test('decimal semitone $alter preserves sounding and written pitch', () {
      final piece = _parse(_note('C', alter: alter));
      final detail = piece.events.single.noteDetails.single;
      expect(detail.midi, midi);
      expect(detail.alter, midi - 60);
      expect(detail.accidental, accidental);
      expect(
        piece.scoreMeasures.single.elements.single.notes.single.alter,
        midi - 60,
      );
    });
  }

  test('microtonal pitches are rejected instead of changed to naturals', () {
    for (final alter in ['0.5', '-0.5', '1.5']) {
      expect(
        () => _parse(_note('C', alter: alter)),
        throwsFormatException,
        reason: 'alter=$alter cannot be represented by a piano key',
      );
    }
  });

  test('unsupported accidentals cannot be engraved as natural notes', () {
    for (final alter in ['-3', '3']) {
      expect(
        () => _parse(_note('C', alter: alter)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            L10n.unsupportedPitch,
          ),
        ),
      );
    }
  });

  test('notes outside the piano range cannot become unreachable targets', () {
    expect(() => _parse(_note('B', octave: 9)), throwsFormatException);
    expect(
      () => _parse(_note('C', octave: 0, alter: '-13')),
      throwsFormatException,
    );
    expect(
      () => _parse(_note('G', octave: 0, alter: '1')),
      throwsFormatException,
    );
    expect(
      () => _parse(_note('C', octave: 8, alter: '1')),
      throwsFormatException,
    );
    expect(_parse(_note('A', octave: 0)).events.single.notes, [21]);
    expect(_parse(_note('C', octave: 8)).events.single.notes, [108]);
  });

  test('leading grace notes do not become a required chord', () {
    final piece = _parse(
      '${_note('D', grace: true)}${_note('E', grace: true)}${_note('C')}',
    );
    expect(piece.events, hasLength(1));
    expect(piece.events.single.notes, [60]);
    expect(piece.events.single.tick, 0);
    expect(piece.events.single.durationDivisions, 4);
    expect(piece.totalTicks, 4);
    final elements = piece.scoreMeasures.single.elements;
    expect(elements, hasLength(3));
    expect(elements.take(2).map((e) => e.durationDivisions), [0, 0]);
    expect(elements.expand((e) => e.notes).map((n) => n.midi), [62, 64, 60]);
  });

  test('a trailing grace chord adds no fake playback time or attack', () {
    final piece = _parse(
      '${_note('C')}${_note('D', grace: true)}${_note('F', grace: true, chord: true)}',
    );
    expect(piece.events, hasLength(1));
    expect(piece.events.single.notes, [60]);
    expect(piece.totalTicks, 4);
    final grace = piece.scoreMeasures.single.elements.last;
    expect(grace.notes.map((n) => n.midi), [62, 65]);
    expect(grace.durationDivisions, 0);
    expect(grace.notes.map((n) => n.durationDivisions), [0, 0]);
  });

  test('grace and ordinary chords keep independent engraved notes', () {
    final piece = _parse(
      '${_note('D', grace: true)}${_note('F', grace: true, chord: true)}'
      '${_note('C')}${_note('E', chord: true)}',
    );
    expect(piece.events.single.notes, [60, 64]);
    final elements = piece.scoreMeasures.single.elements;
    expect(elements, hasLength(2));
    expect(elements.first.notes.map((n) => n.midi), [62, 65]);
    expect(elements.last.notes.map((n) => n.midi), [60, 64]);
  });
}
