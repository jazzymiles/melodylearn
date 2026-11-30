// lib/src/rendering/key_signature_renderer.dart

import 'package:flutter/material.dart';
import '../models/key_signature.dart';
import '../geometry/staff_position.dart';
import 'glyph_provider.dart';

/// Renders SMuFL Bravura key signatures aligned via alphabetic baseline.
class KeySignatureRenderer {
  final double staffSpaceSize;
  final Color color;

  const KeySignatureRenderer({
    required this.staffSpaceSize,
    this.color = Colors.black,
  });

  static const double _stepInStaffSpaces = 0.92;

  void paint(
    Canvas canvas,
    double x,
    double staffTopY,
    KeySignature keySignature,
    ClefType clefType,
  ) {
    if (keySignature.accidentals == 0) return;

    final positions = _getAccidentalPositions(keySignature, clefType);
    final glyph = keySignature.usesSharps
        ? GlyphProvider.sharp
        : GlyphProvider.flat;
    final spacing = staffSpaceSize * _stepInStaffSpaces;

    for (var i = 0; i < positions.length; i++) {
      final anchorY = staffTopY + (positions[i] * staffSpaceSize / 2.0);
      GlyphProvider.paintSmuflGlyph(
        canvas,
        glyph,
        staffSpaceSize,
        Offset(x + i * spacing, anchorY),
        color: color,
      );
    }
  }

  List<double> _getAccidentalPositions(
    KeySignature keySignature,
    ClefType clefType,
  ) {
    final count = keySignature.accidentals.abs();
    return keySignature.usesSharps
        ? _getSharpPositions(clefType, count)
        : _getFlatPositions(clefType, count);
  }

  List<double> _getSharpPositions(ClefType clefType, int count) {
    switch (clefType) {
      case ClefType.treble:
        const positions = [0.0, 3.0, -1.0, 2.0, 5.0, 1.0, 4.0];
        return positions.take(count).toList();
      case ClefType.bass:
        const positions = [2.0, 5.0, 1.0, 4.0, 7.0, 3.0, 6.0];
        return positions.take(count).toList();
      case ClefType.alto:
        const positions = [1.0, 5.0, 0.0, 4.0, 7.0, 2.0, 6.0];
        return positions.take(count).toList();
      case ClefType.tenor:
        const positions = [6.0, 2.0, 5.0, 1.0, 4.0, 0.0, 3.0];
        return positions.take(count).toList();
    }
  }

  List<double> _getFlatPositions(ClefType clefType, int count) {
    switch (clefType) {
      case ClefType.treble:
        const positions = [4.0, 1.0, 5.0, 2.0, 6.0, 3.0, 7.0];
        return positions.take(count).toList();
      case ClefType.bass:
        const positions = [6.0, 3.0, 7.0, 4.0, 8.0, 5.0, 9.0];
        return positions.take(count).toList();
      case ClefType.alto:
        const positions = [5.0, 2.0, 6.0, 3.0, 7.0, 4.0, 8.0];
        return positions.take(count).toList();
      case ClefType.tenor:
        const positions = [3.0, 0.0, 4.0, 1.0, 5.0, 2.0, 6.0];
        return positions.take(count).toList();
    }
  }

  double getWidth(KeySignature keySignature) {
    if (keySignature.accidentals == 0) return 0;
    final count = keySignature.accidentals.abs();
    final glyph = keySignature.usesSharps
        ? GlyphProvider.sharp
        : GlyphProvider.flat;
    final glyphW = GlyphProvider.measureSmuflGlyph(glyph, staffSpaceSize).width;
    return (count - 1) * (staffSpaceSize * _stepInStaffSpaces) + glyphW;
  }
}
