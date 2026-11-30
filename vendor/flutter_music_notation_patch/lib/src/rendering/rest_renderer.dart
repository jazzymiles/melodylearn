// lib/src/rendering/rest_renderer.dart

import 'package:flutter/material.dart';
import '../models/duration.dart';
import 'glyph_provider.dart';

/// Renders SMuFL Bravura rest symbols at their canonical staff anchor lines.
class RestRenderer {
  final double staffSpaceSize;
  final Color color;

  const RestRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
  });

  /// SMuFL vertical baseline anchor from `staffTopLeft.dy`:
  /// - Whole rest (`\uE4E3`): hangs below 4th line (`staffTop + 1 * staffSpace`)
  /// - Half rest (`\uE4E4`) and shorter rests: anchored on middle line (`staffTop + 2 * staffSpace`)
  double _anchorOffsetFromTop(DurationType type) {
    switch (type) {
      case DurationType.whole:
      case DurationType.breve:
      case DurationType.long:
      case DurationType.maxima:
        return staffSpaceSize * 1.0;
      case DurationType.half:
      case DurationType.quarter:
      case DurationType.eighth:
      case DurationType.sixteenth:
      case DurationType.thirtySecond:
      case DurationType.sixtyFourth:
        return staffSpaceSize * 2.0;
    }
  }

  void paint(
    Canvas canvas,
    Offset staffTopLeft,
    double xPosition,
    DurationType durationType,
  ) {
    final glyph = GlyphProvider.getRestGlyph(durationType);
    GlyphProvider.paintSmuflGlyph(
      canvas,
      glyph,
      staffSpaceSize,
      Offset(xPosition, staffTopLeft.dy + _anchorOffsetFromTop(durationType)),
      color: color,
      centerHorizontally: true,
    );
  }

  double getWidth(DurationType type) {
    final glyph = GlyphProvider.getRestGlyph(type);
    return GlyphProvider.measureSmuflGlyph(glyph, staffSpaceSize).width;
  }
}
