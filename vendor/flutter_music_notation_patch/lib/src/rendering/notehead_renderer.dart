// lib/src/rendering/notehead_renderer.dart

import 'package:flutter/material.dart';
import '../geometry/staff_units.dart';
import '../models/duration.dart';
import 'glyph_provider.dart';

/// Renders noteheads using SMuFL Bravura glyphs aligned to the alphabetic baseline.
class NoteheadRenderer {
  final double staffSpaceSize;
  final Color color;
  final Color activeColor;

  const NoteheadRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
    this.activeColor = Colors.green,
  });

  static bool isWholeFamily(DurationType type) =>
      type == DurationType.whole ||
      type == DurationType.breve ||
      type == DurationType.long ||
      type == DurationType.maxima;

  /// Paint a notehead centered at [center].
  void paint(
    Canvas canvas,
    Offset center, {
    required NoteDuration duration,
    bool isActive = false,
  }) {
    final String glyphCode;
    if (isWholeFamily(duration.type)) {
      glyphCode = GlyphProvider.noteheadWhole;
    } else if (duration.type == DurationType.half) {
      glyphCode = GlyphProvider.noteheadHalf;
    } else {
      glyphCode = GlyphProvider.noteheadBlack;
    }

    GlyphProvider.paintSmuflGlyph(
      canvas,
      glyphCode,
      staffSpaceSize,
      center,
      color: isActive ? activeColor : color,
      centerHorizontally: true,
    );
  }

  static bool shouldBeFilled(NoteDuration duration) {
    return duration.type.isFilledNotehead;
  }

  Rect getBounds(Offset center, {DurationType type = DurationType.quarter}) {
    final width =
        (isWholeFamily(type)
            ? GlyphProvider.activeWholeNoteheadWidthSpaces
            : GlyphProvider.activeNoteheadWidthSpaces) *
        staffSpaceSize;
    final height = StaffUnits.noteheadHeight.toPixels(staffSpaceSize);
    return Rect.fromCenter(center: center, width: width, height: height);
  }
}
