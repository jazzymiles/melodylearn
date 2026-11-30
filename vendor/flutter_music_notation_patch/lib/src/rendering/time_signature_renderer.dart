// lib/src/rendering/time_signature_renderer.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/time_signature.dart';
import 'glyph_provider.dart';

/// Renders SMuFL Bravura time signatures aligned via alphabetic baseline.
class TimeSignatureRenderer {
  final double staffSpaceSize;
  final Color color;

  const TimeSignatureRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
  });

  void paint(
    Canvas canvas,
    double x,
    double staffTopY,
    TimeSignature timeSignature,
  ) {
    if (!timeSignature.visible) return;
    if (timeSignature.isCommonTime) {
      GlyphProvider.paintSmuflGlyph(
        canvas,
        GlyphProvider.timeSigCommon,
        staffSpaceSize,
        Offset(x, staffTopY + staffSpaceSize * 2.0),
        color: color,
      );
      return;
    }

    if (timeSignature.isCutTime) {
      GlyphProvider.paintSmuflGlyph(
        canvas,
        GlyphProvider.timeSigCutCommon,
        staffSpaceSize,
        Offset(x, staffTopY + staffSpaceSize * 2.0),
        color: color,
      );
      return;
    }

    _drawNumbers(canvas, x, staffTopY, timeSignature);
  }

  void _drawNumbers(
    Canvas canvas,
    double x,
    double staffTopY,
    TimeSignature timeSignature,
  ) {
    final numCode = GlyphProvider.getTimeSignatureNumber(timeSignature.beats);
    final denCode = GlyphProvider.getTimeSignatureNumber(
      timeSignature.beatUnit,
    );
    final numWidth = GlyphProvider.measureSmuflGlyph(
      numCode,
      staffSpaceSize,
    ).width;
    final denWidth = GlyphProvider.measureSmuflGlyph(
      denCode,
      staffSpaceSize,
    ).width;
    final centerX = x + math.max(numWidth, denWidth) / 2.0;

    GlyphProvider.paintSmuflGlyph(
      canvas,
      numCode,
      staffSpaceSize,
      Offset(centerX, staffTopY + staffSpaceSize * 1.0),
      color: color,
      centerHorizontally: true,
    );
    GlyphProvider.paintSmuflGlyph(
      canvas,
      denCode,
      staffSpaceSize,
      Offset(centerX, staffTopY + staffSpaceSize * 3.0),
      color: color,
      centerHorizontally: true,
    );
  }

  double getWidth(TimeSignature timeSignature) {
    if (!timeSignature.visible) return 0;
    if (timeSignature.isCommonTime) {
      return GlyphProvider.measureSmuflGlyph(
            GlyphProvider.timeSigCommon,
            staffSpaceSize,
          ).width +
          staffSpaceSize * 0.6;
    }
    if (timeSignature.isCutTime) {
      return GlyphProvider.measureSmuflGlyph(
            GlyphProvider.timeSigCutCommon,
            staffSpaceSize,
          ).width +
          staffSpaceSize * 0.6;
    }

    final numWidth = GlyphProvider.measureSmuflGlyph(
      GlyphProvider.getTimeSignatureNumber(timeSignature.beats),
      staffSpaceSize,
    ).width;
    final denWidth = GlyphProvider.measureSmuflGlyph(
      GlyphProvider.getTimeSignatureNumber(timeSignature.beatUnit),
      staffSpaceSize,
    ).width;
    return math.max(numWidth, denWidth) + staffSpaceSize * 0.85;
  }
}
