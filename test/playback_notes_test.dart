import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/services/playback_notes.dart';

void main() {
  testWidgets('long notes survive later events and still receive note-off', (
    tester,
  ) async {
    final messages = <String>[];
    final notes = PlaybackNotes(
      onNoteOn: (midi) => messages.add('on $midi'),
      onNoteOff: (midi) => messages.add('off $midi'),
    );
    notes.play(48, const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 500));
    notes.play(72, const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(messages, ['on 48', 'on 72', 'off 72']);
    await tester.pump(const Duration(seconds: 1));
    expect(messages.last, 'off 48');
  });

  testWidgets(
    'repeated pitch retriggers without a stale timer cutting it off',
    (tester) async {
      final messages = <String>[];
      final notes = PlaybackNotes(
        onNoteOn: (midi) => messages.add('on $midi'),
        onNoteOff: (midi) => messages.add('off $midi'),
      );
      notes.play(60, const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      notes.play(60, const Duration(seconds: 1));
      expect(messages, ['on 60', 'off 60', 'on 60']);
      await tester.pump(const Duration(milliseconds: 500));
      expect(messages, hasLength(3));
      await tester.pump(const Duration(milliseconds: 500));
      expect(messages.last, 'off 60');
      expect(messages, hasLength(4));
    },
  );

  testWidgets('stop and seek cancel all pending releases', (tester) async {
    final released = <int>[];
    final notes = PlaybackNotes(onNoteOn: (_) {}, onNoteOff: released.add);
    notes.play(60, const Duration(seconds: 1));
    notes.cancelAll();
    notes.play(64, const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(released, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(released, [64]);
  });
}
