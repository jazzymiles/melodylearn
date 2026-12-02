// lib/src/rendering/note_renderer.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/note.dart';
import '../models/measure.dart';
import '../geometry/staff_position.dart';
import 'accidental_state.dart';
import 'notehead_renderer.dart';
import 'stem_renderer.dart';
import 'accidental_renderer.dart';
import 'staff_renderer.dart';
import 'dot_renderer.dart';
import 'rest_renderer.dart';
import 'flag_renderer.dart';
import 'glyph_provider.dart';

/// High-level renderer that combines notehead, stem, accidental, flags, and dots.
class NoteRenderer {
  final double staffSpaceSize;
  final StaffRenderer staffRenderer;
  final NoteheadRenderer noteheadRenderer;
  final StemRenderer stemRenderer;
  final AccidentalRenderer accidentalRenderer;
  final DotRenderer dotRenderer;
  final RestRenderer restRenderer;
  final FlagRenderer flagRenderer;

  final Color color;
  final Color activeColor;

  NoteRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
    this.activeColor = Colors.green,
    Color? staffLineColor,
  }) : staffRenderer = StaffRenderer(
         staffSpaceSize: staffSpaceSize,
         lineColor: staffLineColor ?? color,
       ),
       noteheadRenderer = NoteheadRenderer(
         staffSpaceSize: staffSpaceSize,
         color: color,
         activeColor: activeColor,
       ),
       stemRenderer = StemRenderer(
         staffSpaceSize: staffSpaceSize,
         color: color,
         activeColor: activeColor,
       ),
       accidentalRenderer = AccidentalRenderer(
         staffSpaceSize: staffSpaceSize,
         color: color,
         activeColor: activeColor,
       ),
       dotRenderer = DotRenderer(staffSpaceSize: staffSpaceSize, color: color),
       restRenderer = RestRenderer(
         staffSpaceSize: staffSpaceSize,
         color: color,
       ),
       flagRenderer = FlagRenderer(
         staffSpaceSize: staffSpaceSize,
         color: color,
         activeColor: activeColor,
       );

  /// Render a single note.
  void paintNote(
    Canvas canvas, {
    required Note note,
    required Offset staffTopLeft,
    required double xPosition,
    required ClefType clef,
    required bool showAccidental,
    required bool isActive,
    StemDirection? forcedStemDirection,
    bool paintStem = true,
    bool paintFlag = true,
  }) {
    final staffPosition = StaffPosition.forPitch(note.pitch, clef);
    final yPosition = staffRenderer.positionToY(staffPosition);
    final noteCenter = Offset(xPosition, staffTopLeft.dy + yPosition);

    staffRenderer.paintLedgerLines(canvas, noteCenter, staffPosition);

    if (showAccidental) {
      accidentalRenderer.paint(
        canvas,
        noteCenter,
        note.pitch.accidental,
        isActive: isActive,
      );
    }

    noteheadRenderer.paint(
      canvas,
      noteCenter,
      duration: note.duration,
      isActive: isActive,
    );

    Offset? stemTip;
    if (note.duration.needsStem && paintStem) {
      final stemDirection =
          forcedStemDirection ??
          StemRenderer.determineStemDirection(staffPosition);
      final stemEnd = stemRenderer.paint(
        canvas,
        noteCenter,
        direction: stemDirection,
        isActive: isActive,
      );
      stemTip = stemEnd;

      if (note.duration.needsFlag && paintFlag) {
        flagRenderer.paint(
          canvas,
          stemEnd,
          direction: stemDirection,
          durationType: note.duration.type,
          isActive: isActive,
        );
      }
    }

    if (note.duration.dots > 0) {
      dotRenderer.paintNoteDots(
        canvas,
        noteCenter,
        staffPosition,
        note.duration.dots,
      );
    }

    if (note.fingering != null && note.fingering!.isNotEmpty) {
      _paintFingeringLabel(
        canvas,
        text: note.fingering!,
        xPosition: xPosition,
        staffTopY: staffTopLeft.dy,
        extremeY: stemTip != null
            ? (clef == ClefType.bass
                  ? math.max(noteCenter.dy, stemTip.dy)
                  : math.min(noteCenter.dy, stemTip.dy))
            : noteCenter.dy,
        belowStaff: clef == ClefType.bass,
        isActive: isActive,
      );
    }
  }

  /// Grace noteheads use cue size, keeping pitch positions on the full-size staff.
  void paintGraceGroup(
    Canvas canvas, {
    required GraceNoteGroup group,
    required Offset staffOrigin,
    required double x,
    required ClefType clef,
    required AccidentalState accidentals,
  }) {
    if (group.notes.isEmpty) return;
    const scale = 0.68;
    var highestY = double.infinity;
    var lowestY = double.negativeInfinity;
    for (final note in group.notes) {
      final pos = StaffPosition.forPitch(note.pitch, clef);
      final y = staffOrigin.dy + staffRenderer.positionToY(pos);
      if (y < highestY) highestY = y;
      if (y > lowestY) lowestY = y;
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(scale, 1);
      staffRenderer.paintLedgerLines(canvas, Offset.zero, pos);
      canvas.scale(1, scale);
      if (accidentals.shouldShow(note)) {
        accidentalRenderer.paint(canvas, Offset.zero, note.pitch.accidental);
      }
      noteheadRenderer.paint(canvas, Offset.zero, duration: note.duration);
      canvas.restore();
    }

    final duration = group.notes.first.duration;
    if (!duration.needsStem) return;
    canvas.save();
    canvas.translate(x, highestY);
    canvas.scale(scale);
    final tip = stemRenderer.paintSpan(
      canvas,
      noteX: 0,
      startNoteY: (lowestY - highestY) / scale,
      endNoteY: 0,
      direction: StemDirection.up,
    );
    final pen = Paint()
      ..color = color
      ..strokeWidth = stemRenderer.effectiveThickness;
    if (duration.needsFlag) {
      flagRenderer.paint(
        canvas,
        tip,
        direction: StemDirection.up,
        durationType: duration.type,
      );
    }
    if (group.slash) {
      canvas.drawLine(
        Offset(tip.dx - staffSpaceSize * .7, -staffSpaceSize * 1.2),
        Offset(tip.dx + staffSpaceSize * .9, -staffSpaceSize * 2.4),
        pen,
      );
    }
    canvas.restore();
  }

  /// Render a chord with second-interval head displacement and a continuous stem.
  void paintChord(
    Canvas canvas, {
    required Chord chord,
    required Offset staffTopLeft,
    required double xPosition,
    required ClefType clef,
    required Set<int> notesShowingAccidentals,
    required bool isActive,
    StemDirection? forcedStemDirection,
    bool paintStem = true,
    bool paintFlag = true,
  }) {
    final sortedNotes = chord.sortedNotes;
    if (sortedNotes.isEmpty) return;

    final positions = sortedNotes
        .map((n) => StaffPosition.forPitch(n.pitch, clef))
        .toList();
    final stemDirection =
        forcedStemDirection ??
        StemRenderer.determineStemDirectionForChord(positions);
    final stemUp = stemDirection != StemDirection.down;

    final headWidth = GlyphProvider.activeNoteheadWidthSpaces * staffSpaceSize;
    final secondShift =
        (headWidth - stemRenderer.effectiveThickness) * (stemUp ? 1.0 : -1.0);

    var prevShifted = false;
    double? prevPos;
    var accSlot = 0;

    for (var i = 0; i < sortedNotes.length; i++) {
      final note = sortedNotes[i];
      final position = positions[i];
      final isSecond =
          prevPos != null && (position.value - prevPos).abs() <= 1.01;
      final shifted = isSecond && !prevShifted;
      prevShifted = shifted;
      prevPos = position.value;

      final headX = shifted ? xPosition + secondShift : xPosition;
      final yPosition = staffRenderer.positionToY(position);
      final headCenter = Offset(headX, staffTopLeft.dy + yPosition);

      staffRenderer.paintLedgerLines(canvas, headCenter, position);

      if (notesShowingAccidentals.contains(note.pitch.midiNumber)) {
        accidentalRenderer.paint(
          canvas,
          Offset(xPosition, headCenter.dy),
          note.pitch.accidental,
          isActive: isActive,
          extraLeftOffset: (accSlot % 2) * staffSpaceSize * 0.92,
        );
        accSlot++;
      }

      noteheadRenderer.paint(
        canvas,
        headCenter,
        duration: note.duration,
        isActive: isActive,
      );
    }

    final lowestY = staffTopLeft.dy + staffRenderer.positionToY(positions.first);
    final highestY = staffTopLeft.dy + staffRenderer.positionToY(positions.last);

    Offset? chordStemTip;
    if (chord.duration.needsStem && paintStem) {
      final stemEnd = stemRenderer.paintSpan(
        canvas,
        noteX: xPosition,
        startNoteY: stemUp ? lowestY : highestY,
        endNoteY: stemUp ? highestY : lowestY,
        direction: stemDirection,
        isActive: isActive,
      );
      chordStemTip = stemEnd;

      if (chord.duration.needsFlag && paintFlag) {
        flagRenderer.paint(
          canvas,
          stemEnd,
          direction: stemDirection,
          durationType: chord.duration.type,
          isActive: isActive,
        );
      }
    }

    if (chord.duration.dots > 0) {
      final highestPosition = positions.last;
      final noteCenter = Offset(xPosition, highestY);
      dotRenderer.paintNoteDots(
        canvas,
        noteCenter,
        highestPosition,
        chord.duration.dots,
      );
    }

    final fingerings = [
      for (final n in sortedNotes)
        if (n.fingering != null && n.fingering!.isNotEmpty) n.fingering!,
    ];
    if (fingerings.isNotEmpty) {
      final below = clef == ClefType.bass;
      final baseNoteY = below ? lowestY : highestY;
      final extremeY = chordStemTip != null
          ? (below
                ? math.max(baseNoteY, chordStemTip.dy)
                : math.min(baseNoteY, chordStemTip.dy))
          : baseNoteY;
      for (var idx = 0; idx < fingerings.length; idx++) {
        _paintFingeringLabel(
          canvas,
          text: fingerings[idx],
          xPosition: xPosition,
          staffTopY: staffTopLeft.dy,
          extremeY: extremeY,
          belowStaff: below,
          isActive: isActive,
          stackIndex: idx,
        );
      }
    }
  }

  void _paintFingeringLabel(
    Canvas canvas, {
    required String text,
    required double xPosition,
    required double staffTopY,
    required double extremeY,
    required bool belowStaff,
    required bool isActive,
    int stackIndex = 0,
  }) {
    final labelFamily = GlyphProvider.currentStyle.labelFontFamily;
    final fontSize =
        (staffSpaceSize * (labelFamily != null ? 1.34 : 1.18)).clamp(8.5, 14.5);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: labelFamily ?? 'Arial',
          package: labelFamily != null ? GlyphProvider.packageName : null,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: (isActive ? activeColor : color).withValues(alpha: 0.88),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final step = fontSize * 1.08;
    final y = belowStaff
        ? math.max(
                staffTopY + staffSpaceSize * 4.55,
                extremeY + staffSpaceSize * 0.75,
              ) +
              stackIndex * step
        : math.min(
                staffTopY - staffSpaceSize * 0.55 - tp.height,
                extremeY - staffSpaceSize * 0.75 - tp.height,
              ) -
              stackIndex * step;
    tp.paint(canvas, Offset(xPosition - tp.width / 2, y));
    tp.dispose();
  }

  /// Render a rest.
  void paintRest(
    Canvas canvas, {
    required Rest rest,
    required Offset staffTopLeft,
    required double xPosition,
  }) {
    restRenderer.paint(canvas, staffTopLeft, xPosition, rest.duration.type);

    if (rest.duration.dots > 0) {
      final restY = staffTopLeft.dy + (staffSpaceSize * 1.5);
      dotRenderer.paintRestDots(
        canvas,
        Offset(xPosition, restY),
        rest.duration.dots,
      );
    }
  }
}
