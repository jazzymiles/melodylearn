// lib/src/rendering/accidental_renderer.dart

import 'package:flutter/material.dart';
import '../models/pitch.dart';
import '../geometry/staff_units.dart';
import 'glyph_provider.dart';

/// Renders SMuFL Bravura accidental symbols aligned to the notehead's staff line.
class AccidentalRenderer {
  final double staffSpaceSize;
  final Color color;
  final Color activeColor;

  const AccidentalRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
    this.activeColor = Colors.green,
  });

  void paint(
    Canvas canvas,
    Offset noteheadCenter,
    Accidental accidental, {
    bool isActive = false,
    double extraLeftOffset = 0.0,
  }) {
    final codepoint = GlyphProvider.getAccidentalGlyph(accidental);
    final glyphWidth = GlyphProvider.measureSmuflGlyph(
      codepoint,
      staffSpaceSize,
    ).width;
    final noteheadWidth =
        GlyphProvider.activeNoteheadWidthSpaces * staffSpaceSize;
    final padding = StaffUnits.accidentalPadding.toPixels(staffSpaceSize);
    final x =
        noteheadCenter.dx -
        noteheadWidth / 2 -
        padding -
        glyphWidth -
        extraLeftOffset;

    GlyphProvider.paintSmuflGlyph(
      canvas,
      codepoint,
      staffSpaceSize,
      Offset(x, noteheadCenter.dy),
      color: isActive ? activeColor : color,
    );
  }

  double getWidth(Accidental accidental) {
    final codepoint = GlyphProvider.getAccidentalGlyph(accidental);
    final glyphWidth = GlyphProvider.measureSmuflGlyph(
      codepoint,
      staffSpaceSize,
    ).width;
    final padding = StaffUnits.accidentalPadding.toPixels(staffSpaceSize);
    return glyphWidth + padding;
  }
}
