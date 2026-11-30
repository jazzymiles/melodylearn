// lib/src/rendering/clef_renderer.dart

import 'package:flutter/material.dart';
import '../geometry/staff_position.dart';
import 'glyph_provider.dart';

/// Renders SMuFL Bravura clef symbols anchored on their canonical staff lines.
class ClefRenderer {
  final double staffSpaceSize;
  final Color color;

  const ClefRenderer({required this.staffSpaceSize, this.color = Colors.black});

  static String _glyphFor(ClefType clefType) => switch (clefType) {
    ClefType.treble => GlyphProvider.trebleClef,
    ClefType.bass => GlyphProvider.bassClef,
    ClefType.alto => GlyphProvider.altoClef,
    ClefType.tenor => GlyphProvider.tenorClef,
  };

  /// Vertical distance from `staffTopY` to the clef's SMuFL reference line:
  /// - Treble (G4): 2nd line from bottom = `staffTopY + 3 * staffSpace`
  /// - Bass (F3): 4th line from bottom = `staffTopY + 1 * staffSpace`
  /// - Alto (C4): middle line = `staffTopY + 2 * staffSpace`
  /// - Tenor (C4): 4th line from bottom = `staffTopY + 1 * staffSpace`
  double _anchorOffsetFromTop(ClefType clefType) => switch (clefType) {
    ClefType.treble => staffSpaceSize * 3.0,
    ClefType.bass => staffSpaceSize * 1.0,
    ClefType.alto => staffSpaceSize * 2.0,
    ClefType.tenor => staffSpaceSize * 1.0,
  };

  void paint(Canvas canvas, double x, double staffTopY, ClefType clefType) {
    GlyphProvider.paintSmuflGlyph(
      canvas,
      _glyphFor(clefType),
      staffSpaceSize,
      Offset(x, staffTopY + _anchorOffsetFromTop(clefType)),
      color: color,
    );
  }

  double getWidth(ClefType clefType) {
    return GlyphProvider.measureSmuflGlyph(
      _glyphFor(clefType),
      staffSpaceSize,
    ).width;
  }
}
