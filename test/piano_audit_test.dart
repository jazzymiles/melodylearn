import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/app/app.dart';
import 'package:melodylearn/features/piano/piano_keyboard.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/features/practice/practice_screen.dart';

class _PianoHarness {
  final held = <int>{};
  final downs = <int>[];
  final ups = <int>[];
  var expanded = true;
  var visible = true;
  late StateSetter update;

  Widget build() => MaterialApp(
    home: Scaffold(
      body: StatefulBuilder(
        builder: (context, setState) {
          update = setState;
          return visible
              ? SizedBox(
                  width: 320,
                  height: expanded ? 150 : 44,
                  child: PianoKeyboard(
                    pressedNotes: held,
                    playbackNotes: const {},
                    targetNotes: const {},
                    showTargets: true,
                    onToggleTargets: () {},
                    expanded: expanded,
                    onNoteDown: (note, {velocity = 100, sourceIsMidi = false}) {
                      downs.add(note);
                      held.add(note);
                    },
                    onNoteUp: (note, {sourceIsMidi = false}) {
                      ups.add(note);
                      held.remove(note);
                    },
                  ),
                )
              : const SizedBox();
        },
      ),
    ),
  );
}

Finder _key(int midi) => find.byKey(ValueKey(midi));

Future<void> _focusKey(WidgetTester tester, int midi) async {
  final gesture = find.descendant(
    of: _key(midi),
    matching: find.byType(GestureDetector),
  );
  Focus.of(tester.element(gesture)).requestFocus();
  await tester.pump();
}

void _semanticTap(WidgetTester tester, int midi) {
  final semantics = tester.widget<Semantics>(
    find.descendant(of: _key(midi), matching: find.byType(Semantics)).first,
  );
  semantics.properties.onTap!();
}

void main() {
  testWidgets('Space and Enter keep independent holds on a focused key', (
    tester,
  ) async {
    final piano = _PianoHarness();
    await tester.pumpWidget(piano.build());
    await _focusKey(tester, 21);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    expect(piano.held, {21});
    expect(piano.downs, [21]);
    expect(piano.ups, isEmpty);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(piano.ups, [21]);
    await tester.pumpAndSettle();
  });

  testWidgets('pointer release preserves a note held by the keyboard', (
    tester,
  ) async {
    final piano = _PianoHarness();
    await tester.pumpWidget(piano.build());
    await _focusKey(tester, 21);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    final pointer = await tester.startGesture(tester.getCenter(_key(21)));
    await pointer.up();
    expect(piano.held, {21});
    expect(piano.downs, [21]);
    expect(piano.ups, isEmpty);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(piano.ups, [21]);
    await tester.pumpAndSettle();
  });

  testWidgets('accessibility tap timeout preserves another held input', (
    tester,
  ) async {
    final piano = _PianoHarness();
    await tester.pumpWidget(piano.build());
    final pointer = await tester.startGesture(tester.getCenter(_key(21)));
    _semanticTap(tester, 21);
    await tester.pump(const Duration(milliseconds: 200));
    expect(piano.held, {21});
    expect(piano.downs, [21]);
    expect(piano.ups, isEmpty);
    await pointer.up();
    expect(piano.ups, [21]);
    await tester.pumpAndSettle();
  });

  testWidgets('removing a key releases its pending accessibility note', (
    tester,
  ) async {
    final piano = _PianoHarness();
    await tester.pumpWidget(piano.build());
    _semanticTap(tester, 21);
    piano.update(() => piano.visible = false);
    await tester.pump();
    expect(piano.held, isEmpty);
    expect(piano.ups, [21]);
    await tester.pump(const Duration(milliseconds: 200));
    expect(piano.ups, [21]);
  });

  testWidgets('collapsed keys release keyboard input and cannot keep focus', (
    tester,
  ) async {
    final piano = _PianoHarness();
    await tester.pumpWidget(piano.build());
    await _focusKey(tester, 21);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    piano.update(() => piano.expanded = false);
    await tester.pumpAndSettle();
    expect(piano.held, isEmpty);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(piano.downs, [21]);
    expect(piano.ups, [21]);
  });

  testWidgets('removing the keyboard while controller listeners remain', (
    tester,
  ) async {
    final controller = PracticeController();
    var visible = true;
    late StateSetter replaceKeyboard;
    await tester.pumpWidget(
      MelodyLearnApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            replaceKeyboard = setState;
            return ListenableBuilder(
              listenable: controller,
              builder: (context, _) => Scaffold(
                body: visible
                    ? SizedBox(
                        width: 320,
                        height: 150,
                        child: PianoKeyboard(
                          pressedNotes: controller.pressedKeys,
                          playbackNotes: const {},
                          targetNotes: const {},
                          showTargets: true,
                          onToggleTargets: () {},
                          onNoteDown: controller.pressNote,
                          onNoteUp: controller.releaseNote,
                        ),
                      )
                    : const SizedBox(),
              ),
            );
          },
        ),
      ),
    );
    _semanticTap(tester, 21);
    await tester.pump();
    replaceKeyboard(() => visible = false);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.pressedKeys, isEmpty);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });

  for (final disposeControllerFirst in [false, true]) {
    testWidgets(
      'removing the studio releases a key with controller disposed first: '
      '$disposeControllerFirst',
      (tester) async {
        final controller = PracticeController();
        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();
        _semanticTap(tester, 21);
        await tester.pump();
        expect(controller.pressedKeys, {21});
        if (disposeControllerFirst) controller.dispose();
        await tester.pumpWidget(const SizedBox());
        expect(tester.takeException(), isNull);
        if (!disposeControllerFirst) {
          expect(controller.pressedKeys, isEmpty);
          controller.dispose();
        }
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
