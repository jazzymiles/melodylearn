// lib/src/rendering/notehead_renderer.dart

import 'package:flutter/material.dart';
import '../geometry/staff_units.dart';
import '../models/duration.dart';
import 'glyph_provider.dart';

/// Renders noteheads using SMuFL glyphs (Bravura / Petaluma)
class NoteheadRenderer {
  final double staffSpaceSize;
  final Color color;
  final Color activeColor;

  const NoteheadRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
    this.activeColor = Colors.green,
  });

  /// Paint a notehead at the given center position
  void paint(
    Canvas canvas,
    Offset center, {
    required NoteDuration duration,
    bool isActive = false,
  }) {
    final String glyphCode;
    if (duration.type == DurationType.whole ||
        duration.type == DurationType.breve ||
        duration.type == DurationType.long ||
        duration.type == DurationType.maxima) {
      glyphCode = GlyphProvider.noteheadWhole;
    } else if (duration.type == DurationType.half) {
      glyphCode = GlyphProvider.noteheadHalf;
    } else {
      glyphCode = GlyphProvider.noteheadBlack;
    }

    final size = staffSpaceSize * 4.0;
    final glyphColor = isActive ? activeColor : color;
    final glyph = GlyphProvider.getGlyph(glyphCode, size, color: glyphColor);

    // Centering the notehead perfectly using font metrics.
    // In SMuFL, the notehead's vertical center sits exactly on the baseline.
    // The TextPainter paints from the top-left of the bounding box, so the baseline
    // is at y + baselineOffset. Thus, painting at y = center.dy - baselineOffset
    // will align the baseline (and the notehead's center) exactly with center.dy.
    final baseline = glyph.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );

    final x = center.dx - glyph.width / 2;
    final y = center.dy - baseline;

    // Draw premium soft glow behind active notes
    if (isActive) {
      final glowRadius = staffSpaceSize * 1.25;
      final paintGlow = Paint()
        ..shader = RadialGradient(
          colors: [
            activeColor.withValues(alpha: 0.5),
            activeColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius));
      canvas.drawCircle(center, glowRadius, paintGlow);
    }

    glyph.paint(canvas, Offset(x, y));
  }

  /// Determine if a notehead should be filled based on duration
  static bool shouldBeFilled(NoteDuration duration) {
    // Quarter notes and shorter are filled (black)
    // Half notes and longer are hollow (white)
    return duration.type.isFilledNotehead;
  }

  /// Get the bounds of the notehead (useful for collision detection)
  Rect getBounds(Offset center) {
    final width = StaffUnits.noteheadWidth.toPixels(staffSpaceSize);
    final height = StaffUnits.noteheadHeight.toPixels(staffSpaceSize);

    return Rect.fromCenter(center: center, width: width, height: height);
  }
}
