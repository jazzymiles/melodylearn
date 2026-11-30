import 'dart:math';
import '../../app/l10n.dart';

enum TrainerNoteLetter { c, d, e, f, g, a, b }

extension TrainerNoteLetterX on TrainerNoteLetter {
  int get baseSemitone => switch (this) {
    TrainerNoteLetter.c => 0,
    TrainerNoteLetter.d => 2,
    TrainerNoteLetter.e => 4,
    TrainerNoteLetter.f => 5,
    TrainerNoteLetter.g => 7,
    TrainerNoteLetter.a => 9,
    TrainerNoteLetter.b => 11,
  };
}

enum TrainerClef { treble, bass, alto, tenor }

extension TrainerClefX on TrainerClef {
  String get localizedLabel => switch (this) {
    TrainerClef.treble => L10n.clefTreble,
    TrainerClef.bass => L10n.clefBass,
    TrainerClef.alto => L10n.clefAlto,
    TrainerClef.tenor => L10n.clefTenor,
  };

  bool get isLowerRegister =>
      this == TrainerClef.bass || this == TrainerClef.tenor;

  int get bottomLineDiatonic => switch (this) {
    TrainerClef.treble => 30,
    TrainerClef.bass => 18,
    TrainerClef.alto => 24,
    TrainerClef.tenor => 22,
  };

  List<int> get sharpPositions => switch (this) {
    TrainerClef.treble => const [8, 5, 9, 6, 3, 7, 4],
    TrainerClef.bass => const [6, 3, 7, 4, 1, 5, 2],
    TrainerClef.alto => const [7, 4, 8, 5, 2, 6, 3],
    TrainerClef.tenor => const [2, 6, 3, 7, 4, 8, 5],
  };

  List<int> get flatPositions => switch (this) {
    TrainerClef.treble => const [4, 7, 3, 6, 2, 5, 1],
    TrainerClef.bass => const [2, 5, 1, 4, 0, 3, -1],
    TrainerClef.alto => const [3, 6, 2, 5, 1, 4, 0],
    TrainerClef.tenor => const [5, 8, 4, 7, 3, 6, 2],
  };

  int get glyphAnchorPosition => switch (this) {
    TrainerClef.treble => 2,
    TrainerClef.bass => 6,
    TrainerClef.alto => 4,
    TrainerClef.tenor => 6,
  };
}

enum TrainerNotation { russian, english, german, solfege, numeric }

extension TrainerNotationX on TrainerNotation {
  String get localizedLabel => switch (this) {
    TrainerNotation.russian => L10n.notationRussian,
    TrainerNotation.english => L10n.notationEnglish,
    TrainerNotation.german => L10n.notationGerman,
    TrainerNotation.solfege => L10n.notationSolfege,
    TrainerNotation.numeric => L10n.notationNumeric,
  };

  String get shortBadge => switch (this) {
    TrainerNotation.russian => 'До Ре Ми',
    TrainerNotation.english => 'C D E',
    TrainerNotation.german => 'C D H',
    TrainerNotation.solfege => 'Do Re Mi',
    TrainerNotation.numeric => '1 2 3',
  };

  String labelForLetter(TrainerNoteLetter letter, {int accidental = 0}) {
    final base = switch (this) {
      TrainerNotation.english => const {
        TrainerNoteLetter.c: 'C',
        TrainerNoteLetter.d: 'D',
        TrainerNoteLetter.e: 'E',
        TrainerNoteLetter.f: 'F',
        TrainerNoteLetter.g: 'G',
        TrainerNoteLetter.a: 'A',
        TrainerNoteLetter.b: 'B',
      }[letter]!,
      TrainerNotation.german => _germanName(letter, accidental),
      TrainerNotation.solfege => const {
        TrainerNoteLetter.c: 'Do',
        TrainerNoteLetter.d: 'Re',
        TrainerNoteLetter.e: 'Mi',
        TrainerNoteLetter.f: 'Fa',
        TrainerNoteLetter.g: 'Sol',
        TrainerNoteLetter.a: 'La',
        TrainerNoteLetter.b: 'Si',
      }[letter]!,
      TrainerNotation.russian => const {
        TrainerNoteLetter.c: 'До',
        TrainerNoteLetter.d: 'Ре',
        TrainerNoteLetter.e: 'Ми',
        TrainerNoteLetter.f: 'Фа',
        TrainerNoteLetter.g: 'Соль',
        TrainerNoteLetter.a: 'Ля',
        TrainerNoteLetter.b: 'Си',
      }[letter]!,
      TrainerNotation.numeric => const {
        TrainerNoteLetter.c: '1',
        TrainerNoteLetter.d: '2',
        TrainerNoteLetter.e: '3',
        TrainerNoteLetter.f: '4',
        TrainerNoteLetter.g: '5',
        TrainerNoteLetter.a: '6',
        TrainerNoteLetter.b: '7',
      }[letter]!,
    };

    if (this == TrainerNotation.german) return base;
    return '$base${trainerAccidentalSymbol(accidental)}';
  }
}

String _germanName(TrainerNoteLetter letter, int accidental) {
  if (letter == TrainerNoteLetter.b && accidental == -1) return 'B';
  final base = switch (letter) {
    TrainerNoteLetter.c => 'C',
    TrainerNoteLetter.d => 'D',
    TrainerNoteLetter.e => 'E',
    TrainerNoteLetter.f => 'F',
    TrainerNoteLetter.g => 'G',
    TrainerNoteLetter.a => 'A',
    TrainerNoteLetter.b => 'H',
  };
  if (accidental == 1) return '${base}is';
  if (accidental == -1) {
    return switch (letter) {
      TrainerNoteLetter.e => 'Es',
      TrainerNoteLetter.a => 'As',
      _ => '${base}es',
    };
  }
  return base;
}

enum TrainerPreset { firstNotes, treble, bass, grandStaff }

enum TrainerExerciseMode { singleNotes, intervals, chords }

enum TrainerValidationMode { anyOctave, exact, calibratedRange }

enum TrainerCalibrationStep { idle, waitingForLowest, waitingForHighest }

enum TrainerKeyLabelMode { cOnly, all, none }

class TrainerPitch {
  const TrainerPitch({
    required this.letter,
    required this.octave,
    this.accidental = 0,
  });

  final TrainerNoteLetter letter;
  final int octave;
  final int accidental;

  int get naturalMidiNumber => (octave + 1) * 12 + letter.baseSemitone;
  int get midiNumber => naturalMidiNumber + accidental;
  int get diatonicIndex => (octave * 7) + letter.index;
  int get pitchClass => (midiNumber % 12 + 12) % 12;

  String displayName(TrainerNotation notation) =>
      '${notation.labelForLetter(letter, accidental: accidental)}$octave';

  @override
  bool operator ==(Object other) =>
      other is TrainerPitch &&
      other.letter == letter &&
      other.octave == octave &&
      other.accidental == accidental;

  @override
  int get hashCode => Object.hash(letter, octave, accidental);
}

class TrainerVoicedNote {
  const TrainerVoicedNote({
    required this.pitch,
    required this.staffPosition,
    required this.clef,
  });

  final TrainerPitch pitch;
  final int staffPosition;
  final TrainerClef clef;

  @override
  bool operator ==(Object other) =>
      other is TrainerVoicedNote &&
      other.pitch == pitch &&
      other.staffPosition == staffPosition &&
      other.clef == clef;

  @override
  int get hashCode => Object.hash(pitch, staffPosition, clef);
}

class TrainerQuizNote {
  const TrainerQuizNote({
    required this.pitch,
    required this.staffPosition,
    required this.clef,
    required this.keySignature,
    this.extraNotes = const [],
  });

  final TrainerPitch pitch;
  final int staffPosition;
  final TrainerClef clef;
  final int keySignature;
  final List<TrainerVoicedNote> extraNotes;

  bool get isPolyphonic => extraNotes.isNotEmpty;

  List<TrainerVoicedNote> get allNotes => [
    TrainerVoicedNote(pitch: pitch, staffPosition: staffPosition, clef: clef),
    ...extraNotes,
  ];

  String displaySummary(TrainerNotation notation) =>
      allNotes.map((n) => n.pitch.displayName(notation)).join(' + ');

  @override
  bool operator ==(Object other) =>
      other is TrainerQuizNote &&
      other.pitch == pitch &&
      other.staffPosition == staffPosition &&
      other.clef == clef &&
      other.keySignature == keySignature &&
      _sameExtra(extraNotes, other.extraNotes);

  static bool _sameExtra(
    List<TrainerVoicedNote> a,
    List<TrainerVoicedNote> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    pitch,
    staffPosition,
    clef,
    keySignature,
    Object.hashAll(extraNotes),
  );
}

class TrainerSettings {
  TrainerSettings({
    TrainerClef clef = TrainerClef.treble,
    int keySignature = 0,
    Iterable<TrainerClef>? clefs,
    Iterable<int>? keySignatures,
    required this.notation,
    required this.lowerStaffRange,
    required this.upperStaffRange,
    required this.advanceDelayMs,
    this.autoAdvance = true,
    this.grandStaff = false,
    this.exerciseMode = TrainerExerciseMode.singleNotes,
    this.adaptivePractice = true,
    TrainerPreset? preset,
  }) : clefs = _uniqueSelection(
         grandStaff
             ? const [TrainerClef.treble, TrainerClef.bass]
             : (clefs ?? [clef]),
       ),
       keySignatures = _uniqueSelection(keySignatures ?? [keySignature]),
       _preset = preset;

  static List<T> _uniqueSelection<T>(Iterable<T> values) {
    final unique = values.toSet();
    if (unique.isEmpty) throw ArgumentError('At least one option required.');
    return List<T>.unmodifiable(unique);
  }

  static const lowerStaffRangeOptions = [-3, -2, -1, 0];
  static const upperStaffRangeOptions = [0, 1, 2, 3];

  final List<TrainerClef> clefs;
  final List<int> keySignatures;
  TrainerClef get clef => clefs.first;
  int get keySignature => keySignatures.first;
  final TrainerNotation notation;
  final int lowerStaffRange;
  final int upperStaffRange;
  final int advanceDelayMs;
  final bool autoAdvance;
  final bool grandStaff;
  final TrainerExerciseMode exerciseMode;
  final bool adaptivePractice;
  final TrainerPreset? _preset;

  TrainerPreset? get preset {
    final selected = _preset;
    if (selected == null) return null;
    if (exerciseMode != TrainerExerciseMode.singleNotes) return null;
    if (selected == TrainerPreset.grandStaff) {
      return grandStaff &&
              keySignatures.length == 1 &&
              keySignature == 0 &&
              lowerStaffRange == 0 &&
              upperStaffRange == 0
          ? TrainerPreset.grandStaff
          : null;
    }
    if (grandStaff) return null;
    final expectedClef = selected == TrainerPreset.bass
        ? TrainerClef.bass
        : TrainerClef.treble;
    return clefs.length == 1 &&
            clef == expectedClef &&
            keySignatures.length == 1 &&
            keySignature == 0 &&
            lowerStaffRange == 0 &&
            upperStaffRange == 0
        ? selected
        : null;
  }

  int get minStaffPosition => lowerStaffRange * 2;
  int get maxStaffPosition =>
      preset == TrainerPreset.firstNotes ? 4 : 8 + (upperStaffRange * 2);

  factory TrainerSettings.initial({TrainerNotation? notation}) =>
      TrainerSettings(
        clef: TrainerClef.treble,
        keySignature: 0,
        notation: notation ?? TrainerNotation.russian,
        lowerStaffRange: 0,
        upperStaffRange: 0,
        advanceDelayMs: 650,
        preset: TrainerPreset.treble,
      );

  TrainerSettings withPreset(TrainerPreset target) => TrainerSettings(
    clefs: target == TrainerPreset.grandStaff
        ? const [TrainerClef.treble, TrainerClef.bass]
        : [
            target == TrainerPreset.bass
                ? TrainerClef.bass
                : TrainerClef.treble,
          ],
    grandStaff: target == TrainerPreset.grandStaff,
    exerciseMode: TrainerExerciseMode.singleNotes,
    adaptivePractice: adaptivePractice,
    keySignature: 0,
    notation: notation,
    lowerStaffRange: 0,
    upperStaffRange: 0,
    advanceDelayMs: advanceDelayMs,
    autoAdvance: autoAdvance,
    preset: target,
  );

  TrainerSettings copyWith({
    TrainerClef? clef,
    int? keySignature,
    Iterable<TrainerClef>? clefs,
    Iterable<int>? keySignatures,
    TrainerNotation? notation,
    int? lowerStaffRange,
    int? upperStaffRange,
    int? advanceDelayMs,
    bool? autoAdvance,
    bool? grandStaff,
    TrainerExerciseMode? exerciseMode,
    bool? adaptivePractice,
  }) {
    final nextGrand = grandStaff ?? this.grandStaff;
    final customExercise =
        clef != null ||
        clefs != null ||
        grandStaff != null ||
        exerciseMode != null ||
        keySignature != null ||
        keySignatures != null ||
        lowerStaffRange != null ||
        upperStaffRange != null;
    return TrainerSettings(
      clefs: nextGrand
          ? const [TrainerClef.treble, TrainerClef.bass]
          : (clefs ?? (clef == null ? this.clefs : [clef])),
      keySignatures:
          keySignatures ??
          (keySignature == null ? this.keySignatures : [keySignature]),
      notation: notation ?? this.notation,
      lowerStaffRange: lowerStaffRange ?? this.lowerStaffRange,
      upperStaffRange: upperStaffRange ?? this.upperStaffRange,
      advanceDelayMs: advanceDelayMs ?? this.advanceDelayMs,
      autoAdvance: autoAdvance ?? this.autoAdvance,
      grandStaff: nextGrand,
      exerciseMode: exerciseMode ?? this.exerciseMode,
      adaptivePractice: adaptivePractice ?? this.adaptivePractice,
      preset: customExercise ? null : preset,
    );
  }
}

const List<TrainerNoteLetter> _sharpOrder = [
  TrainerNoteLetter.f,
  TrainerNoteLetter.c,
  TrainerNoteLetter.g,
  TrainerNoteLetter.d,
  TrainerNoteLetter.a,
  TrainerNoteLetter.e,
  TrainerNoteLetter.b,
];

const List<TrainerNoteLetter> _flatOrder = [
  TrainerNoteLetter.b,
  TrainerNoteLetter.e,
  TrainerNoteLetter.a,
  TrainerNoteLetter.d,
  TrainerNoteLetter.g,
  TrainerNoteLetter.c,
  TrainerNoteLetter.f,
];

int accidentalForLetterInKey(int keySignature, TrainerNoteLetter letter) {
  if (keySignature > 0) {
    return _sharpOrder.take(keySignature).contains(letter) ? 1 : 0;
  }
  if (keySignature < 0) {
    return _flatOrder.take(keySignature.abs()).contains(letter) ? -1 : 0;
  }
  return 0;
}

String trainerAccidentalSymbol(int accidental) => switch (accidental) {
  1 => '♯',
  -1 => '♭',
  _ => '',
};

String? writtenAccidentalInKey(TrainerPitch pitch, int keySignature) {
  if (pitch.accidental == accidentalForLetterInKey(keySignature, pitch.letter)) {
    return null;
  }
  return pitch.accidental == 0 ? '♮' : trainerAccidentalSymbol(pitch.accidental);
}

Set<int> scalePitchClassesForKey(int keySignature) {
  return {
    for (final letter in TrainerNoteLetter.values)
      TrainerPitch(
        letter: letter,
        octave: 4,
        accidental: accidentalForLetterInKey(keySignature, letter),
      ).pitchClass,
  };
}

TrainerNoteLetter diatonicLetterFromIndex(int diatonicIndex) =>
    TrainerNoteLetter.values[diatonicIndex % 7];

TrainerPitch pitchFromDiatonicIndex(int diatonicIndex, {int accidental = 0}) {
  final letter = diatonicLetterFromIndex(diatonicIndex);
  final octave = (diatonicIndex - letter.index) ~/ 7;
  return TrainerPitch(letter: letter, octave: octave, accidental: accidental);
}

TrainerPitch pitchForStaffPosition(
  TrainerClef clef,
  int keySignature,
  int staffPosition,
) {
  final diatonic = clef.bottomLineDiatonic + staffPosition;
  return pitchFromDiatonicIndex(
    diatonic,
    accidental: accidentalForLetterInKey(
      keySignature,
      diatonicLetterFromIndex(diatonic),
    ),
  );
}

int staffPositionForTrainerPitch(TrainerPitch pitch, TrainerClef clef) =>
    pitch.diatonicIndex - clef.bottomLineDiatonic;

TrainerPitch? trainerPitchFromMidi(int midiNote) {
  if (midiNote < 0 || midiNote > 127) return null;
  final octave = (midiNote ~/ 12) - 1;
  final pitchClass = midiNote % 12;
  for (final accidental in [0, 1]) {
    for (final letter in TrainerNoteLetter.values) {
      if (letter.baseSemitone + accidental == pitchClass) {
        return TrainerPitch(
          letter: letter,
          octave: octave,
          accidental: accidental,
        );
      }
    }
  }
  return null;
}

TrainerPitch? trainerPitchFromMidiInKey(int midiNote, int keySignature) {
  final natural = trainerPitchFromMidi(midiNote);
  if (natural == null) return null;
  for (var octave = natural.octave - 1; octave <= natural.octave + 1; octave++) {
    for (final letter in TrainerNoteLetter.values) {
      final pitch = TrainerPitch(
        letter: letter,
        octave: octave,
        accidental: accidentalForLetterInKey(keySignature, letter),
      );
      if (pitch.midiNumber == midiNote) return pitch;
    }
  }
  if (keySignature < 0 && natural.accidental != 0) {
    final nextNatural = trainerPitchFromMidi(midiNote + 1)!;
    return TrainerPitch(
      letter: nextNatural.letter,
      octave: nextNatural.octave,
      accidental: -1,
    );
  }
  return natural;
}

TrainerPitch? trainerPitchNearTarget(
  int midiNote,
  TrainerPitch target, {
  int keySignature = 0,
}) {
  final pitchClass = (midiNote % 12 + 12) % 12;
  if (pitchClass == target.pitchClass) return target;
  final octaveBase = target.midiNumber - target.pitchClass;
  final candidates = [
    octaveBase + pitchClass - 12,
    octaveBase + pitchClass,
    octaveBase + pitchClass + 12,
  ]..sort(
      (a, b) =>
          (a - target.midiNumber).abs().compareTo((b - target.midiNumber).abs()),
    );
  return trainerPitchFromMidiInKey(candidates.first, keySignature);
}

TrainerQuizNote? generateTrainerQuizNote(
  TrainerSettings settings,
  Random random, {
  int? minMidiNote,
  int? maxMidiNote,
  TrainerQuizNote? previous,
  Map<(TrainerClef, int), double>? adaptiveWeights,
}) {
  final lowMidi = max(21, minMidiNote ?? 21);
  final highMidi = min(108, maxMidiNote ?? 108);
  if (lowMidi > highMidi) return null;

  final minPos = settings.minStaffPosition;
  final maxPos = settings.maxStaffPosition;
  final activeClefs = settings.grandStaff
      ? const [TrainerClef.treble, TrainerClef.bass]
      : settings.clefs;
  final candidates = <TrainerQuizNote>[];

  bool inMidiBounds(TrainerPitch p) =>
      p.midiNumber >= lowMidi && p.midiNumber <= highMidi;

  switch (settings.exerciseMode) {
    case TrainerExerciseMode.singleNotes:
      for (final clef in activeClefs) {
        for (final key in settings.keySignatures) {
          for (var pos = minPos; pos <= maxPos; pos++) {
            final pitch = pitchForStaffPosition(clef, key, pos);
            if (inMidiBounds(pitch)) {
              candidates.add(
                TrainerQuizNote(
                  pitch: pitch,
                  staffPosition: pos,
                  clef: clef,
                  keySignature: key,
                ),
              );
            }
          }
        }
      }
    case TrainerExerciseMode.intervals:
      const steps = [1, 2, 3, 4, 5, 7];
      for (final key in settings.keySignatures) {
        for (final clef in activeClefs) {
          for (var pos = minPos; pos <= maxPos; pos++) {
            final lower = pitchForStaffPosition(clef, key, pos);
            if (!inMidiBounds(lower)) continue;
            for (final step in steps) {
              final upperPos = pos + step;
              if (upperPos > maxPos) continue;
              final upper = pitchForStaffPosition(clef, key, upperPos);
              if (!inMidiBounds(upper) || upper.midiNumber <= lower.midiNumber) {
                continue;
              }
              candidates.add(
                TrainerQuizNote(
                  pitch: lower,
                  staffPosition: pos,
                  clef: clef,
                  keySignature: key,
                  extraNotes: [
                    TrainerVoicedNote(
                      pitch: upper,
                      staffPosition: upperPos,
                      clef: clef,
                    ),
                  ],
                ),
              );
            }
          }
        }
        // Two-staff intervals in Grand Staff mode!
        if (settings.grandStaff) {
          for (var bassPos = max(0, minPos); bassPos <= min(8, maxPos); bassPos += 2) {
            final bassPitch = pitchForStaffPosition(TrainerClef.bass, key, bassPos);
            if (!inMidiBounds(bassPitch)) continue;
            for (var trebPos = max(0, minPos); trebPos <= min(8, maxPos); trebPos += 2) {
              final trebPitch = pitchForStaffPosition(
                TrainerClef.treble,
                key,
                trebPos,
              );
              if (!inMidiBounds(trebPitch) ||
                  trebPitch.midiNumber <= bassPitch.midiNumber) {
                continue;
              }
              candidates.add(
                TrainerQuizNote(
                  pitch: bassPitch,
                  staffPosition: bassPos,
                  clef: TrainerClef.bass,
                  keySignature: key,
                  extraNotes: [
                    TrainerVoicedNote(
                      pitch: trebPitch,
                      staffPosition: trebPos,
                      clef: TrainerClef.treble,
                    ),
                  ],
                ),
              );
            }
          }
        }
      }
    case TrainerExerciseMode.chords:
      const triadShapes = [
        (2, 4), // root triad (1-3-5)
        (2, 5), // first inversion (6)
        (3, 5), // second inversion (6/4)
      ];
      for (final key in settings.keySignatures) {
        for (final clef in activeClefs) {
          for (var pos = minPos; pos <= maxPos; pos++) {
            final n1 = pitchForStaffPosition(clef, key, pos);
            if (!inMidiBounds(n1)) continue;
            for (final (s2, s3) in triadShapes) {
              final p2 = pos + s2;
              final p3 = pos + s3;
              if (p3 > maxPos) continue;
              final n2 = pitchForStaffPosition(clef, key, p2);
              final n3 = pitchForStaffPosition(clef, key, p3);
              if (!inMidiBounds(n2) || !inMidiBounds(n3)) continue;
              if (n1.midiNumber >= n2.midiNumber ||
                  n2.midiNumber >= n3.midiNumber) {
                continue;
              }
              candidates.add(
                TrainerQuizNote(
                  pitch: n1,
                  staffPosition: pos,
                  clef: clef,
                  keySignature: key,
                  extraNotes: [
                    TrainerVoicedNote(pitch: n2, staffPosition: p2, clef: clef),
                    TrainerVoicedNote(pitch: n3, staffPosition: p3, clef: clef),
                  ],
                ),
              );
            }
          }
        }
      }
  }

  if (candidates.isEmpty) return null;
  final pool = (previous != null && candidates.length > 1)
      ? candidates.where((n) => n != previous).toList()
      : candidates;
  final activePool = pool.isNotEmpty ? pool : candidates;

  if (!settings.adaptivePractice ||
      adaptiveWeights == null ||
      adaptiveWeights.isEmpty) {
    return activePool[random.nextInt(activePool.length)];
  }

  var totalWeight = 0.0;
  final weights = <double>[];
  for (final cand in activePool) {
    var w = 1.0;
    for (final v in cand.allNotes) {
      w = max(w, adaptiveWeights[(v.clef, v.staffPosition)] ?? 1.0);
    }
    weights.add(w);
    totalWeight += w;
  }
  var roll = random.nextDouble() * totalWeight;
  for (var i = 0; i < activePool.length; i++) {
    roll -= weights[i];
    if (roll <= 0) return activePool[i];
  }
  return activePool.last;
}

class TrainerKeySignatureDef {
  const TrainerKeySignatureDef({
    required this.accidentals,
    required this.majorTonic,
    required this.minorTonic,
  });

  final int accidentals;
  final String majorTonic;
  final String minorTonic;

  String get signBadge => accidentals == 0
      ? '0'
      : '${accidentals.abs()}${accidentals > 0 ? '♯' : '♭'}';
}

const trainerKeySignatures = <TrainerKeySignatureDef>[
  TrainerKeySignatureDef(accidentals: -7, majorTonic: 'C♭', minorTonic: 'A♭'),
  TrainerKeySignatureDef(accidentals: -6, majorTonic: 'G♭', minorTonic: 'E♭'),
  TrainerKeySignatureDef(accidentals: -5, majorTonic: 'D♭', minorTonic: 'B♭'),
  TrainerKeySignatureDef(accidentals: -4, majorTonic: 'A♭', minorTonic: 'F'),
  TrainerKeySignatureDef(accidentals: -3, majorTonic: 'E♭', minorTonic: 'C'),
  TrainerKeySignatureDef(accidentals: -2, majorTonic: 'B♭', minorTonic: 'G'),
  TrainerKeySignatureDef(accidentals: -1, majorTonic: 'F', minorTonic: 'D'),
  TrainerKeySignatureDef(accidentals: 0, majorTonic: 'C', minorTonic: 'A'),
  TrainerKeySignatureDef(accidentals: 1, majorTonic: 'G', minorTonic: 'E'),
  TrainerKeySignatureDef(accidentals: 2, majorTonic: 'D', minorTonic: 'B'),
  TrainerKeySignatureDef(accidentals: 3, majorTonic: 'A', minorTonic: 'F♯'),
  TrainerKeySignatureDef(accidentals: 4, majorTonic: 'E', minorTonic: 'C♯'),
  TrainerKeySignatureDef(accidentals: 5, majorTonic: 'B', minorTonic: 'G♯'),
  TrainerKeySignatureDef(accidentals: 6, majorTonic: 'F♯', minorTonic: 'D♯'),
  TrainerKeySignatureDef(accidentals: 7, majorTonic: 'C♯', minorTonic: 'A♯'),
];

TrainerKeySignatureDef trainerKeySignatureOf(int fifths) =>
    trainerKeySignatures.firstWhere(
      (item) => item.accidentals == fifths,
      orElse: () => trainerKeySignatures[7],
    );

String localizedTrainerTonic(String tonic, String languageCode) {
  if (languageCode == 'de') {
    const german = {
      'C♭': 'Ces',
      'G♭': 'Ges',
      'D♭': 'Des',
      'A♭': 'As',
      'E♭': 'Es',
      'B♭': 'B',
      'B': 'H',
      'F♯': 'Fis',
      'C♯': 'Cis',
      'G♯': 'Gis',
      'D♯': 'Dis',
      'A♯': 'Ais',
    };
    return german[tonic] ?? tonic;
  }
  final names = switch (languageCode) {
    'ru' => const ['До', 'Ре', 'Ми', 'Фа', 'Соль', 'Ля', 'Си'],
    'fr' => const ['Do', 'Ré', 'Mi', 'Fa', 'Sol', 'La', 'Si'],
    'es' || 'it' => const ['Do', 'Re', 'Mi', 'Fa', 'Sol', 'La', 'Si'],
    _ => const ['C', 'D', 'E', 'F', 'G', 'A', 'B'],
  };
  final idx = 'CDEFGAB'.indexOf(tonic[0]);
  if (idx < 0) return tonic;
  return '${names[idx]}${tonic.substring(1)}';
}
