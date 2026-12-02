import 'package:flutter/material.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart'
    show GlyphProvider, MusicFontFamily, NotationStyle;

enum ScoreViewMode { off, singleLine, sheet }

/// Display choices live for the lifetime of the studio, including open dialogs.
class StudioPreferences extends ChangeNotifier {
  StudioPreferences({NotationStyle initialNotationStyle = NotationStyle.leland})
    : _notationStyle = initialNotationStyle {
    _preferredVariantByFamily[_notationStyle.family] = _notationStyle;
  }

  ThemeMode _themeMode = ThemeMode.system;
  bool _focusMode = false;
  bool _keyboardVisible = true;
  bool _pianoRollVisible = false;
  ScoreViewMode _scoreViewMode = ScoreViewMode.singleLine;
  NotationStyle _notationStyle;
  final Map<MusicFontFamily, NotationStyle> _preferredVariantByFamily = {};

  ThemeMode get themeMode => _themeMode;
  bool get focusMode => _focusMode;
  bool get keyboardVisible => _keyboardVisible;
  bool get pianoRollVisible => _pianoRollVisible;
  ScoreViewMode get scoreViewMode => _scoreViewMode;
  NotationStyle get notationStyle => _notationStyle;
  MusicFontFamily get musicFontFamily => _notationStyle.family;
  bool get singleLineScore => _scoreViewMode == ScoreViewMode.singleLine;
  bool get sheetView => _scoreViewMode == ScoreViewMode.sheet;
  bool get scoreVisible => _scoreViewMode != ScoreViewMode.off;

  void setThemeMode(ThemeMode value) {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
  }

  void setFocusMode(bool value) {
    if (_focusMode == value) return;
    _focusMode = value;
    notifyListeners();
  }

  void setKeyboardVisible(bool value) {
    if (_keyboardVisible == value) return;
    _keyboardVisible = value;
    notifyListeners();
  }

  void setNotationStyle(NotationStyle value) {
    _preferredVariantByFamily[value.family] = value;
    if (_notationStyle == value) return;
    _notationStyle = value;
    GlyphProvider.setNotationStyle(value);
    notifyListeners();
  }

  void setMusicFontFamily(MusicFontFamily family) {
    final target = _preferredVariantByFamily[family] ?? family.defaultVariant;
    setNotationStyle(target);
  }

  void setPianoRollVisible(bool value) {
    var nextScore = _scoreViewMode;
    // Two-line score and Piano Roll are mutually exclusive; enabling Piano Roll
    // while Two-line score is active switches Two-line off so Roll fills space.
    if (value && nextScore == ScoreViewMode.sheet) {
      nextScore = ScoreViewMode.off;
    }
    if (_pianoRollVisible == value && _scoreViewMode == nextScore) return;
    _pianoRollVisible = value;
    _scoreViewMode = nextScore;
    notifyListeners();
  }

  void togglePianoRoll() => setPianoRollVisible(!_pianoRollVisible);

  void toggleSingleLineScore() {
    if (_scoreViewMode == ScoreViewMode.singleLine) {
      setScoreViewMode(ScoreViewMode.off);
    } else {
      setScoreViewMode(ScoreViewMode.singleLine);
    }
  }

  void toggleTwoLineScore() {
    if (_scoreViewMode == ScoreViewMode.sheet) {
      setScoreViewMode(ScoreViewMode.off);
    } else {
      setScoreViewMode(ScoreViewMode.sheet);
    }
  }

  void setScoreViewMode(ScoreViewMode value) {
    var nextRoll = _pianoRollVisible;
    // Enabling Two-line score hides Piano Roll automatically.
    if (value == ScoreViewMode.sheet) {
      nextRoll = false;
    }
    if (_scoreViewMode == value && _pianoRollVisible == nextRoll) return;
    _scoreViewMode = value;
    _pianoRollVisible = nextRoll;
    notifyListeners();
  }

  void setSheetView(bool value) {
    if (value) {
      setScoreViewMode(ScoreViewMode.sheet);
    } else if (_scoreViewMode == ScoreViewMode.sheet) {
      setScoreViewMode(ScoreViewMode.singleLine);
    }
  }

  void restore({
    required ThemeMode themeMode,
    required bool focusMode,
    required bool keyboardVisible,
    bool pianoRollVisible = false,
    bool sheetView = false,
    ScoreViewMode? scoreViewMode,
    NotationStyle? notationStyle,
  }) {
    final resolvedMode =
        scoreViewMode ??
        (sheetView ? ScoreViewMode.sheet : ScoreViewMode.singleLine);
    final resolvedRoll =
        resolvedMode == ScoreViewMode.sheet ? false : pianoRollVisible;
    final resolvedFont = notationStyle ?? _notationStyle;
    _preferredVariantByFamily[resolvedFont.family] = resolvedFont;
    GlyphProvider.setNotationStyle(resolvedFont);
    final changed =
        _themeMode != themeMode ||
        _focusMode != focusMode ||
        _keyboardVisible != keyboardVisible ||
        _pianoRollVisible != resolvedRoll ||
        _scoreViewMode != resolvedMode ||
        _notationStyle != resolvedFont;
    _themeMode = themeMode;
    _focusMode = focusMode;
    _keyboardVisible = keyboardVisible;
    _pianoRollVisible = resolvedRoll;
    _scoreViewMode = resolvedMode;
    _notationStyle = resolvedFont;
    if (changed) notifyListeners();
  }
}

class StudioScope extends InheritedNotifier<StudioPreferences> {
  const StudioScope({
    super.key,
    required StudioPreferences preferences,
    required super.child,
  }) : super(notifier: preferences);

  static StudioPreferences of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<StudioScope>();
    assert(scope != null, 'StudioScope must wrap the studio.');
    return scope!.notifier!;
  }

  static StudioPreferences? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StudioScope>()?.notifier;
}
