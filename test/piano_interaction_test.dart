import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/piano/piano_keyboard.dart';

void main() {
  testWidgets('held piano pointers release independently across collapse', (
    tester,
  ) async {
    var expanded = true;
    final held = <int>{};
    final downs = <int>[];
    final ups = <int>[];
    late StateSetter update;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return SizedBox(
                width: 320,
                height: expanded ? 150 : 44,
                child: PianoKeyboard(
                  pressedNotes: held,
                  playbackNotes: const {},
                  targetNotes: const {},
                  showTargets: true,
                  onToggleTargets: () {},
                  expanded: expanded,
                  onExpandedChanged: (value) => update(() => expanded = value),
                  onNoteDown: (note, {velocity = 100, sourceIsMidi = false}) {
                    downs.add(note);
                    held.add(note);
                  },
                  onNoteUp: (note, {sourceIsMidi = false}) {
                    ups.add(note);
                    held.remove(note);
                  },
                ),
              );
            },
          ),
        ),
      ),
    );

    final a0 = find.byKey(const ValueKey(21));
    final b0 = find.byKey(const ValueKey(23));
    final originalKeyState = tester.state(a0);
    final first = await tester.startGesture(tester.getCenter(a0), pointer: 1);
    final overlapping = await tester.startGesture(
      tester.getCenter(a0),
      pointer: 2,
    );
    final otherNote = await tester.startGesture(
      tester.getCenter(b0),
      pointer: 3,
    );
    expect(downs, [21, 23]);

    await first.up();
    expect(ups, isEmpty);
    expect(held, {21, 23});

    update(() => expanded = false);
    await tester.pump();
    expect(tester.takeException(), isNull);
    update(() => expanded = true);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.state(a0), same(originalKeyState));

    await overlapping.up();
    expect(ups, [21]);
    expect(held, {23});
    await otherNote.up();
    expect(ups, [21, 23]);
    expect(held, isEmpty);
    await tester.pumpAndSettle();
  });
}
