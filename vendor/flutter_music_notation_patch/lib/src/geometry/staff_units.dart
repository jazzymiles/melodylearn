// lib/src/geometry/staff_units.dart

/// All measurements in music notation are based on "staff spaces"
/// (the distance between two adjacent staff lines).
class StaffUnits {
  final double value;

  const StaffUnits(this.value);

  /// Convert to pixels given a staff space size in pixels
  double toPixels(double staffSpaceSize) => value * staffSpaceSize;

  /// Canonical SMuFL Bravura engraving measurements in staff spaces.

  // Notehead dimensions (Bravura noteheadBlack / noteheadHalf = 1.18, whole = 1.68)
  static const noteheadWidth = StaffUnits(1.18);
  static const wholeNoteheadWidth = StaffUnits(1.68);
  static const noteheadHeight = StaffUnits(1.0);

  // Stem dimensions & SMuFL Bravura stemUpSE / stemDownNW vertical tangent offset
  static const stemThickness = StaffUnits(0.105);
  static const stemLength = StaffUnits(3.4);
  static const stemAnchorOffset = StaffUnits(0.168);

  // Accidental dimensions
  static const accidentalWidth = StaffUnits(0.98);
  static const accidentalHeight = StaffUnits(2.6);

  // Spacing
  static const minimumNoteSpacing = StaffUnits(2.0);
  static const accidentalPadding = StaffUnits(0.32);
  static const ledgerLineExtension = StaffUnits(0.38);

  // Line thicknesses
  static const staffLineThickness = StaffUnits(0.10);
  static const ledgerLineThickness = StaffUnits(0.115);
  static const barlineThickness = StaffUnits(0.115);
  static const thickBarlineThickness = StaffUnits(0.42);
  static const beamThickness = StaffUnits(0.48);

  // Clef sizes
  static const trebleClefHeight = StaffUnits(7.0);
  static const bassClefHeight = StaffUnits(4.0);

  // Dots (for dotted notes)
  static const dotRadius = StaffUnits(0.19);
  static const dotSpacing = StaffUnits(0.65);

  // Flag dimensions
  static const flagWidth = StaffUnits(1.15);
  static const flagHeight = StaffUnits(2.0);

  StaffUnits operator +(StaffUnits other) => StaffUnits(value + other.value);
  StaffUnits operator -(StaffUnits other) => StaffUnits(value - other.value);
  StaffUnits operator *(double factor) => StaffUnits(value * factor);
  StaffUnits operator /(double divisor) => StaffUnits(value / divisor);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is StaffUnits && value == other.value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'StaffUnits($value)';
}
