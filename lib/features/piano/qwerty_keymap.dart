import 'package:flutter/services.dart';

class QwertyKeyBinding {
  const QwertyKeyBinding({
    required this.physical,
    required this.logical,
    required this.semitoneOffset,
    required this.label,
  });

  final PhysicalKeyboardKey physical;
  final LogicalKeyboardKey logical;
  final int semitoneOffset;
  final String label;
}

/// Standard DAW / GarageBand musical typing layout spanning C to E (+1 octave).
/// Matching by [PhysicalKeyboardKey] first ensures identical physical key
/// positions on English QWERTY, Russian ЙЦУКЕН, German QWERTZ, and AZERTY.
const qwertyPianoBindings = <QwertyKeyBinding>[
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyA,
    logical: LogicalKeyboardKey.keyA,
    semitoneOffset: 0,
    label: 'A',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyW,
    logical: LogicalKeyboardKey.keyW,
    semitoneOffset: 1,
    label: 'W',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyS,
    logical: LogicalKeyboardKey.keyS,
    semitoneOffset: 2,
    label: 'S',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyE,
    logical: LogicalKeyboardKey.keyE,
    semitoneOffset: 3,
    label: 'E',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyD,
    logical: LogicalKeyboardKey.keyD,
    semitoneOffset: 4,
    label: 'D',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyF,
    logical: LogicalKeyboardKey.keyF,
    semitoneOffset: 5,
    label: 'F',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyT,
    logical: LogicalKeyboardKey.keyT,
    semitoneOffset: 6,
    label: 'T',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyG,
    logical: LogicalKeyboardKey.keyG,
    semitoneOffset: 7,
    label: 'G',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyY,
    logical: LogicalKeyboardKey.keyY,
    semitoneOffset: 8,
    label: 'Y',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyH,
    logical: LogicalKeyboardKey.keyH,
    semitoneOffset: 9,
    label: 'H',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyU,
    logical: LogicalKeyboardKey.keyU,
    semitoneOffset: 10,
    label: 'U',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyJ,
    logical: LogicalKeyboardKey.keyJ,
    semitoneOffset: 11,
    label: 'J',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyK,
    logical: LogicalKeyboardKey.keyK,
    semitoneOffset: 12,
    label: 'K',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyO,
    logical: LogicalKeyboardKey.keyO,
    semitoneOffset: 13,
    label: 'O',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyL,
    logical: LogicalKeyboardKey.keyL,
    semitoneOffset: 14,
    label: 'L',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.keyP,
    logical: LogicalKeyboardKey.keyP,
    semitoneOffset: 15,
    label: 'P',
  ),
  QwertyKeyBinding(
    physical: PhysicalKeyboardKey.semicolon,
    logical: LogicalKeyboardKey.semicolon,
    semitoneOffset: 16,
    label: ';',
  ),
];

int? qwertyMidiForKeyEvent(KeyEvent event, int octave) {
  for (final binding in qwertyPianoBindings) {
    if (event.physicalKey == binding.physical ||
        event.logicalKey == binding.logical) {
      final midi = (octave + 1) * 12 + binding.semitoneOffset;
      return (midi >= 21 && midi <= 108) ? midi : null;
    }
  }
  return null;
}

int? qwertyOctaveDeltaForKeyEvent(KeyEvent event) {
  if (event.physicalKey == PhysicalKeyboardKey.keyZ ||
      event.logicalKey == LogicalKeyboardKey.keyZ) {
    return -1;
  }
  if (event.physicalKey == PhysicalKeyboardKey.keyX ||
      event.logicalKey == LogicalKeyboardKey.keyX) {
    return 1;
  }
  return null;
}

Map<int, String> qwertyLabelsForOctave(int octave) {
  final base = (octave + 1) * 12;
  return {
    for (final binding in qwertyPianoBindings)
      if (base + binding.semitoneOffset >= 21 &&
          base + binding.semitoneOffset <= 108)
        base + binding.semitoneOffset: binding.label,
  };
}
