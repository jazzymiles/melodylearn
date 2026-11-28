import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../app/design_tokens.dart';
import 'sight_reading_models.dart';

abstract final class _SmuflGlyphs {
  static const fontFamily = 'Bravura';
  static const fontPackage = 'flutter_music_notation';
  static const trebleClef = '\uE050';
  static const bassClef = '\uE062';
  static const cClef = '\uE05C';
  static const sharp = '\uE262';
  static const flat = '\uE260';
  static const natural = '\uE261';
  static const noteheadBlack = '\uE0A4';

  static String clef(TrainerClef clef) => switch (clef) {
    TrainerClef.treble => trebleClef,
    TrainerClef.bass => bassClef,
    TrainerClef.alto || TrainerClef.tenor => cClef,
  };

  static String accidental(String symbol) => switch (symbol) {
    '♯' => sharp,
    '♭' => flat,
    '♮' => natural,
    _ => symbol,
  };
}

class SightReadingStaffPainter extends CustomPainter {
  const SightReadingStaffPainter({
    required this.clef,
    required this.keySignature,
    required this.note,
    required this.lineColor,
    required this.noteColor,
    required this.targetHighlightColor,
    this.highlightTarget = false,
    this.secondaryPitch,
    this.secondaryNoteColor,
    this.secondaryIsError = false,
  });

  final TrainerClef clef;
  final int keySignature;
  final TrainerQuizNote? note;
  final Color lineColor;
  final Color noteColor;
  final Color targetHighlightColor;
  final bool highlightTarget;
  final TrainerPitch? secondaryPitch;
  final Color? secondaryNoteColor;
  final bool secondaryIsError;

  static const _headWidth = 1.18;
  static const _stemLength = 3.35;
  static const _stemAnchor = 0.168;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final horizontalPadding = size.width * 0.055;
    final staffWidth = size.width - horizontalPadding * 2;
    final halfHeightInGaps = _halfHeightInGaps();
    final verticalPadding = math.min(8.0, size.height * 0.04);
    final lineGap = math.min(
      22.0,
      math.min(
        (size.height - verticalPadding * 2) / (halfHeightInGaps * 2),
        staffWidth / 22,
      ),
    );
    if (lineGap <= 0) return;

    final bottomLineY = size.height / 2 + lineGap * 2;
    final topLineY = _yForPosition(8, bottomLineY, lineGap);
    final leftX = horizontalPadding;
    final rightX = size.width - horizontalPadding;

    final staffPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.44)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.butt;

    for (var pos = 0; pos <= 8; pos += 2) {
      final y = _yForPosition(pos, bottomLineY, lineGap);
      canvas.drawLine(Offset(leftX, y), Offset(rightX, y), staffPaint);
    }

    final thinBarPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.56)
      ..strokeWidth = 1.1;
    final thickBarPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.65)
      ..strokeWidth = math.max(2.0, lineGap * 0.12);
    canvas.drawLine(
      Offset(leftX, topLineY),
      Offset(leftX, bottomLineY),
      thinBarPaint,
    );
    final doubleBarGap = math.max(3.2, lineGap * 0.22);
    canvas.drawLine(
      Offset(rightX - doubleBarGap, topLineY),
      Offset(rightX - doubleBarGap, bottomLineY),
      thinBarPaint,
    );
    canvas.drawLine(
      Offset(rightX, topLineY),
      Offset(rightX, bottomLineY),
      thickBarPaint,
    );

    _drawGlyph(
      canvas,
      glyph: _SmuflGlyphs.clef(clef),
      lineGap: lineGap,
      origin: Offset(
        horizontalPadding + lineGap * 0.35,
        _yForPosition(clef.glyphAnchorPosition, bottomLineY, lineGap),
      ),
      color: noteColor,
    );

    _drawKeySignature(
      canvas,
      originX: horizontalPadding + lineGap * 3.9,
      bottomLineY: bottomLineY,
      lineGap: lineGap,
    );

    final baseNoteX = horizontalPadding + staffWidth * 0.56;
    final currentNote = note;
    if (currentNote != null) {
      final activeColor = highlightTarget ? targetHighlightColor : noteColor;
      if (highlightTarget) {
        final targetY = _yForPosition(
          currentNote.staffPosition,
          bottomLineY,
          lineGap,
        );
        canvas.drawCircle(
          Offset(baseNoteX, targetY),
          lineGap * 1.15,
          Paint()..color = targetHighlightColor.withValues(alpha: 0.16),
        );
      }
      _drawNote(
        canvas,
        noteX: baseNoteX,
        bottomLineY: bottomLineY,
        lineGap: lineGap,
        pitch: currentNote.pitch,
        staffPosition: currentNote.staffPosition,
        color: activeColor,
        drawStem: true,
        drawGhostRing: false,
      );
    }

    final played = secondaryPitch;
    if (played != null) {
      final secondaryX = currentNote == null
          ? baseNoteX
          : baseNoteX + math.min(lineGap * 3.8, staffWidth * 0.19);
      final playedPos = staffPositionForTrainerPitch(played, clef);
      final playedColor = secondaryNoteColor ?? targetHighlightColor;

      if (secondaryIsError && currentNote != null) {
        _drawDashedConnector(
          canvas,
          from: Offset(
            baseNoteX + lineGap * (_headWidth * 0.65),
            _yForPosition(currentNote.staffPosition, bottomLineY, lineGap),
          ),
          to: Offset(
            secondaryX - lineGap * (_headWidth * 0.72),
            _yForPosition(playedPos, bottomLineY, lineGap),
          ),
          color: playedColor.withValues(alpha: 0.42),
        );
      }

      _drawNote(
        canvas,
        noteX: secondaryX,
        bottomLineY: bottomLineY,
        lineGap: lineGap,
        pitch: played,
        staffPosition: playedPos,
        color: playedColor,
        drawStem: !secondaryIsError,
        drawGhostRing: secondaryIsError,
      );
    }
  }

  void _drawKeySignature(
    Canvas canvas, {
    required double originX,
    required double bottomLineY,
    required double lineGap,
  }) {
    final positions = keySignature > 0
        ? clef.sharpPositions
        : clef.flatPositions;
    for (var i = 0; i < keySignature.abs(); i++) {
      _drawGlyph(
        canvas,
        glyph: keySignature > 0 ? _SmuflGlyphs.sharp : _SmuflGlyphs.flat,
        lineGap: lineGap,
        origin: Offset(
          originX + i * lineGap * 0.85,
          _yForPosition(positions[i], bottomLineY, lineGap),
        ),
        color: noteColor,
      );
    }
  }

  void _drawNote(
    Canvas canvas, {
    required double noteX,
    required double bottomLineY,
    required double lineGap,
    required TrainerPitch pitch,
    required int staffPosition,
    required Color color,
    required bool drawStem,
    required bool drawGhostRing,
  }) {
    final y = _yForPosition(staffPosition, bottomLineY, lineGap);
    _drawLedgerLines(
      canvas,
      noteX: noteX,
      bottomLineY: bottomLineY,
      lineGap: lineGap,
      staffPosition: staffPosition,
    );

    final acc = writtenAccidentalInKey(pitch, keySignature);
    if (acc != null) {
      _drawGlyph(
        canvas,
        glyph: _SmuflGlyphs.accidental(acc),
        lineGap: lineGap,
        origin: Offset(noteX - lineGap * 2.0, y),
        color: color,
      );
    }

    final halfHeadWidth = lineGap * _headWidth / 2;
    if (drawGhostRing) {
      canvas.save();
      canvas.translate(noteX, y);
      canvas.rotate(-0.30);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: lineGap * (_headWidth + 0.42),
          height: lineGap * 1.28,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = color.withValues(alpha: 0.48),
      );
      canvas.restore();
    }

    _drawGlyph(
      canvas,
      glyph: _SmuflGlyphs.noteheadBlack,
      lineGap: lineGap,
      origin: Offset(noteX - halfHeadWidth, y),
      color: color,
    );

    if (!drawStem) return;
    final stemUp = staffPosition < 4;
    final stemWidth = math.min(1.35, lineGap * 0.09);
    final stemX = stemUp
        ? noteX + halfHeadWidth - stemWidth / 2
        : noteX - halfHeadWidth + stemWidth / 2;
    canvas.drawLine(
      Offset(stemX, y + (stemUp ? -1 : 1) * lineGap * _stemAnchor),
      Offset(stemX, y + (stemUp ? -1 : 1) * lineGap * _stemLength),
      Paint()
        ..color = color
        ..strokeWidth = stemWidth
        ..strokeCap = StrokeCap.butt,
    );
  }

  void _drawLedgerLines(
    Canvas canvas, {
    required double noteX,
    required double bottomLineY,
    required double lineGap,
    required int staffPosition,
  }) {
    final ledgerPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.65)
      ..strokeWidth = 1.15;

    void drawLedger(int pos) {
      final y = _yForPosition(pos, bottomLineY, lineGap);
      canvas.drawLine(
        Offset(noteX - lineGap * 0.98, y),
        Offset(noteX + lineGap * 0.98, y),
        ledgerPaint,
      );
    }

    for (var pos = -2; pos >= staffPosition; pos -= 2) {
      drawLedger(pos);
    }
    for (var pos = 10; pos <= staffPosition; pos += 2) {
      drawLedger(pos);
    }
  }

  void _drawDashedConnector(
    Canvas canvas, {
    required Offset from,
    required Offset to,
    required Color color,
  }) {
    final delta = to - from;
    final distance = delta.distance;
    if (distance <= 6) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    const dash = 3.2;
    const gap = 3.0;
    final dir = delta / distance;
    var progress = 0.0;
    while (progress < distance) {
      final end = math.min(progress + dash, distance);
      canvas.drawLine(from + dir * progress, from + dir * end, paint);
      progress += dash + gap;
    }
  }

  double _halfHeightInGaps() {
    var halfHeight = 4.65;
    void includeNote(TrainerPitch pitch, int position, {required bool hasStem}) {
      final y = (4 - position) / 2;
      var top = y - 0.65;
      var bottom = y + 0.65;
      if (hasStem) {
        if (position < 4) {
          top = math.min(top, y - _stemLength);
        } else {
          bottom = math.max(bottom, y + _stemLength);
        }
      }
      final acc = writtenAccidentalInKey(pitch, keySignature);
      if (acc != null) {
        final ascent = acc == '♭' ? 1.76 : 1.4;
        final descent = acc == '♭' ? 0.7 : 1.4;
        top = math.min(top, y - ascent);
        bottom = math.max(bottom, y + descent);
      }
      halfHeight = math.max(halfHeight, math.max(top.abs(), bottom.abs()));
    }

    final currentNote = note;
    if (currentNote != null) {
      includeNote(currentNote.pitch, currentNote.staffPosition, hasStem: true);
    }
    final played = secondaryPitch;
    if (played != null) {
      includeNote(
        played,
        staffPositionForTrainerPitch(played, clef),
        hasStem: !secondaryIsError,
      );
    }
    return halfHeight;
  }

  void _drawGlyph(
    Canvas canvas, {
    required String glyph,
    required double lineGap,
    required Offset origin,
    required Color color,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: glyph,
        style: TextStyle(
          color: color,
          fontSize: lineGap * 4,
          fontFamily: _SmuflGlyphs.fontFamily,
          package: _SmuflGlyphs.fontPackage,
          fontWeight: FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    tp.paint(canvas, Offset(origin.dx, origin.dy - baseline));
    tp.dispose();
  }

  double _yForPosition(int position, double bottomLineY, double lineGap) =>
      bottomLineY - position * lineGap / 2;

  @override
  bool shouldRepaint(covariant SightReadingStaffPainter oldDelegate) =>
      clef != oldDelegate.clef ||
      keySignature != oldDelegate.keySignature ||
      note != oldDelegate.note ||
      lineColor != oldDelegate.lineColor ||
      noteColor != oldDelegate.noteColor ||
      targetHighlightColor != oldDelegate.targetHighlightColor ||
      highlightTarget != oldDelegate.highlightTarget ||
      secondaryPitch != oldDelegate.secondaryPitch ||
      secondaryNoteColor != oldDelegate.secondaryNoteColor ||
      secondaryIsError != oldDelegate.secondaryIsError;
}

class SightReadingClefThumbnailPainter extends CustomPainter {
  const SightReadingClefThumbnailPainter({
    required this.clef,
    required this.color,
  });

  final TrainerClef clef;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final lineGap = math.min(9.5, size.height / 7.2);
    final bottomY = size.height / 2 + lineGap * 2;
    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..strokeWidth = 0.9;
    for (var pos = 0; pos <= 8; pos += 2) {
      final y = bottomY - pos * lineGap / 2;
      canvas.drawLine(
        Offset(size.width * 0.14, y),
        Offset(size.width * 0.86, y),
        linePaint,
      );
    }
    final tp = TextPainter(
      text: TextSpan(
        text: _SmuflGlyphs.clef(clef),
        style: TextStyle(
          color: color,
          fontSize: lineGap * 4,
          fontFamily: _SmuflGlyphs.fontFamily,
          package: _SmuflGlyphs.fontPackage,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final anchorY = bottomY - clef.glyphAnchorPosition * lineGap / 2;
    tp.paint(
      canvas,
      Offset((size.width - tp.width) / 2, anchorY - baseline),
    );
    tp.dispose();
  }

  @override
  bool shouldRepaint(covariant SightReadingClefThumbnailPainter oldDelegate) =>
      oldDelegate.clef != clef || oldDelegate.color != color;
}

class MiniScaleKeyboard extends StatelessWidget {
  const MiniScaleKeyboard({super.key, required this.highlightedPitchClasses});

  final Set<int> highlightedPitchClasses;

  static const _whiteClasses = [0, 2, 4, 5, 7, 9, 11];
  static const _blackSpecs = [
    (1, 0),
    (3, 1),
    (6, 3),
    (8, 4),
    (10, 5),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final whiteW = constraints.maxWidth / 7;
        final blackW = whiteW * 0.62;
        return ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final pc in _whiteClasses)
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: highlightedPitchClasses.contains(pc)
                              ? palette.primaryTint
                              : palette.whiteKey,
                          border: Border.all(
                            color: palette.border,
                            width: 0.6,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              for (final (pc, afterWhite) in _blackSpecs)
                Positioned(
                  left: (afterWhite + 1) * whiteW - blackW / 2,
                  top: 0,
                  width: blackW,
                  height: constraints.maxHeight * 0.62,
                  child: Container(
                    decoration: BoxDecoration(
                      color: highlightedPitchClasses.contains(pc)
                          ? palette.primary
                          : palette.blackKey,
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(3),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
