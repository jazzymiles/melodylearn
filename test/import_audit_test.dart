import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/services/mxl_parser.dart';

String _score(String contents, {String title = ''}) =>
    '''
<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work><work-title>$title</work-title></work>
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1"><measure number="1">
    <attributes><divisions>4</divisions><clef><sign>G</sign><line>2</line></clef></attributes>
    $contents
  </measure></part>
</score-partwise>''';

String _note(String step, {int octave = 4, String staff = ''}) =>
    '''
<note><pitch><step>$step</step><octave>$octave</octave></pitch>
  <duration>4</duration><type>quarter</type>$staff</note>''';

String _metronome(String beat, int bpm, {int dots = 0, String sound = ''}) =>
    '''
<direction><direction-type><metronome>
  <beat-unit>$beat</beat-unit>${'<beat-unit-dot/>' * dots}<per-minute>$bpm</per-minute>
</metronome></direction-type>$sound</direction>''';

Uint8List _utf16(String xml, {required bool littleEndian, bool bom = true}) {
  final units = xml.replaceFirst('UTF-8', 'UTF-16').codeUnits;
  return Uint8List.fromList([
    if (bom) ...littleEndian ? [0xff, 0xfe] : [0xfe, 0xff],
    for (final unit in units)
      ...littleEndian ? [unit & 0xff, unit >> 8] : [unit >> 8, unit & 0xff],
  ]);
}

void main() {
  test('a low note stays on a single treble staff', () {
    final piece = MxlParser.parse(
      Uint8List.fromList(
        utf8.encode(
          _score('''
        ${_note('B', octave: 3)}${_note('D')}
        <note><rest/><duration>4</duration><type>quarter</type></note>
      '''),
        ),
      ),
      'exercise.musicxml',
    );
    expect(piece.events.map((event) => event.notes.single), [59, 62]);
    expect(piece.scoreMeasures.single.elements.map((e) => e.staff), [1, 1, 1]);
  });

  test('explicit staff assignments and omitted chord staff remain intact', () {
    final piece = MxlParser.parse(
      Uint8List.fromList(
        utf8.encode(
          _score('''
        ${_note('C', staff: '<staff>2</staff>')}
        <note><chord/><pitch><step>E</step><octave>4</octave></pitch>
          <duration>4</duration><type>quarter</type></note>
      '''),
        ),
      ),
      'exercise.musicxml',
    );
    expect(piece.events.single.noteDetails.map((note) => note.staff), [2, 2]);
  });

  for (final (beat, dots, bpm, quarterBpm) in [
    ('quarter', 0, 96, 96),
    ('half', 0, 60, 120),
    ('eighth', 0, 120, 60),
    ('quarter', 1, 60, 90),
    ('quarter', 2, 80, 140),
  ]) {
    test('metronome $beat with $dots dots sets playback tempo', () {
      final piece = MxlParser.parse(
        Uint8List.fromList(
          utf8.encode(
            _score('''
          ${_metronome(beat, bpm, dots: dots)}${_note('C')}
        '''),
          ),
        ),
        'exercise.musicxml',
      );
      expect(piece.tempo, quarterBpm);
      expect(piece.secondsBetween(0, 4), closeTo(60 / quarterBpm, .000001));
    });
  }

  test('explicit playback tempo takes precedence over metronome display', () {
    final piece = MxlParser.parse(
      Uint8List.fromList(
        utf8.encode(
          _score('''
        ${_metronome('half', 60, sound: '<sound tempo="100"/>')}${_note('C')}
      '''),
        ),
      ),
      'exercise.musicxml',
    );
    expect(piece.tempo, 100);
  });

  test('a metronome change takes effect at its position in the measure', () {
    final piece = MxlParser.parse(
      Uint8List.fromList(
        utf8.encode(
          _score('''
        ${_metronome('quarter', 60)}${_note('C')}
        ${_metronome('quarter', 120)}${_note('D')}
      '''),
        ),
      ),
      'exercise.musicxml',
    );
    expect(piece.secondsBetween(0, 8), closeTo(1.5, .000001));
  });

  test('a tied metronome beat combines its note lengths', () {
    final piece = MxlParser.parse(
      Uint8List.fromList(
        utf8.encode(
          _score('''
        <direction><direction-type><metronome>
          <beat-unit>quarter</beat-unit>
          <beat-unit-tied><beat-unit>eighth</beat-unit></beat-unit-tied>
          <per-minute>60</per-minute>
        </metronome></direction-type></direction>${_note('C')}
      '''),
        ),
      ),
      'exercise.musicxml',
    );
    expect(piece.tempo, 90);
  });

  for (final littleEndian in [true, false]) {
    test('UTF-16 ${littleEndian ? 'LE' : 'BE'} MusicXML preserves Unicode', () {
      final piece = MxlParser.parse(
        _utf16(
          _score(_note('C'), title: 'Этюд 🎹'),
          littleEndian: littleEndian,
        ),
        'exercise.musicxml',
      );
      expect(piece.title, 'Этюд 🎹');
      expect(piece.events.single.notes, [60]);
    });

    test('explicit UTF-16 ${littleEndian ? 'LE' : 'BE'} can omit the BOM', () {
      final xml = _score(
        _note('C'),
      ).replaceFirst('UTF-8', littleEndian ? 'UTF-16LE' : 'UTF-16BE');
      final piece = MxlParser.parse(
        _utf16(xml, littleEndian: littleEndian, bom: false),
        'exercise.musicxml',
      );
      expect(piece.events.single.notes, [60]);
    });
  }

  test('incomplete UTF-16 input reports a format error', () {
    final bytes = _utf16(_score(_note('C')), littleEndian: true);
    expect(
      () => MxlParser.parse(bytes.sublist(0, bytes.length - 1), 'exercise.xml'),
      throwsFormatException,
    );
  });

  test('MXL decodes UTF-16 score and container independently', () {
    final container = _utf16(
      '''<?xml version="1.0" encoding="UTF-8"?>
      <container><rootfiles><rootfile full-path="score.musicxml"
        media-type="application/vnd.recordare.musicxml+xml"/></rootfiles></container>''',
      littleEndian: false,
    );
    final score = _utf16(_score(_note('C')), littleEndian: true);
    final archive = Archive()
      ..add(ArchiveFile('META-INF/container.xml', container.length, container))
      ..add(ArchiveFile('score.musicxml', score.length, score));
    final piece = MxlParser.parse(
      Uint8List.fromList(ZipEncoder().encode(archive)),
      'exercise.mxl',
    );
    expect(piece.events.single.notes, [60]);
  });

  test('fallback title strips uppercase MusicXML extensions', () {
    final piece = MxlParser.parse(
      Uint8List.fromList(utf8.encode(_score(_note('C')))),
      'Exercise.MUSICXML',
    );
    expect(piece.title, 'Exercise');
  });
}
