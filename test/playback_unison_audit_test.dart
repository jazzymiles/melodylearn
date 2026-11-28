import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/models/piece.dart';
import 'package:melodylearn/services/playback_notes.dart';

import 'music_xml_edge_cases_test.dart' show parseXml, scoreXml;
import 'practice_controller_audit_test.dart' show RecordingSoundfont;

void main() {
  testWidgets('a shorter unison voice does not cut off a longer held voice', (
    tester,
  ) async {
    final calls = <String>[];
    final notes = PlaybackNotes(
      onNoteOn: (midi) => calls.add('on $midi'),
      onNoteOff: (midi) => calls.add('off $midi'),
    );
    notes.play(60, const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
    notes.play(60, const Duration(seconds: 1));
    expect(calls, ['on 60', 'off 60', 'on 60']);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, ['on 60', 'off 60', 'on 60']);
    await tester.pump(const Duration(seconds: 2));
    expect(calls, ['on 60', 'off 60', 'on 60', 'off 60']);
  });

  testWidgets('pause cancels every outstanding unison lifetime', (
    tester,
  ) async {
    final calls = <String>[];
    final notes = PlaybackNotes(
      onNoteOn: (midi) => calls.add('on $midi'),
      onNoteOff: (midi) => calls.add('off $midi'),
    );
    notes.play(60, const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
    notes.play(60, const Duration(seconds: 1));
    notes.cancelAll();
    calls.clear();
    notes.play(60, const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 3));
    expect(calls, ['on 60']);
    await tester.pump(const Duration(seconds: 2));
    expect(calls, ['on 60', 'off 60']);
  });

  testWidgets('playback keeps a shared pitch until the longest voice ends', (
    tester,
  ) async {
    final soundfont = RecordingSoundfont();
    final controller = PracticeController(soundfont: soundfont)
      ..tempo = 60
      ..piece = parseXml(
        scoreXml('''
          <measure number="1">
            <direction><sound tempo="60"/></direction>
            <note><pitch><step>C</step><octave>4</octave></pitch>
              <duration>4</duration><voice>1</voice></note>
            <backup><duration>4</duration></backup>
            <forward><duration>1</duration></forward>
            <note><pitch><step>C</step><octave>4</octave></pitch>
              <duration>1</duration><voice>2</voice></note>
          </measure>
        '''),
      );
    controller.setMode(PracticeMode.play);
    await tester.pump(const Duration(seconds: 1));
    soundfont.calls.clear();
    await tester.pump(const Duration(seconds: 1));
    expect(controller.playbackKeys, {60});
    expect(soundfont.calls, isEmpty);
    expect(controller.completed, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.playbackKeys, isEmpty);
    expect(controller.completed, isTrue);
    expect(soundfont.calls, contains('off 60'));
    controller.dispose();
  });
}
