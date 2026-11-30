import 'package:flutter/material.dart';
import '../models/pitch.dart';
import '../models/duration.dart';
import '../models/notation_style.dart';

/// Provides SMuFL-compliant music glyphs and leak-free baseline painting.
class GlyphProvider {
  static const String bravura = 'Bravura';
  static const String petaluma = 'Petaluma';
  static const String packageName = 'flutter_music_notation';

  /// The active notation style (default: Bravura)
  static NotationStyle currentStyle = NotationStyle.bravura;

  static final Map<(NotationStyle, String, int), Size> _metricCache = {};

  // Clefs
  static const trebleClef = '\uE050';
  static const bassClef = '\uE062';
  static const altoClef = '\uE05C';
  static const tenorClef = '\uE05C';

  // Time signatures
  static const timeSig0 = 0xE080;
  static const timeSigCommon = '\uE08A';
  static const timeSigCutCommon = '\uE08B';

  // Accidentals
  static const sharp = '\uE262';
  static const flat = '\uE260';
  static const natural = '\uE261';
  static const doubleSharp = '\uE263';
  static const doubleFlat = '\uE264';

  // Rests
  static const wholeRest = '\uE4E3';
  static const halfRest = '\uE4E4';
  static const quarterRest = '\uE4E5';
  static const eighthRest = '\uE4E6';
  static const sixteenthRest = '\uE4E7';
  static const thirtySecondRest = '\uE4E8';
  static const sixtyFourthRest = '\uE4E9';

  // Noteheads
  static const noteheadBlack = '\uE0A4';
  static const noteheadHalf = '\uE0A3';
  static const noteheadWhole = '\uE0A2';

  // Flags
  static const flag8thUp = '\uE240';
  static const flag8thDown = '\uE241';
  static const flag16thUp = '\uE242';
  static const flag16thDown = '\uE243';
  static const flag32ndUp = '\uE244';
  static const flag32ndDown = '\uE245';
  static const flag64thUp = '\uE246';
  static const flag64thDown = '\uE247';

  static String _fontForGlyph(String _) {
    return switch (currentStyle) {
      NotationStyle.bravura => bravura,
      NotationStyle.petaluma => petaluma,
    };
  }

  /// Get a laid-out [TextPainter] for [codepoint]. Callers must `.dispose()` it.
  static TextPainter getGlyph(
    String codepoint,
    double size, {
    Color color = Colors.black,
  }) {
    final font = _fontForGlyph(codepoint);
    return TextPainter(
      text: TextSpan(
        text: codepoint,
        style: TextStyle(
          fontFamily: font,
          fontSize: size,
          fontWeight: FontWeight.w400,
          color: color,
          package: packageName,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// Paints a SMuFL glyph at `fontSize = staffSpaceSize * 4 * scale`, aligning
  /// the font's alphabetic baseline (`y = 0` in SMuFL) to `anchor.dy`, and
  /// immediately disposes the temporary [TextPainter].
  static Size paintSmuflGlyph(
    Canvas canvas,
    String codepoint,
    double staffSpaceSize,
    Offset anchor, {
    Color color = Colors.black,
    double scale = 1.0,
    bool centerHorizontally = false,
  }) {
    final tp = getGlyph(
      codepoint,
      staffSpaceSize * 4.0 * scale,
      color: color,
    );
    final baseline = tp.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final dx = centerHorizontally ? anchor.dx - tp.width / 2 : anchor.dx;
    tp.paint(canvas, Offset(dx, anchor.dy - baseline));
    final size = tp.size;
    tp.dispose();
    return size;
  }

  /// Measures a SMuFL glyph at `fontSize = staffSpaceSize * 4 * scale` with
  /// memoization and immediate [TextPainter] disposal.
  static Size measureSmuflGlyph(
    String codepoint,
    double staffSpaceSize, {
    double scale = 1.0,
  }) {
    final quantized = (staffSpaceSize * scale * 20).round();
    final key = (currentStyle, codepoint, quantized);
    final cached = _metricCache[key];
    if (cached != null) return cached;
    if (_metricCache.length > 512) _metricCache.clear();
    final tp = getGlyph(codepoint, staffSpaceSize * 4.0 * scale);
    final size = tp.size;
    tp.dispose();
    _metricCache[key] = size;
    return size;
  }

  static String getAccidentalGlyph(Accidental accidental) {
    switch (accidental) {
      case Accidental.doubleFlat:
        return doubleFlat;
      case Accidental.flat:
        return flat;
      case Accidental.natural:
        return natural;
      case Accidental.sharp:
        return sharp;
      case Accidental.doubleSharp:
        return doubleSharp;
    }
  }

  static String getRestGlyph(DurationType type) {
    switch (type) {
      case DurationType.whole:
      case DurationType.breve:
      case DurationType.long:
      case DurationType.maxima:
        return wholeRest;
      case DurationType.half:
        return halfRest;
      case DurationType.quarter:
        return quarterRest;
      case DurationType.eighth:
        return eighthRest;
      case DurationType.sixteenth:
        return sixteenthRest;
      case DurationType.thirtySecond:
        return thirtySecondRest;
      case DurationType.sixtyFourth:
        return sixtyFourthRest;
    }
  }

  static String getTimeSignatureNumber(int value) {
    return value
        .toString()
        .split('')
        .map((digit) => String.fromCharCode(timeSig0 + int.parse(digit)))
        .join();
  }

  static String getFlagGlyph(DurationType type, bool stemUp) {
    switch (type) {
      case DurationType.eighth:
        return stemUp ? flag8thUp : flag8thDown;
      case DurationType.sixteenth:
        return stemUp ? flag16thUp : flag16thDown;
      case DurationType.thirtySecond:
        return stemUp ? flag32ndUp : flag32ndDown;
      case DurationType.sixtyFourth:
        return stemUp ? flag64thUp : flag64thDown;
      default:
        return '';
    }
  }

  static void setNotationStyle(NotationStyle style) {
    currentStyle = style;
  }
}
