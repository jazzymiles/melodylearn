import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/main.dart';

String scoreXml(String measures) =>
    '''<?xml version="1.0"?>
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">$measures</part>
</score-partwise>''';

String pitchedNote(String step, int duration) =>
    '''
<note><pitch><step>$step</step><octave>4</octave></pitch>
<duration>$duration</duration><type>quarter</type></note>''';

Piece parseXml(String xml) =>
    MxlParser.parse(Uint8List.fromList(utf8.encode(xml)), 'test.musicxml');

void main() {
  test(
    'division changes keep one consistent playback and engraving timeline',
    () {
      final piece = parseXml(
        scoreXml('''
      <measure number="1"><attributes><divisions>2</divisions></attributes>
        ${pitchedNote('C', 2)}</measure>
      <measure number="2"><attributes><divisions>3</divisions></attributes>
        ${pitchedNote('D', 3)}
        <forward><duration>3</duration></forward>
        ${pitchedNote('E', 3)}
        <backup><duration>9</duration></backup>
        ${pitchedNote('G', 3)}
      </measure>'''),
      );

      expect(piece.events.map((e) => e.tick / piece.divisions), [0, 1, 3]);
      expect(piece.events[1].notes, [62, 67]);
      expect(piece.events.map((e) => e.durationDivisions / piece.divisions), [
        1,
        1,
        1,
      ]);
      expect(
        piece.scoreMeasures.map((m) => (m.endTick - m.startTick) / m.divisions),
        [1, 3],
      );
    },
  );

  test('division changes inside a measure preserve note spacing', () {
    final piece = parseXml(
      scoreXml('''<measure number="1">
      <attributes><divisions>2</divisions></attributes>${pitchedNote('C', 2)}
      <attributes><divisions>4</divisions></attributes>${pitchedNote('D', 4)}
    </measure>'''),
    );
    final measure = piece.scoreMeasures.single;
    expect(measure.elements.map((e) => e.tick / measure.divisions), [0, 1]);
    expect(
      measure.elements.map((e) => e.durationDivisions / measure.divisions),
      [1, 1],
    );
  });

  test('nonpositive divisions produce a useful parse error', () {
    for (final divisions in [0, -1]) {
      expect(
        () => parseXml(
          scoreXml('''<measure number="1">
        <attributes><divisions>$divisions</divisions></attributes>
        ${pitchedNote('C', 1)}</measure>'''),
        ),
        throwsFormatException,
      );
    }
  });

  test('MXL without a manifest accepts a musicxml extension', () {
    final xml = scoreXml(
      '<measure number="1">${pitchedNote('C', 1)}</measure>',
    );
    final archive = Archive()..add(ArchiveFile.string('score.musicxml', xml));
    final piece = MxlParser.parse(
      Uint8List.fromList(ZipEncoder().encode(archive)),
      'test.mxl',
    );
    expect(piece.events.single.notes, [60]);
  });

  test('MXL selects the MusicXML root rather than an auxiliary rootfile', () {
    final archive = Archive()
      ..add(
        ArchiveFile.string('META-INF/container.xml', '''
        <container><rootfiles>
          <rootfile full-path="preview.pdf" media-type="application/pdf"/>
          <rootfile full-path="score.musicxml" media-type="application/vnd.recordare.musicxml+xml"/>
        </rootfiles></container>'''),
      )
      ..add(ArchiveFile.string('preview.pdf', '%PDF-1.4'))
      ..add(
        ArchiveFile.string(
          'score.musicxml',
          scoreXml('<measure number="1">${pitchedNote('C', 1)}</measure>'),
        ),
      );
    expect(
      MxlParser.parse(
        Uint8List.fromList(ZipEncoder().encode(archive)),
        'test.mxl',
      ).events.single.notes,
      [60],
    );
  });

  test(
    'missing score in MXL reports an archive error instead of parsing ZIP as XML',
    () {
      final archive = Archive()
        ..add(
          ArchiveFile.string(
            'META-INF/container.xml',
            '''
      <container><rootfiles><rootfile full-path="missing.xml"/></rootfiles></container>''',
          ),
        );
      expect(
        () => MxlParser.parse(
          Uint8List.fromList(ZipEncoder().encode(archive)),
          'test.mxl',
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            L10n.noMusicXmlInMxl(),
          ),
        ),
      );
    },
  );
}
