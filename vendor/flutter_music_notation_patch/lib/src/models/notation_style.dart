/// Supported music notation font families and their individual variants/cuts.
enum MusicFontFamily {
  leland,
  bravura,
  petaluma,
  gonville,
  notoMusic,
  symbola;

  String get displayName => switch (this) {
    MusicFontFamily.leland => 'Leland',
    MusicFontFamily.bravura => 'Bravura',
    MusicFontFamily.petaluma => 'Petaluma',
    MusicFontFamily.gonville => 'Gonville',
    MusicFontFamily.notoMusic => 'Noto Music',
    MusicFontFamily.symbola => 'Symbola',
  };

  List<NotationStyle> get variants => switch (this) {
    MusicFontFamily.leland => const [
      NotationStyle.leland,
      NotationStyle.lelandText,
    ],
    MusicFontFamily.bravura => const [
      NotationStyle.bravura,
      NotationStyle.bravuraText,
    ],
    MusicFontFamily.petaluma => const [
      NotationStyle.petaluma,
      NotationStyle.petalumaText,
      NotationStyle.petalumaScript,
    ],
    MusicFontFamily.gonville => const [
      NotationStyle.gonville11,
      NotationStyle.gonville18,
      NotationStyle.gonville26,
      NotationStyle.gootville,
      NotationStyle.gootvilleText,
    ],
    MusicFontFamily.notoMusic => const [NotationStyle.notoMusic],
    MusicFontFamily.symbola => const [
      NotationStyle.symbola,
      NotationStyle.symbolaClassic,
    ],
  };

  NotationStyle get defaultVariant => switch (this) {
    MusicFontFamily.leland => NotationStyle.leland,
    MusicFontFamily.bravura => NotationStyle.bravura,
    MusicFontFamily.petaluma => NotationStyle.petaluma,
    MusicFontFamily.gonville => NotationStyle.gonville11,
    MusicFontFamily.notoMusic => NotationStyle.notoMusic,
    MusicFontFamily.symbola => NotationStyle.symbola,
  };

  bool get hasMultipleVariants => variants.length > 1;
}

/// Concrete music notation font variant (family + optical/text/script cut).
enum NotationStyle {
  bravura,
  bravuraText,
  petaluma,
  petalumaText,
  petalumaScript,
  leland,
  lelandText,
  gonville11,
  gonville18,
  gonville26,
  gootville,
  gootvilleText,
  notoMusic,
  symbola,
  symbolaClassic;

  MusicFontFamily get family => switch (this) {
    NotationStyle.bravura || NotationStyle.bravuraText =>
      MusicFontFamily.bravura,
    NotationStyle.petaluma ||
    NotationStyle.petalumaText ||
    NotationStyle.petalumaScript => MusicFontFamily.petaluma,
    NotationStyle.leland || NotationStyle.lelandText => MusicFontFamily.leland,
    NotationStyle.gonville11 ||
    NotationStyle.gonville18 ||
    NotationStyle.gonville26 ||
    NotationStyle.gootville ||
    NotationStyle.gootvilleText => MusicFontFamily.gonville,
    NotationStyle.notoMusic => MusicFontFamily.notoMusic,
    NotationStyle.symbola || NotationStyle.symbolaClassic =>
      MusicFontFamily.symbola,
  };

  /// Registered Flutter font family name inside `package:flutter_music_notation`.
  String get fontFamily => switch (this) {
    NotationStyle.bravura => 'Bravura',
    NotationStyle.bravuraText => 'BravuraText',
    NotationStyle.petaluma => 'Petaluma',
    NotationStyle.petalumaText => 'PetalumaText',
    NotationStyle.petalumaScript => 'Petaluma',
    NotationStyle.leland => 'Leland',
    NotationStyle.lelandText => 'LelandText',
    NotationStyle.gonville11 => 'Gonville11',
    NotationStyle.gonville18 => 'Gonville18',
    NotationStyle.gonville26 => 'Gonville26',
    NotationStyle.gootville => 'Gootville',
    NotationStyle.gootvilleText => 'GootvilleText',
    NotationStyle.notoMusic => 'NotoMusic',
    NotationStyle.symbola => 'Symbola',
    NotationStyle.symbolaClassic => 'SymbolaClassic',
  };

  /// Asset file path inside `packages/flutter_music_notation/`.
  String get assetPath => switch (this) {
    NotationStyle.bravura => 'assets/fonts/Bravura.otf',
    NotationStyle.bravuraText => 'assets/fonts/BravuraText.otf',
    NotationStyle.petaluma => 'assets/fonts/Petaluma.otf',
    NotationStyle.petalumaText => 'assets/fonts/PetalumaText.otf',
    NotationStyle.petalumaScript => 'assets/fonts/Petaluma.otf',
    NotationStyle.leland => 'assets/fonts/Leland.otf',
    NotationStyle.lelandText => 'assets/fonts/LelandText.otf',
    NotationStyle.gonville11 => 'assets/fonts/Gonville-11.otf',
    NotationStyle.gonville18 => 'assets/fonts/Gonville-18.otf',
    NotationStyle.gonville26 => 'assets/fonts/Gonville-26.otf',
    NotationStyle.gootville => 'assets/fonts/Gootville.otf',
    NotationStyle.gootvilleText => 'assets/fonts/GootvilleText.otf',
    NotationStyle.notoMusic => 'assets/fonts/NotoMusic-Regular.ttf',
    NotationStyle.symbola => 'assets/fonts/Symbola-13.otf',
    NotationStyle.symbolaClassic => 'assets/fonts/Symbola-11.ttf',
  };

  /// Optional companion script font for measure labels and fingerings.
  String? get labelFontFamily => switch (this) {
    NotationStyle.petalumaScript => 'PetalumaScript',
    _ => null,
  };

  /// Filled/half notehead width in staff spaces for stem and ledger alignment.
  double get noteheadWidthSpaces => switch (this) {
    NotationStyle.bravura => 1.18,
    NotationStyle.bravuraText => 1.09,
    NotationStyle.petaluma || NotationStyle.petalumaScript => 1.34,
    NotationStyle.petalumaText => 1.24,
    NotationStyle.leland => 1.30,
    NotationStyle.lelandText => 1.22,
    NotationStyle.gonville11 ||
    NotationStyle.gonville18 ||
    NotationStyle.gonville26 ||
    NotationStyle.gootville => 1.27,
    NotationStyle.gootvilleText => 1.16,
    NotationStyle.notoMusic => 1.19,
    NotationStyle.symbola || NotationStyle.symbolaClassic => 1.19,
  };

  /// Whole-notehead width in staff spaces.
  double get wholeNoteheadWidthSpaces => switch (this) {
    NotationStyle.bravura => 1.68,
    NotationStyle.bravuraText => 1.55,
    NotationStyle.petaluma || NotationStyle.petalumaScript => 1.52,
    NotationStyle.petalumaText => 1.40,
    NotationStyle.leland || NotationStyle.lelandText => 1.49,
    NotationStyle.gonville11 ||
    NotationStyle.gonville18 ||
    NotationStyle.gonville26 ||
    NotationStyle.gootville => 1.82,
    NotationStyle.gootvilleText => 1.67,
    NotationStyle.notoMusic => 1.66,
    NotationStyle.symbola || NotationStyle.symbolaClassic => 1.60,
  };
}
