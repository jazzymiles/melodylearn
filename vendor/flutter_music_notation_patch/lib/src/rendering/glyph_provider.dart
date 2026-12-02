import 'package:flutter/material.dart';
import '../models/pitch.dart';
import '../models/duration.dart';
import '../models/notation_style.dart';

class _ResolvedGlyph {
  const _ResolvedGlyph({
    required this.text,
    required this.fontFamily,
    this.scale = 1.0,
    this.yRefSpaces = 0.0,
    this.xBearingSpaces = 0.0,
    this.visualWidthSpaces,
    this.flipVertically = false,
  });

  final String text;
  final String fontFamily;
  final double scale;
  final double yRefSpaces;
  final double xBearingSpaces;
  final double? visualWidthSpaces;
  final bool flipVertically;
}

/// Provides calibrated music glyphs across SMuFL (Bravura, Petaluma, Leland,
/// Gootville), LilyPond PUA (Gonville), and Unicode Musical Symbols (Noto Music,
/// Symbola), with leak-free baseline painting.
class GlyphProvider {
  static const String bravura = 'Bravura';
  static const String petaluma = 'Petaluma';
  static const String packageName = 'flutter_music_notation';

  /// The active notation style (default: Bravura for standalone package tests;
  /// MelodyLearn binds this to the user's selected StudioPreferences font).
  static NotationStyle currentStyle = NotationStyle.bravura;

  static final Map<(NotationStyle, String, int), Size> _metricCache = {};

  static double get activeNoteheadWidthSpaces =>
      currentStyle.noteheadWidthSpaces;
  static double get activeWholeNoteheadWidthSpaces =>
      currentStyle.wholeNoteheadWidthSpaces;

  // Canonical semantic SMuFL tokens accepted by paintSmuflGlyph / measureSmuflGlyph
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

  static bool _isTimeSigDigits(String token) {
    if (token.isEmpty) return false;
    for (final rune in token.runes) {
      if (rune < timeSig0 || rune > timeSig0 + 9) return false;
    }
    return true;
  }

  static String _asciiDigitsFromTimeSig(String token) =>
      String.fromCharCodes(token.runes.map((r) => 0x30 + (r - timeSig0)));

  static _ResolvedGlyph _resolve(String token, NotationStyle style) {
    switch (style) {
      case NotationStyle.petaluma:
      case NotationStyle.petalumaScript:
        if (_isTimeSigDigits(token)) {
          // Petaluma's SMuFL time-sig digits are 4 staff-spaces tall (large lead-sheet style);
          // scale by 0.52 so numerator and denominator stack cleanly inside 4 spaces.
          return _ResolvedGlyph(
            text: token,
            fontFamily: style.fontFamily,
            scale: 0.52,
          );
        }
        return _ResolvedGlyph(text: token, fontFamily: style.fontFamily);

      case NotationStyle.bravura:
      case NotationStyle.leland:
      case NotationStyle.gootville:
        return _ResolvedGlyph(text: token, fontFamily: style.fontFamily);

      case NotationStyle.lelandText:
        // LelandText contains inline accidentals; fall back to Leland for staff
        // clefs, noteheads, rests, flags, and time signatures.
        final isAccidental =
            token == sharp ||
            token == flat ||
            token == natural ||
            token == doubleSharp ||
            token == doubleFlat;
        return _ResolvedGlyph(
          text: token,
          fontFamily: isAccidental ? 'LelandText' : 'Leland',
          scale: isAccidental ? 1.12 : 0.94,
        );

      case NotationStyle.petalumaText:
        if (_isTimeSigDigits(token)) {
          return _ResolvedGlyph(
            text: token,
            fontFamily: style.fontFamily,
            scale: 0.60,
          );
        }
        return _ResolvedGlyph(
          text: token,
          fontFamily: style.fontFamily,
          scale: 1.15,
        );

      case NotationStyle.gootvilleText:
        return _ResolvedGlyph(
          text: token,
          fontFamily: style.fontFamily,
          scale: 1.15,
        );

      case NotationStyle.bravuraText:
        const s = 1.15;
        if (_isTimeSigDigits(token)) {
          // BravuraText time-signature digits have zero advance; render from Bravura.
          return _ResolvedGlyph(text: token, fontFamily: 'Bravura', scale: 0.92);
        }
        final yBase = switch (token) {
          trebleClef => 0.80,
          bassClef => 2.40,
          altoClef => 1.60,
          timeSigCommon || timeSigCutCommon => 0.0,
          _ => 1.60,
        };
        return _ResolvedGlyph(
          text: token,
          fontFamily: 'BravuraText',
          scale: s,
          yRefSpaces: yBase * s,
        );

      case NotationStyle.gonville11:
      case NotationStyle.gonville18:
      case NotationStyle.gonville26:
        return _resolveGonville(token, style.fontFamily);

      case NotationStyle.notoMusic:
        return _resolveNotoMusic(token);

      case NotationStyle.symbola:
        return _resolveSymbola(token, isClassicV11: false);

      case NotationStyle.symbolaClassic:
        return _resolveSymbola(token, isClassicV11: true);
    }
  }

  static _ResolvedGlyph _resolveGonville(String token, String family) {
    if (_isTimeSigDigits(token)) {
      final ascii = _asciiDigitsFromTimeSig(token);
      return _ResolvedGlyph(
        text: ascii,
        fontFamily: family,
        yRefSpaces: 0.974,
      );
    }
    final mapped = switch (token) {
      trebleClef => '\uE11A',
      bassClef => '\uE119',
      altoClef => '\uE117',
      timeSigCommon => '\uE1A7',
      timeSigCutCommon => '\uE1A6',
      flat => '\uE13D',
      natural => '\uE160',
      sharp => '\uE187',
      doubleSharp => '\uE18F',
      doubleFlat => '\uE146',
      wholeRest => '\uE17C',
      halfRest => '\uE178',
      quarterRest => '\uE16F',
      eighthRest => '\uE17A',
      sixteenthRest => '\uE17B',
      thirtySecondRest => '\uE172',
      sixtyFourthRest => '\uE173',
      noteheadWhole => '\uE180',
      noteheadHalf => '\uE150',
      noteheadBlack => '\uE14F',
      flag8thUp => '\uE197',
      flag8thDown => '\uE196',
      flag16thUp => '\uE199',
      flag16thDown => '\uE198',
      flag32ndUp => '\uE19B',
      flag32ndDown => '\uE19A',
      flag64thUp => '\uE19D',
      flag64thDown => '\uE19C',
      _ => token,
    };
    return _ResolvedGlyph(text: mapped, fontFamily: family);
  }

  static _ResolvedGlyph _resolveNotoMusic(String token) {
    const fam = 'NotoMusic';
    if (_isTimeSigDigits(token)) {
      final ascii = _asciiDigitsFromTimeSig(token);
      return _ResolvedGlyph(
        text: ascii,
        fontFamily: fam,
        scale: 0.69,
        yRefSpaces: 0.99,
        xBearingSpaces: 0.06,
        visualWidthSpaces: 1.48 * ascii.length,
      );
    }
    return switch (token) {
      trebleClef => _ResolvedGlyph(
        text: String.fromCharCode(0x1D11E),
        fontFamily: fam,
        yRefSpaces: 1.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 2.45,
      ),
      bassClef => _ResolvedGlyph(
        text: String.fromCharCode(0x1D122),
        fontFamily: fam,
        yRefSpaces: 3.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 2.77,
      ),
      altoClef => _ResolvedGlyph(
        text: String.fromCharCode(0x1D121),
        fontFamily: fam,
        yRefSpaces: 2.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 2.70,
      ),
      noteheadBlack => _ResolvedGlyph(
        text: String.fromCharCode(0x1D158),
        fontFamily: fam,
        yRefSpaces: 0.536,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.19,
      ),
      noteheadHalf => _ResolvedGlyph(
        text: String.fromCharCode(0x1D157),
        fontFamily: fam,
        yRefSpaces: 0.536,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.19,
      ),
      noteheadWhole => _ResolvedGlyph(
        text: String.fromCharCode(0x1D15D),
        fontFamily: fam,
        yRefSpaces: 0.536,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.66,
      ),
      sharp => const _ResolvedGlyph(
        text: '\u266F',
        fontFamily: fam,
        yRefSpaces: 0.525,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 0.90,
      ),
      flat => const _ResolvedGlyph(
        text: '\u266D',
        fontFamily: fam,
        yRefSpaces: 0.54,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 0.80,
      ),
      natural => const _ResolvedGlyph(
        text: '\u266E',
        fontFamily: fam,
        yRefSpaces: 0.53,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 0.71,
      ),
      doubleSharp => _ResolvedGlyph(
        text: String.fromCharCode(0x1D12A),
        fontFamily: fam,
        yRefSpaces: 0.524,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.04,
      ),
      doubleFlat => _ResolvedGlyph(
        text: String.fromCharCode(0x1D12B),
        fontFamily: fam,
        yRefSpaces: 0.54,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.47,
      ),
      wholeRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13B),
        fontFamily: fam,
        scale: 0.78,
        yRefSpaces: 1.56,
        xBearingSpaces: 0.16,
        visualWidthSpaces: 2.13,
      ),
      halfRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13C),
        fontFamily: fam,
        scale: 0.78,
        yRefSpaces: 0.78,
        xBearingSpaces: 0.16,
        visualWidthSpaces: 2.13,
      ),
      quarterRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13D),
        fontFamily: fam,
        yRefSpaces: 2.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.03,
      ),
      eighthRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13E),
        fontFamily: fam,
        yRefSpaces: 2.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.05,
      ),
      sixteenthRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13F),
        fontFamily: fam,
        yRefSpaces: 2.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.32,
      ),
      thirtySecondRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D140),
        fontFamily: fam,
        yRefSpaces: 2.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.38,
      ),
      sixtyFourthRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D141),
        fontFamily: fam,
        yRefSpaces: 2.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.45,
      ),
      flag8thUp || flag8thDown => _ResolvedGlyph(
        text: String.fromCharCode(0x1D16E),
        fontFamily: fam,
        yRefSpaces: 4.036,
        visualWidthSpaces: 1.10,
        flipVertically: token == flag8thDown,
      ),
      flag16thUp || flag16thDown => _ResolvedGlyph(
        text: String.fromCharCode(0x1D16F),
        fontFamily: fam,
        yRefSpaces: 4.036,
        visualWidthSpaces: 1.14,
        flipVertically: token == flag16thDown,
      ),
      flag32ndUp || flag32ndDown => _ResolvedGlyph(
        text: String.fromCharCode(0x1D170),
        fontFamily: fam,
        yRefSpaces: 4.616,
        visualWidthSpaces: 1.15,
        flipVertically: token == flag32ndDown,
      ),
      flag64thUp || flag64thDown => _ResolvedGlyph(
        text: String.fromCharCode(0x1D171),
        fontFamily: fam,
        yRefSpaces: 5.320,
        visualWidthSpaces: 1.15,
        flipVertically: token == flag64thDown,
      ),
      timeSigCommon => _ResolvedGlyph(
        text: String.fromCharCode(0x1D134),
        fontFamily: fam,
        yRefSpaces: 2.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.69,
      ),
      timeSigCutCommon => _ResolvedGlyph(
        text: String.fromCharCode(0x1D135),
        fontFamily: fam,
        yRefSpaces: 2.00,
        xBearingSpaces: 0.20,
        visualWidthSpaces: 1.69,
      ),
      _ => _ResolvedGlyph(text: token, fontFamily: fam),
    };
  }

  static _ResolvedGlyph _resolveSymbola(
    String token, {
    required bool isClassicV11,
  }) {
    final fam = isClassicV11 ? 'SymbolaClassic' : 'Symbola';
    final vShift = isClassicV11 ? -0.129 : 0.0;
    if (_isTimeSigDigits(token)) {
      final ascii = _asciiDigitsFromTimeSig(token);
      return _ResolvedGlyph(
        text: ascii,
        fontFamily: fam,
        scale: 0.72,
        yRefSpaces: 0.99,
        xBearingSpaces: 0.07,
        visualWidthSpaces: 1.32 * ascii.length,
      );
    }
    return switch (token) {
      trebleClef => _ResolvedGlyph(
        text: String.fromCharCode(0x1D11E),
        fontFamily: fam,
        scale: 1.38,
        yRefSpaces: (0.24 + vShift) * 1.38,
        xBearingSpaces: -2.723 * 1.38,
        visualWidthSpaces: 2.723 * 1.38,
      ),
      bassClef => _ResolvedGlyph(
        text: String.fromCharCode(0x1D122),
        fontFamily: fam,
        scale: 1.38,
        yRefSpaces: (2.25 + vShift) * 1.38,
        xBearingSpaces: -2.723 * 1.38,
        visualWidthSpaces: 2.723 * 1.38,
      ),
      altoClef => _ResolvedGlyph(
        text: String.fromCharCode(0x1D121),
        fontFamily: fam,
        scale: 1.38,
        yRefSpaces: (1.22 + vShift) * 1.38,
        xBearingSpaces: -2.723 * 1.38,
        visualWidthSpaces: 2.723 * 1.38,
      ),
      noteheadBlack => _ResolvedGlyph(
        text: String.fromCharCode(0x1D158),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (-0.325 + vShift) * 1.42,
        xBearingSpaces: 0.186,
        visualWidthSpaces: 1.19,
      ),
      noteheadHalf => _ResolvedGlyph(
        text: String.fromCharCode(0x1D157),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (-0.325 + vShift) * 1.42,
        xBearingSpaces: 0.186,
        visualWidthSpaces: 1.19,
      ),
      noteheadWhole => _ResolvedGlyph(
        text: String.fromCharCode(0x1D15D),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (-0.321 + vShift) * 1.42,
        xBearingSpaces: 0.186,
        visualWidthSpaces: 1.60,
      ),
      sharp => _ResolvedGlyph(
        text: '\u266F',
        fontFamily: fam,
        scale: 0.72,
        yRefSpaces: 0.82,
        xBearingSpaces: 0.11,
        visualWidthSpaces: 0.95,
      ),
      flat => _ResolvedGlyph(
        text: '\u266D',
        fontFamily: fam,
        scale: 0.72,
        yRefSpaces: 0.55,
        xBearingSpaces: 0.21,
        visualWidthSpaces: 0.93,
      ),
      natural => _ResolvedGlyph(
        text: '\u266E',
        fontFamily: fam,
        scale: 0.72,
        yRefSpaces: 0.82,
        xBearingSpaces: 0.21,
        visualWidthSpaces: 0.75,
      ),
      doubleSharp => _ResolvedGlyph(
        text: String.fromCharCode(0x1D12A),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (-0.136 + vShift) * 1.42,
        xBearingSpaces: 0.186,
        visualWidthSpaces: 1.07,
      ),
      doubleFlat => _ResolvedGlyph(
        text: String.fromCharCode(0x1D12B),
        fontFamily: fam,
        scale: 1.25,
        yRefSpaces: (0.05 + vShift) * 1.25,
        xBearingSpaces: 0.36,
        visualWidthSpaces: 1.32,
      ),
      wholeRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13B),
        fontFamily: fam,
        scale: 1.25,
        yRefSpaces: (0.633 + vShift) * 1.25,
        xBearingSpaces: 0.12,
        visualWidthSpaces: 1.30,
      ),
      halfRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13C),
        fontFamily: fam,
        scale: 1.25,
        yRefSpaces: (0.047 + vShift) * 1.25,
        xBearingSpaces: 0.12,
        visualWidthSpaces: 1.30,
      ),
      quarterRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13D),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (0.335 + vShift) * 1.42,
        xBearingSpaces: 0.27,
        visualWidthSpaces: 1.04,
      ),
      eighthRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13E),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (0.05 + vShift) * 1.42,
        xBearingSpaces: 0.09,
        visualWidthSpaces: 1.07,
      ),
      sixteenthRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D13F),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (0.26 + vShift) * 1.42,
        xBearingSpaces: 0.09,
        visualWidthSpaces: 1.32,
      ),
      thirtySecondRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D140),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (0.35 + vShift) * 1.42,
        xBearingSpaces: 0.09,
        visualWidthSpaces: 1.38,
      ),
      sixtyFourthRest => _ResolvedGlyph(
        text: String.fromCharCode(0x1D141),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (0.45 + vShift) * 1.42,
        xBearingSpaces: 0.09,
        visualWidthSpaces: 1.45,
      ),
      flag8thUp || flag8thDown => _ResolvedGlyph(
        text: String.fromCharCode(0x1D16E),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (2.031 + vShift) * 1.42,
        xBearingSpaces: -0.324,
        visualWidthSpaces: 1.12,
        flipVertically: token == flag8thDown,
      ),
      flag16thUp || flag16thDown => _ResolvedGlyph(
        text: String.fromCharCode(0x1D16F),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (2.031 + vShift) * 1.42,
        xBearingSpaces: -0.324,
        visualWidthSpaces: 1.12,
        flipVertically: token == flag16thDown,
      ),
      flag32ndUp || flag32ndDown => _ResolvedGlyph(
        text: String.fromCharCode(0x1D170),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (2.480 + vShift) * 1.42,
        xBearingSpaces: -0.324,
        visualWidthSpaces: 1.12,
        flipVertically: token == flag32ndDown,
      ),
      flag64thUp || flag64thDown => _ResolvedGlyph(
        text: String.fromCharCode(0x1D171),
        fontFamily: fam,
        scale: 1.42,
        yRefSpaces: (2.977 + vShift) * 1.42,
        xBearingSpaces: -0.324,
        visualWidthSpaces: 1.12,
        flipVertically: token == flag64thDown,
      ),
      timeSigCommon => _ResolvedGlyph(
        text: String.fromCharCode(0x1D134),
        fontFamily: fam,
        scale: 1.65,
        yRefSpaces: (0.201 + vShift) * 1.65,
        xBearingSpaces: 0.22,
        visualWidthSpaces: 1.56,
      ),
      timeSigCutCommon => _ResolvedGlyph(
        text: String.fromCharCode(0x1D135),
        fontFamily: fam,
        scale: 1.45,
        yRefSpaces: (0.200 + vShift) * 1.45,
        xBearingSpaces: 0.19,
        visualWidthSpaces: 1.37,
      ),
      _ => _ResolvedGlyph(text: token, fontFamily: fam),
    };
  }

  /// Get a laid-out [TextPainter] for [codepoint]. Callers must `.dispose()` it.
  static TextPainter getGlyph(
    String codepoint,
    double size, {
    Color color = Colors.black,
    NotationStyle? style,
  }) {
    final resolved = _resolve(codepoint, style ?? currentStyle);
    return TextPainter(
      text: TextSpan(
        text: resolved.text,
        style: TextStyle(
          fontFamily: resolved.fontFamily,
          fontSize: size * resolved.scale,
          fontWeight: FontWeight.w400,
          color: color,
          package: packageName,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// Paints a calibrated music glyph at `fontSize = staffSpaceSize * 4 * scale`,
  /// aligning its canonical staff anchor line to [anchor], and disposes the
  /// temporary [TextPainter].
  static Size paintSmuflGlyph(
    Canvas canvas,
    String codepoint,
    double staffSpaceSize,
    Offset anchor, {
    Color color = Colors.black,
    double scale = 1.0,
    bool centerHorizontally = false,
    NotationStyle? style,
  }) {
    final activeStyle = style ?? currentStyle;
    final resolved = _resolve(codepoint, activeStyle);
    final unit = staffSpaceSize * scale;
    final tp = TextPainter(
      text: TextSpan(
        text: resolved.text,
        style: TextStyle(
          fontFamily: resolved.fontFamily,
          fontSize: unit * 4.0 * resolved.scale,
          fontWeight: FontWeight.w400,
          color: color,
          package: packageName,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final baseline = tp.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final visualWidth = resolved.visualWidthSpaces != null
        ? resolved.visualWidthSpaces! * unit
        : tp.width;
    final xBearingPx = resolved.xBearingSpaces * unit;
    final dx = centerHorizontally
        ? anchor.dx - xBearingPx - visualWidth / 2
        : anchor.dx - xBearingPx;
    final dy = anchor.dy + resolved.yRefSpaces * unit - baseline;

    if (resolved.flipVertically) {
      canvas.save();
      canvas.translate(0, anchor.dy);
      canvas.scale(1, -1);
      canvas.translate(0, -anchor.dy);
      tp.paint(canvas, Offset(dx, dy));
      canvas.restore();
    } else {
      tp.paint(canvas, Offset(dx, dy));
    }

    final measured = Size(visualWidth, tp.height);
    tp.dispose();
    return measured;
  }

  /// Measures a music glyph at `fontSize = staffSpaceSize * 4 * scale` with
  /// memoization and immediate [TextPainter] disposal.
  static Size measureSmuflGlyph(
    String codepoint,
    double staffSpaceSize, {
    double scale = 1.0,
    NotationStyle? style,
  }) {
    final activeStyle = style ?? currentStyle;
    final quantized = (staffSpaceSize * scale * 20).round();
    final key = (activeStyle, codepoint, quantized);
    final cached = _metricCache[key];
    if (cached != null) return cached;
    if (_metricCache.length > 768) _metricCache.clear();
    final resolved = _resolve(codepoint, activeStyle);
    final unit = staffSpaceSize * scale;
    final tp = TextPainter(
      text: TextSpan(
        text: resolved.text,
        style: TextStyle(
          fontFamily: resolved.fontFamily,
          fontSize: unit * 4.0 * resolved.scale,
          fontWeight: FontWeight.w400,
          package: packageName,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final visualWidth = resolved.visualWidthSpaces != null
        ? resolved.visualWidthSpaces! * unit
        : tp.width;
    final size = Size(visualWidth, tp.height);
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
