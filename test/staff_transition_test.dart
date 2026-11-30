import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart' as notation;
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';

void main() {
  testWidgets('changing a trainer note keeps the staff still on every frame', (
    tester,
  ) async {
    final controller = PracticeController()
      ..setWorkspace(StudioWorkspace.trainer);
    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();
    final staff = find.byKey(const ValueKey('trainer-staff'));
    final original = tester.getRect(staff);
    controller.trainer.nextNote();
    for (final delay in [0, 16, 55, 100]) {
      await tester.pump(Duration(milliseconds: delay));
      expect(tester.getRect(staff), original);
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });

  for (final filename in [
    'Gnossienne_No._1.mxl',
    'Gymnopdie_No._1__Satie.mxl',
  ]) {
    testWidgets(
      '$filename keeps the new target visible in the first painted frame',
      (tester) async {
        final piece = MxlParser.parse(
          File('musicfiles/$filename').readAsBytesSync(),
          filename,
        );
        final notationView = find.byType(notation.GrandStaffNotationView);
        final viewport = find.descendant(
          of: notationView,
          matching: find.byWidgetPredicate(
            (w) =>
                w is SingleChildScrollView &&
                w.scrollDirection == Axis.horizontal,
          ),
        );

        Future<void> show(int event) async {
          // Observe the frame just painted, before any post-frame scroll correction.
          double? screenX;
          double? viewportWidth;
          late Set<int> highlighted;
          tester.binding.addPostFrameCallback((_) {
            final view = tester.widget<notation.GrandStaffNotationView>(
              notationView,
            );
            highlighted = {
              for (final note in [
                ...view.activeTrebleNotes,
                ...view.activeBassNotes,
              ])
                note.pitch.midiNumber,
            };
            final config = view.config;
            final scroll = tester
                .widget<SingleChildScrollView>(viewport)
                .controller!
                .position;
            final layout = notation.GrandStaffLayoutEngine.calculate(
              trebleMeasures: view.trebleMeasures,
              bassMeasures: view.bassMeasures,
              staffSpaceSize: config.staffSpaceSize,
              leftMargin: config.leftMargin,
              pixelsPerBeat: config.noteWidth,
              measureSpacing: config.measureSpacing,
              minimumContentWidth: scroll.viewportDimension,
              exactContentWidth: view.fitExactWidth
                  ? scroll.viewportDimension
                  : null,
              visibleMeasuresInViewport: view.visibleMeasuresInViewport,
              viewportWidth: view.visibleMeasuresInViewport != null
                  ? scroll.viewportDimension
                  : null,
            );
            final x = layout.measures
                .map((m) => m.xForBeat(view.followBeat!))
                .nonNulls
                .first;
            screenX = x - scroll.pixels;
            viewportWidth = scroll.viewportDimension;
          });
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(platform: TargetPlatform.macOS),
              home: Center(
                child: SizedBox(
                  width: 320,
                  height: 240,
                  child: MusicNotationScoreView(
                    piece: piece,
                    currentIndex: event,
                    playbackNotes: const {},
                    showTargets: true,
                    showHeader: false,
                    visibleMeasureCount: 4,
                    onSeekToEvent: (_) {},
                  ),
                ),
              ),
            ),
          );
          expect(
            highlighted,
            containsAll(
              piece.events[event].noteDetails.map((note) => note.midi).toSet(),
            ),
            reason: 'Highlighted pitches at event $event',
          );
          expect(
            screenX,
            inInclusiveRange(8, viewportWidth! - 8),
            reason: 'Event $event',
          );
        }

        final secondPage = piece.events.indexWhere((e) => e.measureIndex >= 4);
        final thirdPage = piece.events.indexWhere((e) => e.measureIndex >= 8);
        for (var index = 0; index < thirdPage; index++) {
          await show(index);
        }
        // A backward seek opens the previous page at a note near its right edge.
        await show(secondPage - 1);
      },
    );
  }
}
