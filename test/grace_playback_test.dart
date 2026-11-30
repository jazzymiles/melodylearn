import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/models/piece.dart';
import 'package:melodylearn/services/mxl_parser.dart';

import 'music_xml_edge_cases_test.dart' show parseXml, pitchedNote, scoreXml;
import 'practice_controller_audit_test.dart' show RecordingSoundfont;

void main() {
  test(
    'the Gnossienne includes all 100 timed ornaments from the Mutopia MIDI',
    () {
      final file = File('musicfiles/Gnossienne_No._1.mxl');
      final piece = MxlParser.parse(file.readAsBytesSync(), file.path);
      final graces = piece.gracesByStepTick.values.expand((notes) => notes);
      expect(piece.divisions, 384);
      expect(graces, hasLength(100));
      expect(graces.where((g) => g.endTick - g.tick == 43), hasLength(88));
      expect(graces.where((g) => g.endTick - g.tick == 37), hasLength(12));
      final engraved = piece.scoreMeasures
          .expand((measure) => measure.elements)
          .where((element) => element.isGrace);
      expect(engraved, hasLength(100));
      for (final element in engraved) {
        final note = element.notes.single;
        expect(
          graces.any((g) => g.note == note && g.tick == element.tick - 44),
          isTrue,
        );
        expect(element.graceSlash, isTrue);
      }
    },
  );

  testWidgets(
    'Listen plays a timed grace between required notes and cancels it on pause',
    (tester) async {
      final piece = parseXml(
        scoreXml('''<measure number="1">
      <attributes><divisions>100</divisions></attributes>
      <direction><sound tempo="60"/></direction>
      ${pitchedNote('C', 100)}
      <note attack="-20" release="-5"><grace slash="yes"/>
        <pitch><step>D</step><octave>4</octave></pitch><type>eighth</type></note>
      ${pitchedNote('E', 100)}
    </measure>'''),
      );
      expect(piece.events.map((event) => event.notes), [
        [60],
        [64],
      ]);
      final sound = RecordingSoundfont();
      final controller = PracticeController(soundfont: sound)
        ..piece = piece
        ..tempo = 60;
      addTearDown(controller.dispose);
      controller.setMode(PracticeMode.play);
      await tester.pump(const Duration(milliseconds: 799));
      expect(sound.calls, isNot(contains('on 62')));
      await tester.pump(const Duration(milliseconds: 1));
      expect(sound.calls.last, 'on 62');
      await tester.pump(const Duration(milliseconds: 150));
      expect(sound.calls.last, 'off 62');
      await tester.pump(const Duration(milliseconds: 50));
      expect(sound.calls.last, 'on 64');
      controller.seekToEvent(0);
      controller.togglePlayback();
      sound.calls.clear();
      await tester.pump(const Duration(seconds: 2));
      expect(sound.calls, isEmpty);
    },
  );
}
