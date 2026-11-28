import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/main.dart';

void main() {
  testWidgets('MelodyLearn shell renders', (tester) async {
    await tester.pumpWidget(const MelodyLearnApp());
    await tester.pump();

    expect(find.text('MelodyLearn'), findsOneWidget);
    expect(find.byTooltip(L10n.openScore), findsOneWidget);
  });

  test('key signature names are exposed', () {
    expect(keyName(0), 'C major / A minor');
    expect(keyName(3), 'A major / F# minor');
  });

  test('MIDI sustain pedal CC64 is decoded on every channel', () {
    final down = decodeMidiMessage(Uint8List.fromList([0xb3, 64, 127]));
    final up = decodeMidiMessage(Uint8List.fromList([0xb3, 64, 0]));

    expect(down?.type, MidiMessageType.sustain);
    expect(down?.channel, 3);
    expect(down?.data2, 127);
    expect(up?.type, MidiMessageType.sustain);
    expect(up?.data2, 0);
  });

  test('MIDI note-on velocity zero remains note-off', () {
    final message = decodeMidiMessage(Uint8List.fromList([0x90, 60, 0]));

    expect(message?.type, MidiMessageType.noteOff);
    expect(message?.data1, 60);
  });

  test('unrelated MIDI controllers are ignored', () {
    final message = decodeMidiMessage(Uint8List.fromList([0xb0, 1, 127]));

    expect(message, isNull);
  });
}
