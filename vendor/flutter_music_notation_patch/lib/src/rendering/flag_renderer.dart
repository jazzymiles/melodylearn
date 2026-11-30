// lib/src/rendering/flag_renderer.dart

import 'package:flutter/material.dart';
import '../geometry/staff_units.dart';
import '../models/duration.dart';
import 'stem_renderer.dart';
import 'glyph_provider.dart';

/// Renders SMuFL Bravura flags anchored cleanly at the stem tip.
class FlagRenderer {
  final double staffSpaceSize;
  final Color color;
  final Color activeColor;

  const FlagRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
    this.activeColor = Colors.green,
  });

  void paint(
    Canvas canvas,
    Offset stemEnd, {
    required StemDirection direction,
    required DurationType durationType,
    bool isActive = false,
  }) {
    if (durationType.flagCount <= 0 || direction == StemDirection.none) return;
    final glyph = GlyphProvider.getFlagGlyph(
      durationType,
      direction == StemDirection.up,
    );
    if (glyph.isEmpty) return;

    final stemHalf =
        StaffUnits.stemThickness
            .toPixels(staffSpaceSize)
            .clamp(0.95, 1.45) /
        2.0;
    // In SMuFL Bravura, flag glyphs have their (0, 0) origin at the left edge
    // of the stem tip on the alphabetic baseline.
    GlyphProvider.paintSmuflGlyph(
      canvas,
      glyph,
      staffSpaceSize,
      Offset(stemEnd.dx - stemHalf, stemEnd.dy),
      color: isActive ? activeColor : color,
    );
  }
}
