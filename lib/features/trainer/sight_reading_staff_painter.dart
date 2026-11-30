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
    this.bassHighlightColor,
    this.grandStaff = false,
    this.minStaffPosition = 0,
    this.maxStaffPosition = 8,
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
  final Color? bassHighlightColor;
  final bool grandStaff;
  final int minStaffPosition;
  final int maxStaffPosition;
  final bool highlightTarget;
  final TrainerPitch? secondaryPitch;
  final Color? secondaryNoteColor;
  final bool secondaryIsError;

  static const _headWidth = 1.18;
  static const _stemLength = 3.35;
  static const _stemAnchor = 0.168;
  // Flat signs rise furthest above a note; sharps and naturals reach lowest.
  static const _maxAscent = 1.76;
  static const _maxDescent = 1.4;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (grandStaff) {
      _paintGrandStaff(canvas, size);
      return;
    }

    final horizontalPadding = size.width * 0.055;
    final staffWidth = size.width - horizontalPadding * 2;
    final halfHeightInGaps = math.max(
      4.65,
      math.max(
        (4 - minStaffPosition) / 2 + _maxDescent,
        (maxStaffPosition - 4) / 2 + _maxAscent,
      ),
    );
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
      if (!currentNote.isPolyphonic) {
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
      } else {
        _drawChordGroup(
          canvas,
          voices: currentNote.allNotes,
          noteX: baseNoteX,
          bottomLineY: bottomLineY,
          lineGap: lineGap,
          color: activeColor,
          highlightHalo: highlightTarget,
        );
      }
    }

    final played = secondaryPitch;
    if (played != null) {
      final secondaryX = currentNote == null
          ? baseNoteX
          : baseNoteX + math.min(lineGap * 3.8, staffWidth * 0.19);
      final playedPosition = staffPositionForTrainerPitch(played, clef);
      // Keep the pitch spelling of an off-screen response and mark its register.
      final halfVisible = (size.height / 2 - verticalPadding) / lineGap;
      final octaves = _octavesOutsideView(played, playedPosition, halfVisible);
      final playedPos = playedPosition - octaves * 7;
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
      if (octaves != 0) {
        final number = 7 * octaves.abs() + 1;
        final suffix = octaves.abs() == 1 ? 'v' : 'm';
        final label = TextPainter(
          text: TextSpan(
            text: '$number$suffix${octaves > 0 ? 'a' : 'b'}',
            style: TextStyle(
              color: playedColor,
              fontSize: lineGap,
              fontWeight: FontWeight.w600,
              fontStyle: FontStyle.italic,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final y = _yForPosition(playedPos, bottomLineY, lineGap);
        label.paint(
          canvas,
          Offset(secondaryX + lineGap * 1.2, y - label.height / 2),
        );
        label.dispose();
      }
    }
  }

  int _octavesOutsideView(
    TrainerPitch pitch,
    int position,
    double halfVisible,
  ) {
    final accidental = writtenAccidentalInKey(pitch, keySignature);
    final (ascent, descent) = switch (accidental) {
      null => (0.75, 0.75),
      '♭' => (_maxAscent, 0.75),
      _ => (_maxDescent, _maxDescent),
    };
    // The middle line is staff position 4; each line gap spans two positions.
    final highest = (4 + 2 * (halfVisible - ascent) + 1e-9).floor();
    final lowest = (4 - 2 * (halfVisible - descent) - 1e-9).ceil();
    if (position > highest) return ((position - highest) / 7).ceil();
    if (position < lowest) return -((lowest - position) / 7).ceil();
    return 0;
  }

  void _paintGrandStaff(Canvas canvas, Size size) {
    final horizontalPadding = size.width * 0.06;
    final staffWidth = size.width - horizontalPadding * 2;
    final extraTop = math.max(1.6, (maxStaffPosition - 8) / 2 + 1.2);
    final extraBottom = math.max(1.6, (0 - minStaffPosition) / 2 + 1.2);
    // Total vertical span in lineGaps: extraTop + 4 (treble) + 3.4 (gap) + 4 (bass) + extraBottom
    final totalGaps = extraTop + 4.0 + 3.4 + 4.0 + extraBottom;
    final lineGap = math.min(
      15.5,
      math.min(size.height / totalGaps, staffWidth / 22),
    );
    if (lineGap <= 0) return;

    final systemHeight = (4.0 + 3.4 + 4.0) * lineGap;
    final trebleTopY = (size.height - systemHeight) / 2;
    final trebleBottomY = trebleTopY + 4.0 * lineGap;
    final bassTopY = trebleBottomY + 3.4 * lineGap;
    final bassBottomY = bassTopY + 4.0 * lineGap;
    final leftX = horizontalPadding;
    final rightX = size.width - horizontalPadding;

    final staffPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.44)
      ..strokeWidth = 1.0;
    for (var pos = 0; pos <= 8; pos += 2) {
      final ty = _yForPosition(pos, trebleBottomY, lineGap);
      final by = _yForPosition(pos, bassBottomY, lineGap);
      canvas.drawLine(Offset(leftX, ty), Offset(rightX, ty), staffPaint);
      canvas.drawLine(Offset(leftX, by), Offset(rightX, by), staffPaint);
    }

    // Left brace & system barline + right double barline
    final thinBarPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.58)
      ..strokeWidth = 1.15;
    final thickBarPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.68)
      ..strokeWidth = math.max(2.0, lineGap * 0.14);
    canvas.drawLine(
      Offset(leftX, trebleTopY),
      Offset(leftX, bassBottomY),
      thinBarPaint,
    );
    final bracePath = Path()
      ..moveTo(leftX - 3, trebleTopY)
      ..quadraticBezierTo(
        leftX - lineGap * 0.9,
        (trebleTopY + bassBottomY) / 2 - lineGap * 1.4,
        leftX - lineGap * 0.95,
        (trebleTopY + bassBottomY) / 2,
      )
      ..quadraticBezierTo(
        leftX - lineGap * 0.9,
        (trebleTopY + bassBottomY) / 2 + lineGap * 1.4,
        leftX - 3,
        bassBottomY,
      );
    canvas.drawPath(
      bracePath,
      Paint()
        ..color = lineColor.withValues(alpha: 0.62)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final doubleBarGap = math.max(3.2, lineGap * 0.22);
    canvas.drawLine(
      Offset(rightX - doubleBarGap, trebleTopY),
      Offset(rightX - doubleBarGap, bassBottomY),
      thinBarPaint,
    );
    canvas.drawLine(
      Offset(rightX, trebleTopY),
      Offset(rightX, bassBottomY),
      thickBarPaint,
    );

    for (final (staffClef, bottomY) in [
      (TrainerClef.treble, trebleBottomY),
      (TrainerClef.bass, bassBottomY),
    ]) {
      _drawGlyph(
        canvas,
        glyph: _SmuflGlyphs.clef(staffClef),
        lineGap: lineGap,
        origin: Offset(
          leftX + lineGap * 0.38,
          _yForPosition(staffClef.glyphAnchorPosition, bottomY, lineGap),
        ),
        color: noteColor,
      );
      _drawKeySignatureForClef(
        canvas,
        staffClef: staffClef,
        originX: leftX + lineGap * 3.9,
        bottomLineY: bottomY,
        lineGap: lineGap,
      );
    }

    final baseNoteX = leftX + staffWidth * 0.56;
    final currentNote = note;
    if (currentNote != null) {
      final trebleVoices = currentNote.allNotes
          .where((v) => !v.clef.isLowerRegister)
          .toList();
      final bassVoices = currentNote.allNotes
          .where((v) => v.clef.isLowerRegister)
          .toList();
      if (trebleVoices.isNotEmpty) {
        _drawChordGroup(
          canvas,
          voices: trebleVoices,
          noteX: baseNoteX,
          bottomLineY: trebleBottomY,
          lineGap: lineGap,
          color: highlightTarget ? targetHighlightColor : noteColor,
          highlightHalo: highlightTarget,
        );
      }
      if (bassVoices.isNotEmpty) {
        final bassCol = bassHighlightColor ?? targetHighlightColor;
        _drawChordGroup(
          canvas,
          voices: bassVoices,
          noteX: baseNoteX,
          bottomLineY: bassBottomY,
          lineGap: lineGap,
          color: highlightTarget ? bassCol : noteColor,
          highlightHalo: highlightTarget,
        );
      }
    }

    final played = secondaryPitch;
    if (played != null) {
      final secondaryX = baseNoteX + math.min(lineGap * 3.8, staffWidth * 0.19);
      final onBass = played.midiNumber < 60;
      final staffClef = onBass ? TrainerClef.bass : TrainerClef.treble;
      final bottomY = onBass ? bassBottomY : trebleBottomY;
      final pos = staffPositionForTrainerPitch(played, staffClef).clamp(-8, 16);
      final playedColor = secondaryNoteColor ?? targetHighlightColor;
      _drawNote(
        canvas,
        noteX: secondaryX,
        bottomLineY: bottomY,
        lineGap: lineGap,
        pitch: played,
        staffPosition: pos,
        color: playedColor,
        drawStem: !secondaryIsError,
        drawGhostRing: secondaryIsError,
      );
    }
  }

  void _drawChordGroup(
    Canvas canvas, {
    required List<TrainerVoicedNote> voices,
    required double noteX,
    required double bottomLineY,
    required double lineGap,
    required Color color,
    required bool highlightHalo,
  }) {
    final sorted = [...voices]
      ..sort((a, b) => a.staffPosition.compareTo(b.staffPosition));
    final minPos = sorted.first.staffPosition;
    final maxPos = sorted.last.staffPosition;
    final avgPos =
        sorted.fold<int>(0, (s, v) => s + v.staffPosition) / sorted.length;
    final stemUp = avgPos < 4;

    if (highlightHalo) {
      final midY = _yForPosition(((minPos + maxPos) ~/ 2), bottomLineY, lineGap);
      canvas.drawCircle(
        Offset(noteX, midY),
        lineGap * (1.2 + (maxPos - minPos) * 0.18),
        Paint()..color = color.withValues(alpha: 0.14),
      );
    }

    _drawLedgerLines(
      canvas,
      noteX: noteX,
      bottomLineY: bottomLineY,
      lineGap: lineGap,
      staffPosition: minPos,
    );
    _drawLedgerLines(
      canvas,
      noteX: noteX,
      bottomLineY: bottomLineY,
      lineGap: lineGap,
      staffPosition: maxPos,
    );

    final halfHeadWidth = lineGap * _headWidth / 2;
    var prevShifted = false;
    int? prevPos;
    var accSlot = 0;

    for (final v in sorted) {
      final isSecond =
          prevPos != null && (v.staffPosition - prevPos).abs() == 1;
      final shifted = isSecond && !prevShifted;
      prevShifted = shifted;
      prevPos = v.staffPosition;

      final headX = shifted
          ? noteX + (stemUp ? 1 : -1) * lineGap * _headWidth * 0.92
          : noteX;
      final y = _yForPosition(v.staffPosition, bottomLineY, lineGap);

      final acc = writtenAccidentalInKey(v.pitch, keySignature);
      if (acc != null) {
        _drawGlyph(
          canvas,
          glyph: _SmuflGlyphs.accidental(acc),
          lineGap: lineGap,
          origin: Offset(noteX - lineGap * (2.0 + (accSlot % 2) * 0.95), y),
          color: color,
        );
        accSlot++;
      }

      _drawGlyph(
        canvas,
        glyph: _SmuflGlyphs.noteheadBlack,
        lineGap: lineGap,
        origin: Offset(headX - halfHeadWidth, y),
        color: color,
      );
    }

    final stemWidth = math.min(1.35, lineGap * 0.09);
    final stemX = stemUp
        ? noteX + halfHeadWidth - stemWidth / 2
        : noteX - halfHeadWidth + stemWidth / 2;
    final startY = _yForPosition(
      stemUp ? minPos : maxPos,
      bottomLineY,
      lineGap,
    ) + (stemUp ? -1 : 1) * lineGap * _stemAnchor;
    final endY = _yForPosition(
      stemUp ? maxPos : minPos,
      bottomLineY,
      lineGap,
    ) + (stemUp ? -1 : 1) * lineGap * _stemLength;
    canvas.drawLine(
      Offset(stemX, startY),
      Offset(stemX, endY),
      Paint()
        ..color = color
        ..strokeWidth = stemWidth
        ..strokeCap = StrokeCap.butt,
    );
  }

  void _drawKeySignature(
    Canvas canvas, {
    required double originX,
    required double bottomLineY,
    required double lineGap,
  }) => _drawKeySignatureForClef(
    canvas,
    staffClef: clef,
    originX: originX,
    bottomLineY: bottomLineY,
    lineGap: lineGap,
  );

  void _drawKeySignatureForClef(
    Canvas canvas, {
    required TrainerClef staffClef,
    required double originX,
    required double bottomLineY,
    required double lineGap,
  }) {
    final positions = keySignature > 0
        ? staffClef.sharpPositions
        : staffClef.flatPositions;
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
      grandStaff != oldDelegate.grandStaff ||
      bassHighlightColor != oldDelegate.bassHighlightColor ||
      keySignature != oldDelegate.keySignature ||
      minStaffPosition != oldDelegate.minStaffPosition ||
      maxStaffPosition != oldDelegate.maxStaffPosition ||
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
