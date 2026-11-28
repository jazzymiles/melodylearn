// lib/src/rendering/time_signature_renderer.dart

import 'package:flutter/material.dart';
import '../models/time_signature.dart';
import 'glyph_provider.dart';

/// Renders time signature symbols (numbers or symbols)
class TimeSignatureRenderer {
  final double staffSpaceSize;
  final Color color;

  const TimeSignatureRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
  });

  /// Paint the time signature
  void paint(
    Canvas canvas,
    double x,
    double staffTopY,
    TimeSignature timeSignature,
  ) {
    // Use symbols for common time and cut time
    if (timeSignature.isCommonTime) {
      _drawCommonTimeSymbol(canvas, x, staffTopY);
      return;
    }

    if (timeSignature.isCutTime) {
      _drawCutTimeSymbol(canvas, x, staffTopY);
      return;
    }

    // Draw stacked numbers
    _drawNumbers(canvas, x, staffTopY, timeSignature);
  }

  /// Draw common time symbol (C)
  void _drawCommonTimeSymbol(Canvas canvas, double x, double staffTopY) {
    final textPainter = GlyphProvider.getGlyph(
      GlyphProvider.timeSigCommon,
      staffSpaceSize * 4,
      color: color,
    );

    final y = staffTopY + (staffSpaceSize * 2) - textPainter.height / 2;
    textPainter.paint(canvas, Offset(x, y));
  }

  /// Draw cut time symbol (¢)
  void _drawCutTimeSymbol(Canvas canvas, double x, double staffTopY) {
    final textPainter = GlyphProvider.getGlyph(
      GlyphProvider.timeSigCutCommon,
      staffSpaceSize * 4,
      color: color,
    );

    final y = staffTopY + (staffSpaceSize * 2) - textPainter.height / 2;
    textPainter.paint(canvas, Offset(x, y));
  }

  /// Draw time signature as stacked numbers
  void _drawNumbers(
    Canvas canvas,
    double x,
    double staffTopY,
    TimeSignature timeSignature,
  ) {
    final fontSize = staffSpaceSize * 4;
    final numeratorPainter = GlyphProvider.getGlyph(
      GlyphProvider.getTimeSignatureNumber(timeSignature.beats),
      fontSize,
      color: color,
    );
    final denominatorPainter = GlyphProvider.getGlyph(
      GlyphProvider.getTimeSignatureNumber(timeSignature.beatUnit),
      fontSize,
      color: color,
    );

    // Position: centered on staff
    final staffMiddle = staffTopY + (staffSpaceSize * 2);
    final width = numeratorPainter.width > denominatorPainter.width
        ? numeratorPainter.width
        : denominatorPainter.width;

    // Numerator above middle line
    final numeratorY = staffMiddle - staffSpaceSize;
    numeratorPainter.paint(
      canvas,
      Offset(
        x + (width - numeratorPainter.width) / 2,
        numeratorY - numeratorPainter.height / 2,
      ),
    );

    // Denominator below middle line
    final denominatorY = staffMiddle + staffSpaceSize;
    denominatorPainter.paint(
      canvas,
      Offset(
        x + (width - denominatorPainter.width) / 2,
        denominatorY - denominatorPainter.height / 2,
      ),
    );
  }

  /// Calculate the width occupied by the time signature
  double getWidth(TimeSignature timeSignature) {
    if (timeSignature.isCommonTime || timeSignature.isCutTime) {
      return staffSpaceSize * 2.5;
    }

    // Use the wider of the two numbers
    final fontSize = staffSpaceSize * 4;
    final numeratorPainter = GlyphProvider.getGlyph(
      GlyphProvider.getTimeSignatureNumber(timeSignature.beats),
      fontSize,
    );
    final denominatorPainter = GlyphProvider.getGlyph(
      GlyphProvider.getTimeSignatureNumber(timeSignature.beatUnit),
      fontSize,
    );

    return (numeratorPainter.width > denominatorPainter.width
            ? numeratorPainter.width
            : denominatorPainter.width) +
        staffSpaceSize * 1.35;
  }
}
