import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../app/l10n.dart';
import '../../services/studio_storage.dart';
import 'sight_reading_models.dart';

class SightReadingController extends ChangeNotifier {
  SightReadingController({
    Random? random,
    int Function()? clockMs,
  }) : _random = random ?? Random(),
       _clockMs = clockMs ?? (() => DateTime.now().millisecondsSinceEpoch) {
    settings = TrainerSettings.initial(
      notation: L10n.languageCode == 'ru'
          ? TrainerNotation.russian
          : TrainerNotation.english,
    );
    _notePresentedAtMs = _clockMs();
    currentNote = _generateNote();
  }

  final Random _random;
  final int Function() _clockMs;
  bool _disposed = false;
  Timer? _advanceTimer;
  int _notePresentedAtMs = 0;
  final Set<int> _chordSatisfiedKeys = {};
  final Map<(TrainerClef, int), ({int misses, double avgMs, int samples})>
  _positionStats = {};

  late TrainerSettings settings;
  TrainerQuizNote? currentNote;
  int? lastPlayedMidi;
  TrainerPitch? displayedPlayedPitch;
  bool? lastAttemptCorrect;
  bool revealTarget = false;
  TrainerKeyLabelMode keyLabelMode = TrainerKeyLabelMode.cOnly;
  TrainerValidationMode validationMode = TrainerValidationMode.exact;
  int? calibratedMinMidi;
  int? calibratedMaxMidi;
  TrainerCalibrationStep calibrationStep = TrainerCalibrationStep.idle;
  int? _firstCalibrationMidi;

  int streak = 0;
  int correctCount = 0;
  int attemptCount = 0;

  bool get hasCalibratedRange =>
      calibratedMinMidi != null &&
      calibratedMaxMidi != null &&
      calibratedMinMidi! <= calibratedMaxMidi!;

  (int, int)? get activeCalibratedRange =>
      validationMode == TrainerValidationMode.calibratedRange &&
          hasCalibratedRange
      ? (calibratedMinMidi!, calibratedMaxMidi!)
      : null;

  int get accuracyPercent => attemptCount == 0
      ? 100
      : ((correctCount / attemptCount) * 100).round().clamp(0, 100);

  int get activeKeySignature =>
      currentNote?.keySignature ?? settings.keySignature;

  TrainerClef get activeClef => currentNote?.clef ?? settings.clef;

  Set<int> get highlightedTargetNotes {
    if (!revealTarget || currentNote == null) return const {};
    return currentNote!.allNotes.map((n) => n.pitch.midiNumber).toSet();
  }

  Set<int> get leftHandTargetNotes {
    if (!revealTarget || currentNote == null) return const {};
    return currentNote!.allNotes
        .where((n) => n.clef.isLowerRegister)
        .map((n) => n.pitch.midiNumber)
        .toSet();
  }

  Set<int> get rightHandTargetNotes {
    if (!revealTarget || currentNote == null) return const {};
    return currentNote!.allNotes
        .where((n) => !n.clef.isLowerRegister)
        .map((n) => n.pitch.midiNumber)
        .toSet();
  }

  Map<int, String> get targetNoteLabels {
    final note = currentNote;
    if (!revealTarget || note == null) return const {};
    return {
      for (final item in note.allNotes)
        item.pitch.midiNumber: item.pitch.displayName(settings.notation),
    };
  }

  Map<(TrainerClef, int), double> get adaptiveWeights {
    if (_positionStats.isEmpty) return const {};
    final weights = <(TrainerClef, int), double>{};
    for (final entry in _positionStats.entries) {
      final stat = entry.value;
      final missBoost = min(2.7, stat.misses * 0.9);
      final slowBoost = stat.samples > 0 && stat.avgMs > 1800
          ? ((stat.avgMs - 1800) / 1200).clamp(0.0, 2.0)
          : 0.0;
      weights[entry.key] = (1.0 + missBoost + slowBoost).clamp(1.0, 4.5);
    }
    return weights;
  }

  void _recordPositionOutcome(
    TrainerQuizNote note, {
    required bool correct,
    required int elapsedMs,
  }) {
    final clampedMs = elapsedMs.clamp(100, 12000).toDouble();
    for (final v in note.allNotes) {
      final key = (v.clef, v.staffPosition);
      final prev = _positionStats[key];
      if (prev == null) {
        _positionStats[key] = (
          misses: correct ? 0 : 1,
          avgMs: clampedMs,
          samples: 1,
        );
      } else {
        final nextSamples = prev.samples + 1;
        final nextAvg = prev.avgMs + (clampedMs - prev.avgMs) / nextSamples;
        _positionStats[key] = (
          misses: correct ? max(0, prev.misses - 1) : prev.misses + 1,
          avgMs: nextAvg,
          samples: nextSamples,
        );
      }
    }
  }

  String keyLabelForMidi(int midi) {
    final pitch = trainerPitchFromMidiInKey(midi, activeKeySignature);
    return pitch?.displayName(settings.notation) ?? '';
  }

  String get feedbackText {
    if (calibrationStep == TrainerCalibrationStep.waitingForLowest) {
      return L10n.pressLowestKeyPrompt;
    }
    if (calibrationStep == TrainerCalibrationStep.waitingForHighest) {
      return L10n.pressHighestKeyPrompt;
    }
    final note = currentNote;
    if (note == null) return L10n.trainerNoPlayableNotes;
    final pressedPitch = lastPlayedMidi == null
        ? null
        : trainerPitchFromMidiInKey(lastPlayedMidi!, note.keySignature);
    final playedName = lastAttemptCorrect == true
        ? note.displaySummary(settings.notation)
        : (pressedPitch?.displayName(settings.notation) ?? '');

    if (lastAttemptCorrect == true) {
      return L10n.trainerCorrect(playedName);
    }
    if (lastAttemptCorrect == false) {
      if (!note.isPolyphonic &&
          lastPlayedMidi != null &&
          validationMode != TrainerValidationMode.anyOctave) {
        final playedMidi = lastPlayedMidi!;
        final targetMidi = note.pitch.midiNumber;
        if ((playedMidi % 12 + 12) % 12 == note.pitch.pitchClass &&
            playedMidi != targetMidi) {
          return playedMidi < targetMidi
              ? L10n.trainerWrongOctaveHigher(playedName)
              : L10n.trainerWrongOctaveLower(playedName);
        }
      }
      if (!note.isPolyphonic &&
          pressedPitch != null &&
          pressedPitch.letter == note.pitch.letter &&
          pressedPitch.accidental != note.pitch.accidental) {
        return L10n.trainerWrongKeySig(playedName);
      }
      return L10n.trainerWrong(playedName);
    }
    return note.isPolyphonic ? L10n.trainerPromptChord : L10n.trainerPromptPlay;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void pauseTimers({bool cancelCalibration = true}) {
    _advanceTimer?.cancel();
    _advanceTimer = null;
    if (cancelCalibration && calibrationStep != TrainerCalibrationStep.idle) {
      calibrationStep = TrainerCalibrationStep.idle;
      _firstCalibrationMidi = null;
    }
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    _advanceTimer = null;
    _disposed = true;
    super.dispose();
  }

  TrainerQuizNote? _generateNote({TrainerQuizNote? previous}) {
    final useRange =
        validationMode == TrainerValidationMode.calibratedRange &&
        hasCalibratedRange;
    return generateTrainerQuizNote(
      settings,
      _random,
      minMidiNote: useRange ? calibratedMinMidi : null,
      maxMidiNote: useRange ? calibratedMaxMidi : null,
      previous: previous,
      adaptiveWeights: settings.adaptivePractice ? adaptiveWeights : null,
    );
  }

  bool _acceptsNote(int targetMidi, int playedMidi) {
    return switch (validationMode) {
      TrainerValidationMode.anyOctave =>
        (targetMidi % 12 + 12) % 12 == (playedMidi % 12 + 12) % 12,
      TrainerValidationMode.exact ||
      TrainerValidationMode.calibratedRange => targetMidi == playedMidi,
    };
  }

  /// Processes a note attack from MIDI, Mac QWERTY, or on-screen keyboard.
  /// Returns `true` for a correct answer, `false` for an incorrect answer,
  /// or `null` when capturing calibration / ignoring post-answer review.
  bool? handleNoteInput(int midi) {
    if (_disposed || midi < 21 || midi > 108) return null;

    if (calibrationStep != TrainerCalibrationStep.idle) {
      _captureCalibrationKey(midi);
      return null;
    }

    final note = currentNote;
    if (note == null) return null;
    if (!settings.autoAdvance && lastAttemptCorrect == true) {
      return null;
    }

    final pressedPitch = trainerPitchFromMidiInKey(midi, note.keySignature);
    if (pressedPitch == null) return null;

    _advanceTimer?.cancel();
    _advanceTimer = null;

    if (note.isPolyphonic) {
      final matchesMember = note.allNotes.any(
        (v) => _acceptsNote(v.pitch.midiNumber, midi),
      );
      if (!matchesMember) {
        attemptCount++;
        streak = 0;
        _chordSatisfiedKeys.clear();
        _recordPositionOutcome(
          note,
          correct: false,
          elapsedMs: _clockMs() - _notePresentedAtMs,
        );
        lastPlayedMidi = midi;
        displayedPlayedPitch = pressedPitch;
        lastAttemptCorrect = false;
        _notify();
        return false;
      }

      final token = validationMode == TrainerValidationMode.anyOctave
          ? (midi % 12 + 12) % 12
          : midi;
      _chordSatisfiedKeys.add(token);
      final requiredTokens = validationMode == TrainerValidationMode.anyOctave
          ? note.allNotes.map((v) => v.pitch.pitchClass).toSet()
          : note.allNotes.map((v) => v.pitch.midiNumber).toSet();

      if (requiredTokens.every(_chordSatisfiedKeys.contains)) {
        attemptCount++;
        correctCount++;
        streak++;
        _chordSatisfiedKeys.clear();
        _recordPositionOutcome(
          note,
          correct: true,
          elapsedMs: _clockMs() - _notePresentedAtMs,
        );
        lastPlayedMidi = midi;
        displayedPlayedPitch = null;
        lastAttemptCorrect = true;
        revealTarget = false;
        _notify();
        _scheduleAdvance();
      } else {
        lastPlayedMidi = midi;
        lastAttemptCorrect = null;
        _notify();
      }
      return true;
    }

    final isCorrect = _acceptsNote(note.pitch.midiNumber, midi);
    final shownPitch = isCorrect
        ? note.pitch
        : validationMode == TrainerValidationMode.anyOctave
        ? trainerPitchNearTarget(
            midi,
            note.pitch,
            keySignature: note.keySignature,
          )
        : pressedPitch;

    attemptCount++;
    _recordPositionOutcome(
      note,
      correct: isCorrect,
      elapsedMs: _clockMs() - _notePresentedAtMs,
    );
    if (isCorrect) {
      correctCount++;
      streak++;
      lastPlayedMidi = midi;
      displayedPlayedPitch = shownPitch;
      lastAttemptCorrect = true;
      revealTarget = false;
      _notify();
      _scheduleAdvance();
      return true;
    } else {
      streak = 0;
      lastPlayedMidi = midi;
      displayedPlayedPitch = shownPitch;
      lastAttemptCorrect = false;
      _notify();
      return false;
    }
  }

  void _captureCalibrationKey(int midi) {
    if (calibrationStep == TrainerCalibrationStep.waitingForLowest) {
      _firstCalibrationMidi = midi;
      calibrationStep = TrainerCalibrationStep.waitingForHighest;
      lastPlayedMidi = midi;
      displayedPlayedPitch = trainerPitchFromMidi(midi);
      lastAttemptCorrect = null;
      _notify();
      return;
    }
    final first = _firstCalibrationMidi;
    if (first == null || first == midi) return;
    calibratedMinMidi = min(first, midi);
    calibratedMaxMidi = max(first, midi);
    validationMode = TrainerValidationMode.calibratedRange;
    calibrationStep = TrainerCalibrationStep.idle;
    _firstCalibrationMidi = null;
    lastPlayedMidi = null;
    displayedPlayedPitch = null;
    lastAttemptCorrect = null;
    revealTarget = false;
    currentNote = _generateNote(previous: currentNote);
    _notify();
  }

  void _scheduleAdvance() {
    _advanceTimer?.cancel();
    _advanceTimer = null;
    if (!settings.autoAdvance || lastAttemptCorrect != true) return;
    if (settings.advanceDelayMs <= 0) {
      nextNote();
      return;
    }
    _advanceTimer = Timer(
      Duration(milliseconds: settings.advanceDelayMs),
      () {
        if (!_disposed && settings.autoAdvance && lastAttemptCorrect == true) {
          nextNote();
        }
      },
    );
  }

  void nextNote() {
    _advanceTimer?.cancel();
    _advanceTimer = null;
    _chordSatisfiedKeys.clear();
    _notePresentedAtMs = _clockMs();
    currentNote = _generateNote(previous: currentNote);
    lastPlayedMidi = null;
    displayedPlayedPitch = null;
    lastAttemptCorrect = null;
    revealTarget = false;
    _notify();
  }

  void toggleReveal() {
    if (currentNote == null) return;
    revealTarget = !revealTarget;
    _notify();
  }

  void setKeyLabelMode(TrainerKeyLabelMode mode) {
    if (keyLabelMode == mode) return;
    keyLabelMode = mode;
    _notify();
  }

  void applyPreset(TrainerPreset preset) {
    applySettings(settings.withPreset(preset));
  }

  void toggleClef(TrainerClef clef) {
    final selected = settings.clefs.toSet();
    if (settings.grandStaff) {
      applySettings(settings.copyWith(grandStaff: false, clefs: [clef]));
      return;
    }
    if (selected.contains(clef)) {
      if (selected.length == 1) return;
      selected.remove(clef);
    } else {
      selected.add(clef);
    }
    applySettings(settings.copyWith(clefs: selected));
  }

  void setGrandStaff(bool enabled) {
    if (settings.grandStaff == enabled) return;
    applySettings(
      settings.copyWith(
        grandStaff: enabled,
        clefs: enabled
            ? const [TrainerClef.treble, TrainerClef.bass]
            : [TrainerClef.treble],
      ),
    );
  }

  void setExerciseMode(TrainerExerciseMode mode) {
    if (settings.exerciseMode == mode) return;
    applySettings(settings.copyWith(exerciseMode: mode));
  }

  void setAdaptivePractice(bool enabled) {
    if (settings.adaptivePractice == enabled) return;
    applySettings(
      settings.copyWith(adaptivePractice: enabled),
      regenerate: false,
    );
  }

  void toggleKeySignature(int fifths) {
    final selected = settings.keySignatures.toSet();
    if (selected.contains(fifths)) {
      if (selected.length == 1) return;
      selected.remove(fifths);
    } else {
      selected.add(fifths);
    }
    applySettings(settings.copyWith(keySignatures: selected));
  }

  void applySettings(TrainerSettings next, {bool regenerate = true}) {
    final progressionChanged =
        next.autoAdvance != settings.autoAdvance ||
        next.advanceDelayMs != settings.advanceDelayMs;
    if (regenerate || progressionChanged) {
      _advanceTimer?.cancel();
      _advanceTimer = null;
    }
    settings = next;
    if (regenerate) {
      _chordSatisfiedKeys.clear();
      _notePresentedAtMs = _clockMs();
      currentNote = _generateNote(previous: currentNote);
      lastPlayedMidi = null;
      displayedPlayedPitch = null;
      lastAttemptCorrect = null;
      revealTarget = false;
    } else if (progressionChanged && lastAttemptCorrect == true) {
      _scheduleAdvance();
    }
    _notify();
  }

  void setValidationMode(TrainerValidationMode mode) {
    if (mode == TrainerValidationMode.calibratedRange && !hasCalibratedRange) {
      startCalibration();
      return;
    }
    _advanceTimer?.cancel();
    _advanceTimer = null;
    validationMode = mode;
    calibrationStep = TrainerCalibrationStep.idle;
    _firstCalibrationMidi = null;
    currentNote = _generateNote(previous: currentNote);
    lastPlayedMidi = null;
    displayedPlayedPitch = null;
    lastAttemptCorrect = null;
    revealTarget = false;
    _notify();
  }

  void startCalibration() {
    _advanceTimer?.cancel();
    _advanceTimer = null;
    calibrationStep = TrainerCalibrationStep.waitingForLowest;
    _firstCalibrationMidi = null;
    lastPlayedMidi = null;
    displayedPlayedPitch = null;
    lastAttemptCorrect = null;
    revealTarget = false;
    _notify();
  }

  void cancelCalibration() {
    if (calibrationStep == TrainerCalibrationStep.idle) return;
    calibrationStep = TrainerCalibrationStep.idle;
    _firstCalibrationMidi = null;
    lastPlayedMidi = null;
    displayedPlayedPitch = null;
    _notify();
  }

  void clearCalibration() {
    _advanceTimer?.cancel();
    _advanceTimer = null;
    calibratedMinMidi = null;
    calibratedMaxMidi = null;
    if (validationMode == TrainerValidationMode.calibratedRange) {
      validationMode = TrainerValidationMode.exact;
    }
    calibrationStep = TrainerCalibrationStep.idle;
    _firstCalibrationMidi = null;
    currentNote = _generateNote(previous: currentNote);
    lastPlayedMidi = null;
    displayedPlayedPitch = null;
    lastAttemptCorrect = null;
    revealTarget = false;
    _notify();
  }

  TrainerSnapshot toSnapshot() => TrainerSnapshot(
    clefs: settings.clefs,
    keySignatures: settings.keySignatures,
    notation: settings.notation,
    lowerStaffRange: settings.lowerStaffRange,
    upperStaffRange: settings.upperStaffRange,
    advanceDelayMs: settings.advanceDelayMs,
    autoAdvance: settings.autoAdvance,
    keyLabelMode: keyLabelMode,
    validationMode: validationMode,
    grandStaff: settings.grandStaff,
    exerciseMode: settings.exerciseMode,
    adaptivePractice: settings.adaptivePractice,
    calibratedMinMidi: calibratedMinMidi,
    calibratedMaxMidi: calibratedMaxMidi,
  );

  void restoreSnapshot(TrainerSnapshot snapshot) {
    _advanceTimer?.cancel();
    _advanceTimer = null;
    settings = TrainerSettings(
      clefs: snapshot.clefs,
      keySignatures: snapshot.keySignatures,
      notation: snapshot.notation,
      lowerStaffRange: snapshot.lowerStaffRange,
      upperStaffRange: snapshot.upperStaffRange,
      advanceDelayMs: snapshot.advanceDelayMs,
      autoAdvance: snapshot.autoAdvance,
      grandStaff: snapshot.grandStaff,
      exerciseMode: snapshot.exerciseMode,
      adaptivePractice: snapshot.adaptivePractice,
    );
    keyLabelMode = snapshot.keyLabelMode;
    calibratedMinMidi = snapshot.calibratedMinMidi;
    calibratedMaxMidi = snapshot.calibratedMaxMidi;
    validationMode =
        snapshot.validationMode == TrainerValidationMode.calibratedRange &&
            !hasCalibratedRange
        ? TrainerValidationMode.exact
        : snapshot.validationMode;
    calibrationStep = TrainerCalibrationStep.idle;
    _firstCalibrationMidi = null;
    _chordSatisfiedKeys.clear();
    _notePresentedAtMs = _clockMs();
    lastPlayedMidi = null;
    displayedPlayedPitch = null;
    lastAttemptCorrect = null;
    revealTarget = false;
    currentNote = _generateNote();
    _notify();
  }
}
