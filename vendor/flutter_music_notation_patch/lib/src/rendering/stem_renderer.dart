// lib/src/rendering/stem_renderer.dart

import 'package:flutter/material.dart';
import '../geometry/staff_position.dart';
import '../geometry/staff_units.dart';
import 'glyph_provider.dart';

/// Direction of a note stem.
enum StemDirection {
  up,
  down,
  none,
}

/// Renders note stems joined cleanly at SMuFL Bravura `stemUpSE` / `stemDownNW`.
class StemRenderer {
  final double staffSpaceSize;
  final Color color;
  final Color activeColor;

  const StemRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
    this.activeColor = Colors.green,
  });

  double get effectiveThickness =>
      StaffUnits.stemThickness.toPixels(staffSpaceSize).clamp(1.05, 1.55);

  /// Horizontal X center of a stem attached to a notehead centered at [noteX].
  double stemXForNote(double noteX, StemDirection direction) {
    if (direction == StemDirection.none) return noteX;
    final halfHeadWidth =
        (GlyphProvider.activeNoteheadWidthSpaces * staffSpaceSize) / 2.0;
    final halfStem = effectiveThickness / 2.0;
    return direction == StemDirection.up
        ? noteX + halfHeadWidth - halfStem
        : noteX - halfHeadWidth + halfStem;
  }

  /// Vertical Y attachment point inside the tilted SMuFL notehead curve.
  double stemStartYForNote(double noteY, StemDirection direction) {
    if (direction == StemDirection.none) return noteY;
    final anchorDy = StaffUnits.stemAnchorOffset.toPixels(staffSpaceSize);
    return direction == StemDirection.up ? noteY - anchorDy : noteY + anchorDy;
  }

  /// Paint a single-note stem and return the stem tip position.
  Offset paint(
    Canvas canvas,
    Offset noteheadCenter, {
    required StemDirection direction,
    bool isActive = false,
  }) {
    return paintSpan(
      canvas,
      noteX: noteheadCenter.dx,
      startNoteY: noteheadCenter.dy,
      endNoteY: noteheadCenter.dy,
      direction: direction,
      isActive: isActive,
    );
  }

  /// Paint a stem spanning from [startNoteY] through [endNoteY] plus stem length.
  Offset paintSpan(
    Canvas canvas, {
    required double noteX,
    required double startNoteY,
    required double endNoteY,
    required StemDirection direction,
    bool isActive = false,
  }) {
    if (direction == StemDirection.none) return Offset(noteX, endNoteY);

    final thickness = effectiveThickness;
    final length = StaffUnits.stemLength.toPixels(staffSpaceSize);
    final x = stemXForNote(noteX, direction);
    final fromY = stemStartYForNote(startNoteY, direction);
    final tipY = direction == StemDirection.up
        ? endNoteY - length
        : endNoteY + length;

    final paint = Paint()
      ..color = isActive ? activeColor : color
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.butt
      ..style = PaintingStyle.stroke;

    canvas.drawLine(Offset(x, fromY), Offset(x, tipY), paint);
    return Offset(x, tipY);
  }

  static StemDirection determineStemDirection(StaffPosition position) {
    return position.value >= 4 ? StemDirection.down : StemDirection.up;
  }

  static StemDirection determineStemDirectionForChord(
    List<StaffPosition> positions,
  ) {
    if (positions.isEmpty) return StemDirection.up;
    final averagePosition =
        positions.map((p) => p.value).reduce((a, b) => a + b) /
        positions.length;
    return averagePosition >= 4 ? StemDirection.down : StemDirection.up;
  }

  Offset getStemEnd(Offset noteheadCenter, StemDirection direction) {
    if (direction == StemDirection.none) return noteheadCenter;
    final length = StaffUnits.stemLength.toPixels(staffSpaceSize);
    final x = stemXForNote(noteheadCenter.dx, direction);
    return direction == StemDirection.up
        ? Offset(x, noteheadCenter.dy - length)
        : Offset(x, noteheadCenter.dy + length);
  }
}
