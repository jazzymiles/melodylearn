import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/trainer/sight_reading_models.dart';
import 'package:melodylearn/features/trainer/sight_reading_staff_painter.dart';

class _StaffCanvas extends TestRecordingCanvas {
  _StaffCanvas(this.size);

  final Size size;
  final staffLines = <double>[];
  final paragraphs = <Rect>[];
  late Offset target;
  late double highlightRadius;
  late Offset response;

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) {
    if (p2.dx - p1.dx > size.width * 0.8) staffLines.add(p1.dy);
  }

  @override
  void drawCircle(Offset center, double radius, Paint paint) {
    target = center;
    highlightRadius = radius;
  }

  @override
  void translate(double dx, double dy) => response = Offset(dx, dy);

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    paragraphs.add(offset & Size(paragraph.longestLine, paragraph.height));
  }
}

_StaffCanvas _paint(
  Size size,
  TrainerClef clef,
  int targetPosition, {
  TrainerPitch? response,
}) {
  final canvas = _StaffCanvas(size);
  SightReadingStaffPainter(
    clef: clef,
    keySignature: 0,
    minStaffPosition: -6,
    maxStaffPosition: 14,
    note: TrainerQuizNote(
      pitch: pitchFromDiatonicIndex(
        clef.bottomLineDiatonic + targetPosition,
        accidental: targetPosition < 4 ? 1 : -1,
      ),
      staffPosition: targetPosition,
      clef: clef,
      keySignature: 0,
    ),
    secondaryPitch: response,
    highlightTarget: true,
    secondaryIsError: true,
    lineColor: Colors.black,
    noteColor: Colors.black,
    targetHighlightColor: Colors.blue,
  ).paint(canvas, size);
  return canvas;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('packages/flutter_music_notation/Bravura')..addFont(
          rootBundle.load(
            'packages/flutter_music_notation/assets/fonts/Bravura.otf',
          ),
        ))
        .load();
  });

  for (final size in [
    const Size(320, 110),
    const Size(640, 240),
    const Size(960, 420),
  ]) {
    test(
      'staff, ledger notes and out-of-range responses at ${size.width} × ${size.height}',
      () {
        for (final clef in TrainerClef.values) {
          final lines = _paint(size, clef, 4).staffLines;
          expect(lines, hasLength(5));
          final gap = lines[0] - lines[1];
          for (final position in [-6, 4, 14]) {
            for (final pitch in [
              trainerPitchFromMidi(0)!,
              pitchForStaffPosition(clef, 0, position),
              trainerPitchFromMidi(127)!,
            ]) {
              final canvas = _paint(size, clef, position, response: pitch);
              expect(canvas.staffLines, lines);
              expect(
                canvas.target.dy,
                closeTo(lines.first - position * gap / 2, 1e-6),
              );
              expect(
                canvas.target.dy,
                inInclusiveRange(
                  canvas.highlightRadius,
                  size.height - canvas.highlightRadius,
                ),
              );
              expect(
                canvas.response.dy,
                inInclusiveRange(gap * 0.75, size.height - gap * 0.75),
              );

              final writtenPosition =
                  (lines.first - canvas.response.dy) * 2 / gap;
              final soundingPosition = staffPositionForTrainerPitch(
                pitch,
                clef,
              );
              final octaveShift = (soundingPosition - writtenPosition) / 7;
              expect(octaveShift, closeTo(octaveShift.round(), 1e-6));
              final octaveMarks = canvas.paragraphs.where(
                (rect) => rect.left > canvas.response.dx,
              );
              if (pitch.midiNumber == 0 || pitch.midiNumber == 127) {
                expect(
                  pitch.midiNumber == 0 ? -octaveShift : octaveShift,
                  greaterThanOrEqualTo(1 - 1e-6),
                );
                final mark = octaveMarks.single;
                expect(mark, isNot(Rect.zero));
                expect((Offset.zero & size).contains(mark.topLeft), isTrue);
                expect((Offset.zero & size).contains(mark.bottomRight), isTrue);
              } else {
                expect(octaveShift, closeTo(0, 1e-6));
                expect(octaveMarks, isEmpty);
              }
            }
          }
        }
      },
    );
  }
}
