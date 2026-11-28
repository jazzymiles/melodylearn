import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/services/soundfont_service.dart';

import 'music_xml_edge_cases_test.dart' show parseXml, scoreXml;

class RecordingSoundfont extends SoundfontService {
  final calls = <String>[];

  @override
  Future<void> playSound(int midi, int velocity) async => calls.add('on $midi');

  @override
  Future<void> stopSound(int midi) async => calls.add('off $midi');

  @override
  Future<void> stopAllSounding() async => calls.add('stop');

  @override
  Future<void> playMetronomeClick({bool accent = false}) async =>
      calls.add(accent ? 'click!' : 'click');

  @override
  Future<void> close() async => dispose();
}

String note(String step, {bool chord = false}) =>
    '''
  <note>${chord ? '<chord/>' : ''}
    <pitch><step>$step</step><octave>4</octave></pitch>
    <duration>1</duration><type>quarter</type>
  </note>''';

void main() {
  test('a shared chord pitch must be played again for the next event', () {
    final controller = PracticeController(soundfont: RecordingSoundfont())
      ..piece = parseXml(
        scoreXml('''
        <measure number="1">
          ${note('C')}${note('E', chord: true)}
          ${note('C')}${note('F', chord: true)}
          ${note('G')}
        </measure>'''),
      );
    addTearDown(controller.dispose);

    controller.pressNote(60);
    controller.pressNote(64);
    expect(controller.eventIndex, 1);
    controller.releaseNote(64);
    controller.pressNote(65);
    expect(controller.eventIndex, 1);
    controller.releaseNote(60);
    controller.pressNote(60);
    expect(controller.eventIndex, 2);
  });

  test('duplicate note-on cannot solve repeated notes without a release', () {
    final controller = PracticeController(soundfont: RecordingSoundfont())
      ..piece = parseXml(
        scoreXml('''
        <measure number="1">${note('C')}${note('C')}${note('D')}</measure>
      '''),
      );
    addTearDown(controller.dispose);

    controller.pressNote(60, sourceIsMidi: true);
    controller.pressNote(60, sourceIsMidi: true);
    expect(controller.eventIndex, 1);
    controller.releaseNote(60, sourceIsMidi: true);
    controller.pressNote(60, sourceIsMidi: true);
    expect(controller.eventIndex, 2);
  });

  test('onscreen release preserves a pitch still held on a MIDI keyboard', () {
    final soundfont = RecordingSoundfont();
    final controller = PracticeController(soundfont: soundfont);
    addTearDown(controller.dispose);

    controller.pressNote(60, sourceIsMidi: true);
    controller.pressNote(60);
    soundfont.calls.clear();
    controller.releaseNote(60);
    expect(controller.pressedKeys, {60});
    expect(soundfont.calls, isEmpty);
    controller.releaseNote(60, sourceIsMidi: true);
    expect(controller.pressedKeys, isEmpty);
    expect(soundfont.calls, ['off 60']);
  });

  test(
    'MIDI note ownership stays independent between channels and devices',
    () {
      final soundfont = RecordingSoundfont();
      final controller = PracticeController(soundfont: soundfont);
      addTearDown(controller.dispose);

      void packet(String device, int status) => controller.handleMidiBytes(
        Uint8List.fromList([status, 60, 100]),
        deviceId: device,
      );

      packet('keyboard', 0x90);
      packet('keyboard', 0x91);
      packet('other', 0x90);
      soundfont.calls.clear();
      packet('keyboard', 0x80);
      expect(controller.pressedKeys, {60});
      packet('keyboard', 0x81);
      expect(controller.pressedKeys, {60});
      expect(soundfont.calls, isEmpty);
      packet('other', 0x80);
      expect(controller.pressedKeys, isEmpty);
      expect(soundfont.calls, ['off 60']);
    },
  );

  test(
    'seek clears old input ownership so the same note can be played again',
    () {
      final controller = PracticeController(soundfont: RecordingSoundfont())
        ..piece = parseXml(
          scoreXml('''
        <measure number="1">${note('C')}${note('D')}</measure>
      '''),
        );
      addTearDown(controller.dispose);
      controller.pressNote(60);
      controller.seekToEvent(0);
      controller.pressNote(60);
      expect(controller.eventIndex, 1);
    },
  );

  test('a skipped first ending does not change the second ending tempo', () {
    final piece = parseXml(
      scoreXml('''
      <measure number="1">
        <barline location="left"><repeat direction="forward"/></barline>
        <direction><sound tempo="60"/></direction>${note('C')}
      </measure>
      <measure number="2">
        <barline location="left"><ending number="1" type="start"/></barline>
        <direction><sound tempo="120"/></direction>${note('D')}
        <barline location="right">
          <ending number="1" type="stop"/><repeat direction="backward"/>
        </barline>
      </measure>
      <measure number="3">
        <barline location="left"><ending number="2" type="start"/></barline>
        ${note('E')}
        <barline location="right"><ending number="2" type="stop"/></barline>
      </measure>
      <measure number="4">${note('F')}</measure>
    '''),
    );
    expect(piece.events.map((event) => event.notes.single), [
      60,
      62,
      60,
      64,
      65,
    ]);
    expect(piece.secondsBetween(3, 4), closeTo(1, .0001));
    expect(piece.secondsBetween(4, 5), closeTo(1, .0001));
  });
}
