import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import '../../models/music_helpers.dart';
import '../../models/piece.dart';
import '../../services/mxl_parser.dart';
import '../../services/midi_file_parser.dart';
import '../../services/midi_decoder.dart';
import '../../services/chord_detector.dart';
import '../../services/midi_output.dart';
import '../../services/playback_notes.dart';
import '../../app/l10n.dart';
import '../../app/studio_preferences.dart';
import '../../services/soundfont_service.dart';
import '../../services/studio_storage.dart';
import '../trainer/sight_reading_controller.dart';
import '../trainer/sight_reading_models.dart';

enum _NoteSource { onScreen, midi, computerKeyboard }

class PracticeController extends ChangeNotifier {
  PracticeController({
    SoundfontService? soundfont,
    this.storage,
    StudioPreferences? preferences,
  }) : soundfont = soundfont ?? SoundfontService() {
    this.soundfont.addListener(_soundfontChanged);
    trainer.addListener(_trainerChanged);
    if (preferences != null) attachPreferences(preferences);
  }
  final SoundfontService soundfont;
  final StudioStorage? storage;
  StudioPreferences? _preferences;
  void attachPreferences(StudioPreferences preferences) {
    if (identical(_preferences, preferences)) return;
    _preferences?.removeListener(_preferencesChanged);
    _preferences = preferences;
    _preferences?.addListener(_preferencesChanged);
  }

  void _preferencesChanged() => _schedulePersist();

  late final _midiOutput = MidiOutput(
    onError: (error) => update(() {
      midiError = L10n.midiFailed(error);
    }),
  );
  bool get midiOutputAvailable => _midiOutput.available;
  final SightReadingController trainer = SightReadingController();
  void _trainerChanged() {
    if (!mounted) return;
    notifyListeners();
    _schedulePersist();
  }

  bool get soundfontEnabled => soundfont.soundfontEnabled;
  bool get soundfontReady => soundfont.soundfontReady;
  String? get soundfontPath => soundfont.soundfontPath;
  int get selectedInstrumentProgram => soundfont.selectedProgram;
  Future<void> setInstrumentProgram(int program) async {
    await soundfont.setInstrumentProgram(program);
    if (mounted) _schedulePersist();
  }
  void _soundfontChanged() {
    final path = soundfont.soundfontPath;
    if (soundfont.soundfontReady &&
        path != null &&
        !path.endsWith('/Resources/FluidR3_GM.sf2')) {
      _customSoundfontPath = path;
    }
    update(() => status = soundfont.status);
  }

  bool _disposed = false;
  bool _restoring = false;
  bool get mounted => !_disposed;
  void update(VoidCallback action) {
    if (!mounted) return;
    action();
    notifyListeners();
    _schedulePersist();
  }

  static const defaultPiecePath =
      'musicfiles/Fur_Elise_-_Beethoven_-_for_beginner_piano.mxl';

  final midiCommand = MidiCommand();
  final midiDecoders = <String, MidiDecoder>{};
  int pieceLoadRequest = 0;
  final Set<int> pressedKeys = {};
  final Set<int> wrongPressedKeys = {};
  final Set<int> playbackKeys = {};
  final Map<Object, Set<int>> _pressedBySource = {};
  final Set<Object> _sustainSources = {};
  final Set<int> _eventAttacks = {};
  int _midiRefreshRequest = 0;

  int? lastWrongNote;
  int wrongNoteSequence = 0;
  final Map<int, int> measureMistakes = {};
  final Set<int> playedMeasures = {};
  int correctAttacks = 0;
  int wrongAttacks = 0;
  int? loopStartMeasure;
  int? loopEndMeasure;
  bool tempoLadderEnabled = false;
  int tempoLadderStepBpm = 4;
  int tempoLadderCleanPasses = 2;
  int cleanLoopStreak = 0;
  bool _currentLoopPassHadMistake = false;
  bool flowModeEnabled = false;
  final Set<int> _flowSatisfiedNotes = {};
  final Set<int> _flowEarlyNextNotes = {};
  Set<int> _lastFlowTargetNotes = const {};
  int _lastFlowStepAdvanceAtMs = 0;
  final Set<int> _recentlySolvedNotes = {};
  int _lastSolvedAtMs = 0;

  bool midiCommandKeyEnabled = true;
  int? customMidiCommandKey;
  bool midiCommandOverlayActive = false;
  bool learningMidiCommandKey = false;
  MidiTransportAction? learningMidiCcAction;
  final Map<MidiTransportAction, int> midiCcBindings = {};
  (String, int)? _midiModifierSource;
  int? _midiModifierMidi;
  int _midiModifierVelocity = 100;
  bool _midiModifierTriggeredAction = false;
  Timer? _midiModifierHoldTimer;
  final Map<(String, int, int), int> _lastCcValues = {};

  String? activeScoreId;
  ParsedMidiFile? activeMidiFile;
  Uint8List? _activeMxlBytes;
  String? _activeMxlName;
  final Set<Timer> _backingTimers = {};
  String? _customSoundfontPath;
  String? _preferredMidiDeviceId;
  String? _preferredMidiDeviceName;
  final Map<String, StoredPieceState> _pieceStates = {};

  StreamSubscription<MidiPacket>? midiSubscription;
  StreamSubscription<String>? midiSetupSubscription;
  List<MidiDevice> midiDevices = [];
  MidiDevice? connectedDevice;
  Piece? piece;
  int eventIndex = 0;
  bool showTargets = true;
  bool showFingering = true;
  String? status;
  String? documentError;
  String? midiError;
  bool pieceLoading = false;
  StudioWorkspace workspace = StudioWorkspace.scores;
  PracticeMode mode = PracticeMode.wait;
  HandSelection handSelection = HandSelection.both;
  bool accompanimentEnabled = true;
  bool playbackPaused = true;
  bool completed = false;
  int visibleMeasureCount = 4;
  double tempo = 72;
  bool metronomeEnabled = false;
  bool countInEnabled = false;
  int? countInBeat;
  int countInTotalBeats = 0;
  bool qwertyEnabled = true;
  int qwertyOctave = 4;
  Timer? playTimer;
  Timer? _metronomeTimer;
  late final playbackNotes = PlaybackNotes(
    onNoteOn: (midi) {
      playbackKeys.add(midi);
      playSound(midi, 96);
    },
    onNoteOff: (midi) {
      if (!mounted) return;
      update(() => playbackKeys.remove(midi));
      if (!pressedKeys.contains(midi)) stopSound(midi);
    },
  );

  PracticeEvent? get currentEvent {
    final piece = this.piece;
    if (piece == null || piece.events.isEmpty) return null;
    return piece.events[eventIndex.clamp(0, piece.events.length - 1)];
  }

  bool matchesSelectedHand(NoteDetail detail, [HandSelection? hand]) {
    final selected = hand ?? handSelection;
    return switch (selected) {
      HandSelection.both => true,
      HandSelection.right => detail.staff == 1,
      HandSelection.left => detail.staff != 1,
    };
  }

  List<NoteDetail> targetNoteDetailsForEvent(PracticeEvent event) =>
      event.noteDetails.where(matchesSelectedHand).toList();

  List<NoteDetail> get currentTargetNoteDetails {
    final event = currentEvent;
    return event == null ? const [] : targetNoteDetailsForEvent(event);
  }

  Set<int> get currentTargetNotes =>
      currentTargetNoteDetails.map((note) => note.midi).toSet();

  Set<int> get currentRightHandTargetNotes => currentTargetNoteDetails
      .where((note) => note.staff == 1)
      .map((note) => note.midi)
      .toSet();

  Set<int> get currentLeftHandTargetNotes => currentTargetNoteDetails
      .where((note) => note.staff != 1)
      .map((note) => note.midi)
      .toSet();

  Map<int, String> get currentTargetNoteLabels {
    final labels = <int, String>{};
    for (final detail in currentTargetNoteDetails) {
      labels.putIfAbsent(detail.midi, () => writtenNoteName(detail));
    }
    return labels;
  }

  bool get hasLoop => loopStartMeasure != null && loopEndMeasure != null;

  String? get detectedChordName {
    if (pressedKeys.length < 2) return null;
    final fifths = workspace == StudioWorkspace.trainer
        ? trainer.activeKeySignature
        : (piece?.fifths ?? 0);
    return ChordDetector.detect(pressedKeys, fifths: fifths);
  }

  bool get isFlowActive =>
      mode == PracticeMode.wait && flowModeEnabled && !playbackPaused;

  int get effectiveMidiCommandKey =>
      (customMidiCommandKey ?? trainer.calibratedMinMidi ?? 21)
          .clamp(21, 108)
          .toInt();

  List<StoredPieceState> get recentUserScores {
    final storage = this.storage;
    if (storage == null) return const [];
    final items = _pieceStates.values
        .where(
          (state) =>
              state.isUserFile &&
              storage.cachedScoreFile(state.cachedFileName!).existsSync(),
        )
        .toList()
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return items.take(5).toList(growable: false);
  }

  void _resetLoopProgress() {
    cleanLoopStreak = 0;
    _currentLoopPassHadMistake = false;
  }

  void setTempoLadderEnabled(bool value) {
    if (tempoLadderEnabled == value) return;
    update(() {
      tempoLadderEnabled = value;
      cleanLoopStreak = 0;
      _currentLoopPassHadMistake = false;
    });
  }

  void setTempoLadderConfig({int? stepBpm, int? cleanPasses}) {
    update(() {
      if (stepBpm != null) tempoLadderStepBpm = stepBpm.clamp(1, 20);
      if (cleanPasses != null) {
        tempoLadderCleanPasses = cleanPasses.clamp(1, 10);
      }
      cleanLoopStreak = 0;
    });
  }

  void setFlowModeEnabled(bool value) {
    if (flowModeEnabled == value) return;
    if (!value && mode == PracticeMode.wait && !playbackPaused) {
      _cancelPlaybackTimers();
      stopAllSounding();
      update(() {
        flowModeEnabled = false;
        playbackPaused = true;
        _flowSatisfiedNotes.clear();
        playbackKeys.clear();
      });
      return;
    }
    update(() {
      flowModeEnabled = value;
      if (value &&
          mode == PracticeMode.wait &&
          playbackPaused &&
          !completed &&
          handSelection != HandSelection.both &&
          piece != null &&
          piece!.events.isNotEmpty) {
        final firstAll = hasLoop
            ? (_firstAnyEventInMeasures(loopStartMeasure!, loopEndMeasure!) ??
                  0)
            : 0;
        final firstHuman = hasLoop
            ? (_firstEventInMeasures(loopStartMeasure!, loopEndMeasure!) ??
                  firstAll)
            : (_nextEventIndexForHand(0) ?? 0);
        if (eventIndex == firstHuman && firstAll < firstHuman) {
          eventIndex = firstAll;
        }
      }
    });
  }

  void setShowFingering(bool value) {
    if (showFingering == value) return;
    update(() => showFingering = value);
  }

  void setAccompanimentEnabled(bool value) {
    if (accompanimentEnabled == value) return;
    if (!value && mode == PracticeMode.wait) {
      final sounding = playbackKeys.toList();
      playbackNotes.cancelAll();
      playbackKeys.clear();
      for (final midi in sounding) {
        if (!pressedKeys.contains(midi)) {
          unawaited(stopSound(midi));
        }
      }
    }
    update(() => accompanimentEnabled = value);
  }

  void _completeLoopPassAndMaybeStepUp(Piece piece) {
    if (!_currentLoopPassHadMistake) {
      cleanLoopStreak++;
      if (tempoLadderEnabled && cleanLoopStreak >= tempoLadderCleanPasses) {
        final pieceTempo = (piece.tempo ?? 120).toDouble();
        final ceiling = tempo < pieceTempo ? pieceTempo : 240.0;
        final nextBpm = (tempo + tempoLadderStepBpm).clamp(20.0, ceiling);
        if (nextBpm > tempo) {
          final step = math.max(1, (nextBpm - tempo).round());
          tempo = nextBpm;
          cleanLoopStreak = 0;
          if (loopStartMeasure != null && loopEndMeasure != null) {
            for (var m = loopStartMeasure!; m <= loopEndMeasure!; m++) {
              measureMistakes.remove(m);
            }
          }
          status = L10n.tempoLadderSteppedUp(step, tempo.round());
        }
      }
    } else {
      cleanLoopStreak = 0;
    }
    _currentLoopPassHadMistake = false;
  }

  int get accuracyPercent {
    final total = correctAttacks + wrongAttacks;
    if (total == 0) return 100;
    return ((correctAttacks / total) * 100).round().clamp(0, 100);
  }

  int get cleanMeasureCount {
    final piece = this.piece;
    if (piece == null) return 0;
    var clean = 0;
    for (var i = 0; i < piece.scoreMeasures.length; i++) {
      if ((measureMistakes[i] ?? 0) == 0 &&
          (completed || playedMeasures.contains(i))) {
        clean++;
      }
    }
    return clean;
  }

  (int, int)? get hardestMeasureRange {
    final piece = this.piece;
    if (piece == null || measureMistakes.isEmpty) return null;
    int? worstMeasure;
    var maxMistakes = 0;
    for (final entry in measureMistakes.entries) {
      if (entry.value > maxMistakes &&
          entry.key >= 0 &&
          entry.key < piece.scoreMeasures.length) {
        maxMistakes = entry.value;
        worstMeasure = entry.key;
      }
    }
    if (worstMeasure == null || maxMistakes <= 0) return null;
    final nextHasMistakes =
        worstMeasure + 1 < piece.scoreMeasures.length &&
        (measureMistakes[worstMeasure + 1] ?? 0) > 0;
    return (worstMeasure, nextHasMistakes ? worstMeasure + 1 : worstMeasure);
  }

  void resetSessionStats() {
    measureMistakes.clear();
    playedMeasures.clear();
    correctAttacks = 0;
    wrongAttacks = 0;
    wrongPressedKeys.clear();
    lastWrongNote = null;
  }

  int? _firstEventInMeasures(
    int startMeasure,
    int endMeasure, [
    HandSelection? hand,
  ]) {
    final piece = this.piece;
    if (piece == null || piece.events.isEmpty) return null;
    for (var i = 0; i < piece.events.length; i++) {
      final m = piece.events[i].measureIndex;
      if (m < startMeasure) continue;
      if (m > endMeasure) break;
      if (piece.events[i].noteDetails.any(
        (d) => matchesSelectedHand(d, hand),
      )) {
        return i;
      }
    }
    for (var i = 0; i < piece.events.length; i++) {
      final m = piece.events[i].measureIndex;
      if (m >= startMeasure && m <= endMeasure) return i;
    }
    return null;
  }

  int? _firstAnyEventInMeasures(int startMeasure, int endMeasure) {
    final piece = this.piece;
    if (piece == null || piece.events.isEmpty) return null;
    for (var i = 0; i < piece.events.length; i++) {
      final m = piece.events[i].measureIndex;
      if (m < startMeasure) continue;
      if (m > endMeasure) break;
      return i;
    }
    return null;
  }

  void setLoopMeasures(int startMeasure, int endMeasure) {
    final piece = this.piece;
    if (piece == null || piece.scoreMeasures.isEmpty) return;
    final maxM = piece.scoreMeasures.length - 1;
    final a = startMeasure.clamp(0, maxM);
    final b = endMeasure.clamp(0, maxM);
    final start = math.min(a, b);
    final end = math.max(a, b);
    if (loopStartMeasure == start && loopEndMeasure == end && !completed) {
      return;
    }
    final currentMeasure = piece.measureIndexForEvent(eventIndex);
    final needsSeek =
        completed || currentMeasure < start || currentMeasure > end;
    update(() {
      loopStartMeasure = start;
      loopEndMeasure = end;
      _resetLoopProgress();
      completed = false;
      lastWrongNote = null;
      if (needsSeek) {
        final target = flowModeEnabled
            ? _firstAnyEventInMeasures(start, end)
            : _firstEventInMeasures(start, end);
        if (target != null) eventIndex = target;
      }
    });
  }

  void clearLoop() {
    if (!hasLoop) return;
    update(() {
      loopStartMeasure = null;
      loopEndMeasure = null;
      _resetLoopProgress();
    });
  }

  void toggleLoop([int span = 2]) {
    if (hasLoop) {
      clearLoop();
      return;
    }
    final piece = this.piece;
    if (piece == null || piece.scoreMeasures.isEmpty) return;
    final int start = piece
        .measureIndexForEvent(eventIndex)
        .clamp(0, piece.scoreMeasures.length - 1)
        .toInt();
    final int end = math.min<int>(
      piece.scoreMeasures.length - 1,
      start + math.max<int>(0, span - 1),
    );
    setLoopMeasures(start, end);
  }

  void seekToMeasure(int measureIndex, {bool preservePlayback = true}) {
    final piece = this.piece;
    if (piece == null || piece.events.isEmpty) return;
    final clamped = measureIndex
        .clamp(0, math.max(0, piece.scoreMeasures.length - 1))
        .toInt();
    final maxM = math.max(0, piece.scoreMeasures.length - 1);
    var targetIdx = flowModeEnabled
        ? _firstAnyEventInMeasures(clamped, maxM)
        : _firstEventInMeasures(clamped, maxM);
    targetIdx ??= piece.events.length - 1;
    seekToEvent(targetIdx, preservePlayback: preservePlayback);
  }

  void drillHardestMeasures() {
    final range = hardestMeasureRange;
    if (range == null) return;
    _cancelPlaybackTimers();
    stopAllSounding();
    update(() {
      _clearPressedKeys();
      playbackKeys.clear();
      mode = PracticeMode.wait;
      playbackPaused = true;
      completed = false;
      loopStartMeasure = range.$1;
      loopEndMeasure = range.$2;
      eventIndex = _firstEventInMeasures(range.$1, range.$2) ?? 0;
    });
  }

  void replayPiece() {
    _cancelPlaybackTimers();
    stopAllSounding();
    update(() {
      _clearPressedKeys();
      playbackKeys.clear();
      resetSessionStats();
      loopStartMeasure = null;
      loopEndMeasure = null;
      mode = PracticeMode.wait;
      playbackPaused = true;
      completed = false;
      eventIndex = _nextEventIndexForHand(0) ?? 0;
    });
  }

  void stepUpTempoAndRestart({double factor = 1.10}) {
    final nextTempo = math
        .max(tempo + 1, (tempo * factor).roundToDouble())
        .clamp(20.0, 300.0);
    _cancelPlaybackTimers();
    stopAllSounding();
    update(() {
      _clearPressedKeys();
      playbackKeys.clear();
      resetSessionStats();
      loopStartMeasure = null;
      loopEndMeasure = null;
      tempo = nextTempo;
      mode = PracticeMode.wait;
      playbackPaused = true;
      completed = false;
      eventIndex = _nextEventIndexForHand(0) ?? 0;
    });
  }

  bool get hasNotesForSelectedHand {
    final piece = this.piece;
    if (piece == null || piece.events.isEmpty) return true;
    return piece.events.any(
      (event) => event.noteDetails.any(matchesSelectedHand),
    );
  }

  int? _nextEventIndexForHand(int startIndex, [HandSelection? hand]) {
    final piece = this.piece;
    if (piece == null) return null;
    for (var i = math.max(0, startIndex); i < piece.events.length; i++) {
      if (piece.events[i].noteDetails.any(
        (d) => matchesSelectedHand(d, hand),
      )) {
        return i;
      }
    }
    return null;
  }

  void _cancelBackingTimers() {
    for (final t in _backingTimers) {
      t.cancel();
    }
    _backingTimers.clear();
  }

  void _cancelPlaybackTimers() {
    playTimer?.cancel();
    playTimer = null;
    _metronomeTimer?.cancel();
    _metronomeTimer = null;
    _cancelBackingTimers();
    countInBeat = null;
    countInTotalBeats = 0;
  }

  void pauseActivePracticeTimers() {
    if (!playbackPaused) {
      togglePlayback();
      return;
    }
    if (_metronomeTimer != null) {
      _metronomeTimer?.cancel();
      _metronomeTimer = null;
      notifyListeners();
    }
  }

  void _cancelMidiModifier({bool notify = false}) {
    _midiModifierHoldTimer?.cancel();
    _midiModifierHoldTimer = null;
    final wasOverlay = midiCommandOverlayActive;
    _midiModifierSource = null;
    _midiModifierMidi = null;
    _midiModifierTriggeredAction = false;
    midiCommandOverlayActive = false;
    if (notify && wasOverlay && mounted) notifyListeners();
  }

  void initialize() {
    final storage = this.storage;
    if (storage == null) {
      initMidi();
      loadAssetPiece(defaultPiecePath);
      setSoundfontEnabled(true);
      return;
    }
    _restoring = true;
    final snap = storage.loadSync();
    _preferences?.restore(
      themeMode: snap.themeMode,
      focusMode: snap.focusMode,
      keyboardVisible: snap.keyboardVisible,
      pianoRollVisible: snap.pianoRollVisible,
      sheetView: snap.sheetView,
      scoreViewMode: snap.scoreViewMode,
      notationStyle: snap.notationStyle,
    );
    soundfont.selectedProgram = snap.selectedInstrumentProgram;
    workspace = snap.workspace;
    accompanimentEnabled = snap.accompanimentEnabled;
    qwertyEnabled = snap.qwertyEnabled;
    qwertyOctave = snap.qwertyOctave;
    showTargets = snap.showTargets;
    showFingering = snap.showFingering;
    visibleMeasureCount = snap.visibleMeasureCount;
    metronomeEnabled = snap.metronomeEnabled;
    countInEnabled = snap.countInEnabled;
    flowModeEnabled = snap.flowModeEnabled;
    tempoLadderEnabled = snap.tempoLadderEnabled;
    tempoLadderStepBpm = snap.tempoLadderStepBpm;
    tempoLadderCleanPasses = snap.tempoLadderCleanPasses;
    midiCommandKeyEnabled = snap.midiCommandKeyEnabled;
    customMidiCommandKey = snap.customMidiCommandKey;
    midiCcBindings
      ..clear()
      ..addAll(snap.midiCcBindings);
    _customSoundfontPath = snap.customSoundfontPath;
    _preferredMidiDeviceId = snap.preferredMidiDeviceId;
    _preferredMidiDeviceName = snap.preferredMidiDeviceName;
    _pieceStates
      ..clear()
      ..addAll(snap.pieceStates);
    if (snap.trainer != null) {
      trainer.restoreSnapshot(snap.trainer!);
    }
    _restoring = false;
    notifyListeners();

    initMidi();
    unawaited(_restoreSoundfont(snap));
    unawaited(_restoreLastScore(snap));
  }

  Future<void> _restoreSoundfont(StudioSnapshot snap) async {
    final customPath = snap.customSoundfontPath;
    if (customPath != null && customPath.isNotEmpty) {
      try {
        await soundfont.verifyReadableSoundfont(customPath);
        if (!mounted) return;
        soundfont.soundfontPath = customPath;
        await setSoundfontEnabled(snap.soundfontEnabled);
        if (soundfont.errorMessage == null) return;
      } catch (_) {
        // External SF2 moved or inaccessible in sandbox: fall back to built-in.
      }
      if (!mounted) return;
      _customSoundfontPath = null;
      soundfont.soundfontPath = null;
    }
    await setSoundfontEnabled(snap.soundfontEnabled);
  }

  Future<void> _restoreLastScore(StudioSnapshot snap) async {
    final startRequest = pieceLoadRequest;
    final lastId = snap.lastScoreId;
    final saved = lastId == null ? null : _pieceStates[lastId];
    if (saved != null) {
      if (saved.isUserFile && storage != null) {
        final cached = storage!.cachedScoreFile(saved.cachedFileName!);
        if (await cached.exists()) {
          if (!mounted || pieceLoadRequest != startRequest) return;
          await openRecentScore(saved);
          return;
        }
      } else if (saved.assetPath != null && saved.assetPath!.isNotEmpty) {
        if (!mounted || pieceLoadRequest != startRequest) return;
        await loadAssetPiece(saved.assetPath!, restoreState: saved);
        return;
      }
    }
    if (!mounted || pieceLoadRequest != startRequest) return;
    final fallbackSaved = _pieceStates['asset:$defaultPiecePath'];
    await loadAssetPiece(defaultPiecePath, restoreState: fallbackSaved);
  }

  void _syncActivePieceState() {
    final piece = this.piece;
    final scoreId = activeScoreId;
    if (piece == null || scoreId == null || scoreId.isEmpty) return;
    final totalMeasures = piece.scoreMeasures.length;
    final currentMeasure = totalMeasures == 0
        ? 1
        : (piece
                      .measureIndexForEvent(eventIndex)
                      .clamp(0, totalMeasures - 1)
                      .toInt() +
                  1);
    final previous = _pieceStates[scoreId];
    final midiConfig = piece.midiMetadata?.config;
    _pieceStates[scoreId] = StoredPieceState(
      scoreId: scoreId,
      title: piece.title,
      composer: piece.composer,
      cachedFileName: previous?.cachedFileName,
      assetPath:
          previous?.assetPath ??
          (scoreId.startsWith('asset:') ? scoreId.substring(6) : null),
      eventIndex: eventIndex,
      measureNumber: currentMeasure,
      tempo: tempo,
      handSelection: handSelection,
      loopStartMeasure: loopStartMeasure,
      loopEndMeasure: loopEndMeasure,
      midiSplitPoint: midiConfig?.splitPointMidi,
      midiBackingEnabled: midiConfig?.backingEnabled,
      midiTrackRoles: midiConfig?.trackRoles,
      selectedPartId: piece.selectedPartId,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (_pieceStates.length > StudioStorage.maxPieceStates) {
      final sorted = _pieceStates.values.toList()
        ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
      for (final stale in sorted.skip(StudioStorage.maxPieceStates)) {
        if (stale.scoreId != scoreId) _pieceStates.remove(stale.scoreId);
      }
    }
  }

  StudioSnapshot buildSnapshot() {
    _syncActivePieceState();
    final prefs = _preferences;
    return StudioSnapshot(
      themeMode: prefs?.themeMode ?? const StudioSnapshot().themeMode,
      focusMode: prefs?.focusMode ?? false,
      keyboardVisible: prefs?.keyboardVisible ?? true,
      pianoRollVisible: prefs?.pianoRollVisible ?? false,
      sheetView: prefs?.sheetView ?? false,
      scoreViewMode: prefs?.scoreViewMode ?? ScoreViewMode.singleLine,
      notationStyle: prefs?.notationStyle ?? const StudioSnapshot().notationStyle,
      workspace: workspace,
      soundfontEnabled: soundfontEnabled,
      accompanimentEnabled: accompanimentEnabled,
      selectedInstrumentProgram: soundfont.selectedProgram,
      customSoundfontPath: _customSoundfontPath,
      preferredMidiDeviceId: _preferredMidiDeviceId,
      preferredMidiDeviceName: _preferredMidiDeviceName,
      qwertyEnabled: qwertyEnabled,
      qwertyOctave: qwertyOctave,
      showTargets: showTargets,
      showFingering: showFingering,
      visibleMeasureCount: visibleMeasureCount,
      metronomeEnabled: metronomeEnabled,
      countInEnabled: countInEnabled,
      flowModeEnabled: flowModeEnabled,
      tempoLadderEnabled: tempoLadderEnabled,
      tempoLadderStepBpm: tempoLadderStepBpm,
      tempoLadderCleanPasses: tempoLadderCleanPasses,
      midiCommandKeyEnabled: midiCommandKeyEnabled,
      customMidiCommandKey: customMidiCommandKey,
      midiCcBindings: Map.of(midiCcBindings),
      lastScoreId: activeScoreId,
      pieceStates: Map.of(_pieceStates),
      trainer: trainer.toSnapshot(),
    );
  }

  void _schedulePersist() {
    final storage = this.storage;
    if (storage == null || _restoring || _disposed) return;
    storage.scheduleSave(buildSnapshot());
  }

  void setWorkspace(StudioWorkspace value) {
    if (workspace == value) return;
    if (workspace == StudioWorkspace.scores) {
      _cancelPlaybackTimers();
      if (!playbackPaused) playbackPaused = true;
    }
    stopAllSounding();
    if (_sustainSources.isNotEmpty) {
      _sustainSources.clear();
      unawaited(soundfont.setSustainPedal(false));
    }
    if (workspace == StudioWorkspace.trainer) {
      trainer.pauseTimers();
    }
    cancelMidiLearning();
    update(() {
      _clearPressedKeys();
      lastWrongNote = null;
      workspace = value;
    });
  }

  @override
  void dispose() {
    if (storage != null && !_restoring) {
      storage!.scheduleSave(buildSnapshot(), debounce: Duration.zero);
    }
    _preferences?.removeListener(_preferencesChanged);
    _preferences = null;
    _cancelMidiModifier();
    _cancelPlaybackTimers();
    midiSubscription?.cancel();
    midiSetupSubscription?.cancel();
    playbackNotes.cancelAll();
    _midiOutput.stopAll();
    trainer.removeListener(_trainerChanged);
    trainer.dispose();
    soundfont.removeListener(_soundfontChanged);
    unawaited(soundfont.close());
    _disposed = true;
    super.dispose();
  }

  Future<void> initMidi() async {
    midiSubscription = midiCommand.onMidiDataReceived?.listen((packet) {
      handleMidiBytes(packet.data, deviceId: packet.device.id);
    });
    midiSetupSubscription = midiCommand.onMidiSetupChanged?.listen((_) {
      refreshMidiDevices();
    });
    await refreshMidiDevices();
  }

  Future<void> refreshMidiDevices() async {
    final request = ++_midiRefreshRequest;
    final outputRefresh = _refreshMidiOutput(request);
    try {
      final discovered = await midiCommand.devices ?? [];
      await outputRefresh;
      if (!mounted || request != _midiRefreshRequest) return;
      final devices = discovered
          .where((device) => !_isOwnMidiInput(device))
          .toList();
      final connectedIds = devices
          .where((device) => device.connected)
          .map((device) => device.id)
          .toSet();
      // MIDI packets may come from several devices. Clean up only devices
      // whose connection disappeared, including devices not selected in the UI.
      final knownDeviceIds = {
        ...midiDecoders.keys,
        ..._pressedBySource.keys.whereType<(String, int)>().map(
          (source) => source.$1,
        ),
        ..._sustainSources.whereType<(String, int)>().map(
          (source) => source.$1,
        ),
      };
      for (final deviceId in knownDeviceIds) {
        if (!connectedIds.contains(deviceId)) _releaseMidiDevice(deviceId);
      }
      update(() {
        midiDevices = devices;
        midiError = null;
        if (!connectedIds.contains(connectedDevice?.id)) connectedDevice = null;
      });
      if (connectedDevice == null &&
          (_preferredMidiDeviceId != null ||
              _preferredMidiDeviceName != null)) {
        final preferred =
            devices
                .where((d) => d.id == _preferredMidiDeviceId)
                .firstOrNull ??
            devices
                .where((d) => d.name == _preferredMidiDeviceName)
                .firstOrNull;
        if (preferred != null) {
          unawaited(connectMidiDevice(preferred));
        }
      }
    } catch (error) {
      if (!mounted || request != _midiRefreshRequest) return;
      update(() {
        midiError = L10n.midiFailed(error);
        status = midiError;
      });
    }
  }

  Future<void> _refreshMidiOutput(int request) async {
    try {
      final id = await _midiOutput.querySourceId();
      if (!mounted || request != _midiRefreshRequest) return;
      final wasAvailable = midiOutputAvailable;
      _midiOutput.useSource(id);
      if (wasAvailable != midiOutputAvailable) notifyListeners();
    } on PlatformException catch (error) {
      if (!mounted || request != _midiRefreshRequest) return;
      update(() {
        _midiOutput.useSource(null);
        midiError = L10n.midiFailed(error);
      });
    }
  }

  bool _isOwnMidiInput(MidiDevice device) =>
      device.type == 'virtual' && _midiOutput.isOwnInput(device.id);

  Future<void> connectMidiDevice(MidiDevice device) async {
    if (_isOwnMidiInput(device)) return;
    try {
      await midiCommand.connectToDevice(device);
      if (!mounted) return;
      // A device snapshot started before connection completed is stale.
      _midiRefreshRequest++;
      midiDecoders.remove(device.id);
      update(() {
        connectedDevice = device;
        _preferredMidiDeviceId = device.id;
        _preferredMidiDeviceName = device.name;
        midiError = null;
        status = L10n.midiConnected(device.name);
      });
    } catch (error) {
      if (!mounted) return;
      update(() {
        midiError = L10n.midiFailed(error);
        status = midiError;
      });
    }
  }

  void _releaseMidiDevice(String deviceId) {
    midiDecoders.remove(deviceId);
    _lastCcValues.removeWhere((key, _) => key.$1 == deviceId);
    if (_midiModifierSource != null && _midiModifierSource!.$1 == deviceId) {
      _cancelMidiModifier(notify: true);
    }
    for (final source in _pressedBySource.keys.toList()) {
      if (source is! (String, int) || source.$1 != deviceId) continue;
      for (final note in _pressedBySource[source]!.toList()) {
        _releaseNote(note, source);
      }
    }
    for (final source in _sustainSources.toList()) {
      if (source is (String, int) && source.$1 == deviceId) {
        _setSustainPedal(false, source);
      }
    }
  }

  void setMidiCommandKeyEnabled(bool value) {
    if (midiCommandKeyEnabled == value) return;
    if (!value) {
      _cancelMidiModifier();
      learningMidiCommandKey = false;
    }
    update(() => midiCommandKeyEnabled = value);
  }

  void startLearningMidiCommandKey() {
    update(() {
      learningMidiCommandKey = true;
      learningMidiCcAction = null;
    });
  }

  void resetMidiCommandKeyToAuto() {
    update(() {
      customMidiCommandKey = null;
      learningMidiCommandKey = false;
    });
  }

  void setCustomMidiCommandKey(int? midi) {
    update(() {
      customMidiCommandKey = midi?.clamp(21, 108).toInt();
      learningMidiCommandKey = false;
    });
  }

  void startLearningMidiCc(MidiTransportAction action) {
    update(() {
      learningMidiCcAction = action;
      learningMidiCommandKey = false;
    });
  }

  void clearMidiCcBinding(MidiTransportAction action) {
    if (!midiCcBindings.containsKey(action)) return;
    update(() => midiCcBindings.remove(action));
  }

  void setMidiCcBinding(MidiTransportAction action, int cc) {
    if (cc < 0 || cc > 127 || cc == 64) return;
    update(() {
      midiCcBindings.removeWhere((_, boundCc) => boundCc == cc);
      midiCcBindings[action] = cc;
      learningMidiCcAction = null;
    });
  }

  void cancelMidiLearning() {
    if (!learningMidiCommandKey && learningMidiCcAction == null) return;
    update(() {
      learningMidiCommandKey = false;
      learningMidiCcAction = null;
    });
  }

  void triggerMidiTransportAction(MidiTransportAction action) {
    if (!mounted) return;
    switch (action) {
      case MidiTransportAction.restart:
        if (workspace == StudioWorkspace.trainer) {
          trainer.nextNote();
          return;
        }
        if (hasLoop) {
          final first =
              _firstEventInMeasures(loopStartMeasure!, loopEndMeasure!) ?? 0;
          seekToEvent(first);
        } else {
          seekToEvent(0);
        }
      case MidiTransportAction.slower:
        final next = (tempo - 5).clamp(20.0, 300.0);
        update(() {
          tempo = next;
          status = '${tempo.round()} BPM';
        });
      case MidiTransportAction.faster:
        final next = (tempo + 5).clamp(20.0, 300.0);
        update(() {
          tempo = next;
          status = '${tempo.round()} BPM';
        });
      case MidiTransportAction.toggleListen:
        if (workspace == StudioWorkspace.trainer) {
          trainer.toggleReveal();
          return;
        }
        if (mode == PracticeMode.play) {
          setMode(PracticeMode.wait);
          if (hasLoop) {
            final first =
                _firstEventInMeasures(loopStartMeasure!, loopEndMeasure!) ?? 0;
            seekToEvent(first, preservePlayback: false);
          }
        } else if (flowModeEnabled) {
          togglePlayback();
        } else {
          setMode(PracticeMode.play);
        }
      case MidiTransportAction.cycleHand:
        final nextHand = switch (handSelection) {
          HandSelection.both => HandSelection.right,
          HandSelection.right => HandSelection.left,
          HandSelection.left => HandSelection.both,
        };
        setHandSelection(nextHand);
      case MidiTransportAction.toggleLoop:
        toggleLoop(2);
      case MidiTransportAction.toggleMetronome:
        setMetronomeEnabled(!metronomeEnabled);
    }
  }

  bool _isNoteCurrentlyRequired(int midi) {
    if (workspace == StudioWorkspace.trainer) {
      if (trainer.calibrationStep != TrainerCalibrationStep.idle) return true;
      return trainer.currentNote?.pitch.midiNumber == midi;
    }
    return mode == PracticeMode.wait &&
        piece != null &&
        !completed &&
        currentTargetNotes.contains(midi);
  }

  bool _handleMidiCommandNoteOn(
    int midi,
    int velocity,
    (String, int) source,
  ) {
    if (learningMidiCommandKey) {
      setCustomMidiCommandKey(midi);
      return true;
    }
    if (!midiCommandKeyEnabled ||
        trainer.calibrationStep != TrainerCalibrationStep.idle) {
      return false;
    }
    final cmdKey = effectiveMidiCommandKey;
    if (_midiModifierSource != null) {
      if (midi == _midiModifierMidi && source == _midiModifierSource) {
        return true;
      }
      final action = MidiTransportAction.fromPitchClass(midi % 12);
      if (action != null && midi != _midiModifierMidi) {
        _midiModifierHoldTimer?.cancel();
        _midiModifierHoldTimer = null;
        _midiModifierTriggeredAction = true;
        if (!midiCommandOverlayActive) {
          midiCommandOverlayActive = true;
          notifyListeners();
        }
        triggerMidiTransportAction(action);
        return true;
      }
      return false;
    }
    if (midi == cmdKey && !_isNoteCurrentlyRequired(midi)) {
      _midiModifierSource = source;
      _midiModifierMidi = midi;
      _midiModifierVelocity = velocity;
      _midiModifierTriggeredAction = false;
      _midiModifierHoldTimer?.cancel();
      _midiModifierHoldTimer = Timer(const Duration(milliseconds: 220), () {
        if (!mounted || _midiModifierSource != source) return;
        update(() => midiCommandOverlayActive = true);
      });
      return true;
    }
    return false;
  }

  bool _handleMidiCommandNoteOff(int midi, (String, int) source) {
    if (_midiModifierSource == null) return false;
    if (source == _midiModifierSource && midi == _midiModifierMidi) {
      final triggered = _midiModifierTriggeredAction;
      final overlayShown = midiCommandOverlayActive;
      final tapVelocity = _midiModifierVelocity;
      _cancelMidiModifier(notify: true);
      if (!triggered && !overlayShown) {
        // Brief standalone tap on the command key still sounds in free play.
        _pressNote(midi, tapVelocity, source);
        Timer(const Duration(milliseconds: 140), () {
          if (mounted) _releaseNote(midi, source);
        });
      }
      return true;
    }
    if (!_pressedBySource.containsKey(source) ||
        !_pressedBySource[source]!.contains(midi)) {
      return true;
    }
    return false;
  }

  void _handleMidiControlChange(
    int cc,
    int value,
    (String, int) source,
  ) {
    final key = (source.$1, source.$2, cc);
    final previous = _lastCcValues[key] ?? 0;
    _lastCcValues[key] = value;
    if (learningMidiCcAction != null && value >= 64) {
      setMidiCcBinding(learningMidiCcAction!, cc);
      return;
    }
    if (previous < 64 && value >= 64) {
      for (final entry in midiCcBindings.entries) {
        if (entry.value == cc) {
          triggerMidiTransportAction(entry.key);
          break;
        }
      }
    }
  }

  void handleMidiBytes(Uint8List data, {required String deviceId}) {
    if (!mounted || _midiOutput.isOwnInput(deviceId)) return;
    final decoder = midiDecoders.putIfAbsent(
      deviceId,
      () => MidiDecoder(includeControlChanges: true),
    );
    for (final message in decoder.add(data)) {
      final source = (deviceId, message.channel);
      switch (message.type) {
        case MidiMessageType.noteOn:
          if (_handleMidiCommandNoteOn(message.data1, message.data2, source)) {
            continue;
          }
          _pressNote(message.data1, message.data2, source);
        case MidiMessageType.noteOff:
          if (_handleMidiCommandNoteOff(message.data1, source)) {
            continue;
          }
          _releaseNote(message.data1, source);
        case MidiMessageType.sustain:
          _setSustainPedal(message.data2 >= 64, source);
        case MidiMessageType.controlChange:
          _handleMidiControlChange(message.data1, message.data2, source);
      }
    }
  }

  void _applyLoadedPiece(
    Piece piece, {
    required String scoreId,
    StoredPieceState? savedState,
    String? cachedFileName,
    String? assetPath,
  }) {
    final maxEvent = math.max(0, piece.events.length - 1);
    final maxMeasure = math.max(0, piece.scoreMeasures.length - 1);
    final hand = savedState?.handSelection ?? handSelection;
    final initialIndex = savedState != null
        ? savedState.eventIndex.clamp(0, maxEvent).toInt()
        : (_nextEventIndexForHandForPiece(piece, 0, hand) ?? 0);
    int? restoredLoopStart;
    int? restoredLoopEnd;
    if (savedState?.loopStartMeasure != null &&
        savedState?.loopEndMeasure != null &&
        piece.scoreMeasures.isNotEmpty) {
      final a = savedState!.loopStartMeasure!.clamp(0, maxMeasure).toInt();
      final b = savedState.loopEndMeasure!.clamp(0, maxMeasure).toInt();
      restoredLoopStart = math.min(a, b);
      restoredLoopEnd = math.max(a, b);
    }
    activeScoreId = scoreId;
    handSelection = hand;
    this.piece = piece;
    eventIndex = initialIndex;
    completed = false;
    _clearPressedKeys();
    _flowSatisfiedNotes.clear();
    resetSessionStats();
    _resetLoopProgress();
    loopStartMeasure = restoredLoopStart;
    loopEndMeasure = restoredLoopEnd;
    mode = PracticeMode.wait;
    playbackPaused = true;
    tempo = savedState?.tempo ?? piece.tempo?.toDouble() ?? tempo;
    status = L10n.opened(piece.title);
    if (cachedFileName != null || assetPath != null) {
      final prev = _pieceStates[scoreId];
      _pieceStates[scoreId] = StoredPieceState(
        scoreId: scoreId,
        title: piece.title,
        composer: piece.composer,
        cachedFileName: cachedFileName ?? prev?.cachedFileName,
        assetPath: assetPath ?? prev?.assetPath,
        eventIndex: eventIndex,
        measureNumber: piece.scoreMeasures.isEmpty
            ? 1
            : piece.measureIndexForEvent(eventIndex).clamp(0, maxMeasure) + 1,
        tempo: tempo,
        handSelection: handSelection,
        loopStartMeasure: loopStartMeasure,
        loopEndMeasure: loopEndMeasure,
        selectedPartId: piece.selectedPartId,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
    }
  }

  Future<void> loadAssetPiece(
    String assetPath, {
    StoredPieceState? restoreState,
  }) async {
    final request = ++pieceLoadRequest;
    update(() {
      pieceLoading = true;
      documentError = null;
    });
    try {
      final data = await rootBundle.load(assetPath);
      if (!mounted || request != pieceLoadRequest) return;
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final scoreId = 'asset:$assetPath';
      final saved = restoreState ?? _pieceStates[scoreId];
      final fallback = assetPath.split('/').last;
      final piece = MxlParser.parse(
        bytes,
        fallback,
        selectedPartId: saved?.selectedPartId,
      );
      if (!mounted || request != pieceLoadRequest) return;
      _cancelPlaybackTimers();
      stopAllSounding();
      update(() {
        activeMidiFile = null;
        _activeMxlBytes = bytes;
        _activeMxlName = fallback;
        _applyLoadedPiece(
          piece,
          scoreId: scoreId,
          savedState: saved,
          assetPath: assetPath,
        );
      });
    } catch (error) {
      if (!mounted || request != pieceLoadRequest) return;
      update(() {
        documentError = L10n.failedToOpenExample(error);
        status = documentError;
      });
    } finally {
      if (mounted && request == pieceLoadRequest) {
        update(() => pieceLoading = false);
      }
    }
  }

  int? _nextEventIndexForHandForPiece(
    Piece piece,
    int startIndex, [
    HandSelection? hand,
  ]) {
    for (var i = math.max(0, startIndex); i < piece.events.length; i++) {
      if (piece.events[i].noteDetails.any(
        (d) => matchesSelectedHand(d, hand),
      )) {
        return i;
      }
    }
    return null;
  }

  Future<void> pickMxlFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mxl', 'xml', 'musicxml', 'mid', 'midi'],
      );
      final file = result?.files.single;
      final path = file?.path;
      if (!mounted || file == null || path == null) return;
      await loadScoreFile(path, displayName: file.name);
    } catch (error) {
      if (!mounted) return;
      update(() {
        documentError = L10n.failedToReadFile(error);
        status = documentError;
      });
    }
  }

  void _replaceArrangedPiece(Piece Function() buildUpdated) {
    _cancelPlaybackTimers();
    stopAllSounding();
    final current = piece;
    final currentMeasure = current == null || current.scoreMeasures.isEmpty
        ? 0
        : current
              .measureIndexForEvent(eventIndex)
              .clamp(0, current.scoreMeasures.length - 1);
    final updatedPiece = buildUpdated();
    final maxM = math.max(0, updatedPiece.scoreMeasures.length - 1);
    update(() {
      _clearPressedKeys();
      _flowSatisfiedNotes.clear();
      playbackKeys.clear();
      completed = false;
      mode = PracticeMode.wait;
      playbackPaused = true;
      piece = updatedPiece;
      if (loopStartMeasure != null && loopEndMeasure != null) {
        loopStartMeasure = loopStartMeasure!.clamp(0, maxM).toInt();
        loopEndMeasure = loopEndMeasure!
            .clamp(loopStartMeasure!, maxM)
            .toInt();
      }
      eventIndex =
          _firstEventInMeasures(currentMeasure.clamp(0, maxM).toInt(), maxM) ??
          0;
    });
  }

  void updateMidiImportConfig(MidiImportConfig nextConfig) {
    final midiFile = activeMidiFile;
    if (midiFile == null) return;
    _replaceArrangedPiece(() => midiFile.buildPiece(config: nextConfig));
  }

  void selectScorePart(String partId) {
    final current = piece;
    if (current == null || current.selectedPartId == partId) return;
    final xmlBytes =
        _activeMxlBytes ??
        (current.rawXml.isNotEmpty
            ? Uint8List.fromList(utf8.encode(current.rawXml))
            : null);
    if (xmlBytes == null) return;
    _replaceArrangedPiece(
      () => MxlParser.parse(
        xmlBytes,
        _activeMxlName ?? current.title,
        selectedPartId: partId,
      ),
    );
  }

  Future<void> openRecentScore(StoredPieceState entry) async {
    final storage = this.storage;
    if (storage == null || entry.cachedFileName == null) return;
    final file = storage.cachedScoreFile(entry.cachedFileName!);
    await loadScoreFile(
      file.path,
      displayName: entry.title,
      existingScoreId: entry.scoreId,
      existingCachedFileName: entry.cachedFileName,
      restoreState: entry,
    );
  }

  void removeRecentScore(String scoreId) {
    final removed = _pieceStates.remove(scoreId);
    if (removed == null) return;
    final storage = this.storage;
    if (storage != null) {
      final activeFiles = _pieceStates.values
          .map((s) => s.cachedFileName)
          .whereType<String>();
      storage.pruneCachedScoresSync(activeFiles);
    }
    update(() {});
  }

  Future<void> loadScoreFile(
    String path, {
    String? displayName,
    String? existingScoreId,
    String? existingCachedFileName,
    StoredPieceState? restoreState,
  }) async {
    final request = ++pieceLoadRequest;
    update(() {
      pieceLoading = true;
      documentError = null;
    });
    try {
      final bytes = await File(path).readAsBytes();
      if (!mounted || request != pieceLoadRequest) return;
      final fallback = displayName ?? path.split(RegExp(r'[/\\]')).last;
      final isMidi =
          MidiFileParser.isMidiFileName(fallback) ||
          MidiFileParser.isMidiFileName(path) ||
          MidiFileParser.hasMidiHeader(bytes);
      ParsedMidiFile? parsedMidi;
      Piece? initialXmlPiece;
      final knownSaved =
          restoreState ??
          (existingScoreId != null ? _pieceStates[existingScoreId] : null);
      if (isMidi) {
        parsedMidi = MidiFileParser.parseFile(bytes, fallback);
      } else {
        // Validate MusicXML before caching and reuse parsed result when part matches.
        initialXmlPiece = MxlParser.parse(
          bytes,
          fallback,
          selectedPartId: knownSaved?.selectedPartId,
        );
      }
      String scoreId = existingScoreId ?? 'path:$path';
      String? cachedFileName = existingCachedFileName;
      if (storage != null && cachedFileName == null) {
        final cached = storage!.cacheUserScoreSync(
          bytes: bytes,
          originalFileName: fallback,
        );
        scoreId = cached.$1;
        cachedFileName = cached.$2;
      }
      final saved = restoreState ?? _pieceStates[scoreId];
      final piece = parsedMidi != null
          ? parsedMidi.buildPiece(config: saved?.midiImportConfig)
          : (saved?.selectedPartId != null &&
                    saved!.selectedPartId != initialXmlPiece!.selectedPartId
                ? MxlParser.parse(
                    bytes,
                    fallback,
                    selectedPartId: saved.selectedPartId,
                  )
                : initialXmlPiece!);
      _cancelPlaybackTimers();
      stopAllSounding();
      update(() {
        activeMidiFile = parsedMidi;
        _activeMxlBytes = parsedMidi == null ? bytes : null;
        _activeMxlName = parsedMidi == null ? fallback : null;
        _applyLoadedPiece(
          piece,
          scoreId: scoreId,
          savedState: saved,
          cachedFileName: cachedFileName,
        );
      });
      if (storage != null) {
        final activeFiles = _pieceStates.values
            .where((s) => s.isUserFile)
            .toList()
          ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
        storage!.pruneCachedScoresSync(
          activeFiles
              .take(StudioStorage.maxCachedUserScores)
              .map((s) => s.cachedFileName!),
        );
      }
    } catch (error) {
      if (!mounted || request != pieceLoadRequest) return;
      update(() {
        documentError = L10n.failedToReadFile(error);
        status = documentError;
      });
    } finally {
      if (mounted && request == pieceLoadRequest) {
        update(() => pieceLoading = false);
      }
    }
  }

  Future<void> openDroppedFile(String path) async {
    if (!mounted) return;
    final lower = path.toLowerCase();
    if (lower.endsWith('.sf2')) {
      if (!soundfontEnabled) await setSoundfontEnabled(true);
      await soundfont.selectSoundfontFile(path);
      return;
    }
    if (lower.endsWith('.mxl') ||
        lower.endsWith('.xml') ||
        lower.endsWith('.musicxml') ||
        lower.endsWith('.mid') ||
        lower.endsWith('.midi')) {
      final before = piece;
      await loadScoreFile(path);
      if (mounted &&
          workspace == StudioWorkspace.trainer &&
          piece != null &&
          piece != before) {
        setWorkspace(StudioWorkspace.scores);
      }
    }
  }

  Future<void> pickSoundfontFile() => soundfont.pickSoundfontFile();
  Future<void> setSoundfontEnabled(bool enabled) =>
      soundfont.setSoundfontEnabled(enabled);
  Future<void> playSound(int midi, int velocity) {
    if (!mounted) return Future.value();
    _midiOutput.noteOn(midi, velocity, pedalDown: _sustainSources.isNotEmpty);
    return soundfont.playSound(midi, velocity);
  }

  Future<void> stopSound(int midi) {
    if (!mounted) return Future.value();
    _midiOutput.noteOff(midi);
    return soundfont.stopSound(midi);
  }

  Future<void> setSustainPedal(bool down) =>
      _setSustainPedal(down, _NoteSource.onScreen);

  Future<void> _setSustainPedal(bool down, Object source) async {
    if (!mounted) return;
    final wasDown = _sustainSources.isNotEmpty;
    if (down) {
      _sustainSources.add(source);
    } else {
      _sustainSources.remove(source);
    }
    final isDown = _sustainSources.isNotEmpty;
    if (wasDown != isDown) {
      _midiOutput.sustain(isDown);
      await soundfont.setSustainPedal(isDown);
    }
  }

  void pressComputerKey(int midi, {int velocity = 104}) {
    if (!qwertyEnabled) return;
    _pressNote(midi, velocity, _NoteSource.computerKeyboard);
  }

  void releaseComputerKey(int midi) {
    _releaseNote(midi, _NoteSource.computerKeyboard);
  }

  void releaseAllComputerKeys() {
    final held = _pressedBySource[_NoteSource.computerKeyboard]?.toList();
    if (held == null) return;
    for (final note in held) {
      _releaseNote(note, _NoteSource.computerKeyboard);
    }
  }

  void setQwertyEnabled(bool value) {
    if (qwertyEnabled == value) return;
    if (!value) releaseAllComputerKeys();
    update(() => qwertyEnabled = value);
  }

  void shiftQwertyOctave(int delta) {
    final next = (qwertyOctave + delta).clamp(0, 7);
    if (next == qwertyOctave) return;
    releaseAllComputerKeys();
    update(() => qwertyOctave = next);
  }

  void pressNote(int midi, {int velocity = 100, bool sourceIsMidi = false}) {
    _pressNote(
      midi,
      velocity,
      sourceIsMidi ? _NoteSource.midi : _NoteSource.onScreen,
    );
  }

  Set<int> _peekNextFlowTargetNotes() {
    final piece = this.piece;
    if (piece == null || piece.events.isEmpty) return const {};
    int? nextIdx;
    final rawHasNext = eventIndex < piece.events.length - 1;
    final nextInLoop =
        rawHasNext &&
        (!hasLoop ||
            piece.events[eventIndex + 1].measureIndex <= loopEndMeasure!);
    if (nextInLoop) {
      nextIdx = eventIndex + 1;
    } else if (hasLoop) {
      nextIdx = _firstAnyEventInMeasures(loopStartMeasure!, loopEndMeasure!);
    }
    if (nextIdx == null || nextIdx < 0 || nextIdx >= piece.events.length) {
      return const {};
    }
    return targetNoteDetailsForEvent(
      piece.events[nextIdx],
    ).map((d) => d.midi).toSet();
  }

  void _pressNote(int midi, int velocity, Object source) {
    if (!mounted || midi < 21 || midi > 108) return;
    final alreadyHeld = pressedKeys.contains(midi);
    if (!_pressedBySource.putIfAbsent(source, () => <int>{}).add(midi)) {
      return;
    }
    if (alreadyHeld) {
      return;
    }
    if (workspace == StudioWorkspace.trainer) {
      playSound(midi, velocity);
      final accepted = trainer.handleNoteInput(midi);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (accepted == true) {
        _recentlySolvedNotes
          ..clear()
          ..add(midi);
        _lastSolvedAtMs = nowMs;
      }
      final benignRebound =
          accepted == false &&
          _recentlySolvedNotes.contains(midi) &&
          (nowMs - _lastSolvedAtMs) <= 180;
      update(() {
        pressedKeys.add(midi);
        if (accepted == false && !benignRebound) {
          wrongPressedKeys.add(midi);
          lastWrongNote = midi;
          wrongNoteSequence++;
        } else {
          wrongPressedKeys.remove(midi);
          if (accepted == true) lastWrongNote = null;
        }
      });
      return;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final waitingForTarget =
        mode == PracticeMode.wait &&
        piece != null &&
        !completed &&
        (currentTargetNotes.isNotEmpty || isFlowActive);
    final isTarget = waitingForTarget && currentTargetNotes.contains(midi);
    final isFlowEarlyTarget =
        isFlowActive &&
        waitingForTarget &&
        !isTarget &&
        _peekNextFlowTargetNotes().contains(midi);
    final isFlowLateGrace =
        isFlowActive &&
        waitingForTarget &&
        !isTarget &&
        !isFlowEarlyTarget &&
        _lastFlowTargetNotes.contains(midi) &&
        (nowMs - _lastFlowStepAdvanceAtMs) <= 180;
    final isWaitSolvedRebound =
        !isFlowActive &&
        waitingForTarget &&
        !isTarget &&
        _recentlySolvedNotes.contains(midi) &&
        (nowMs - _lastSolvedAtMs) <= 180;
    final isOtherHandScoreNote =
        waitingForTarget &&
        !isTarget &&
        handSelection != HandSelection.both &&
        (currentEvent?.notes.contains(midi) ?? false);
    final isWrong =
        waitingForTarget &&
        !isTarget &&
        !isFlowEarlyTarget &&
        !isFlowLateGrace &&
        !isWaitSolvedRebound &&
        !isOtherHandScoreNote;
    update(() {
      pressedKeys.add(midi);
      if (isWrong) {
        wrongPressedKeys.add(midi);
        lastWrongNote = midi;
        wrongNoteSequence++;
        wrongAttacks++;
        _currentLoopPassHadMistake = true;
        cleanLoopStreak = 0;
        final measureIdx = currentEvent?.measureIndex;
        if (measureIdx != null) {
          measureMistakes[measureIdx] = (measureMistakes[measureIdx] ?? 0) + 1;
        }
      } else if (isTarget || isFlowEarlyTarget) {
        wrongPressedKeys.remove(midi);
        correctAttacks++;
        if (isFlowActive) {
          if (isTarget) {
            _flowSatisfiedNotes.add(midi);
          } else {
            _flowEarlyNextNotes.add(midi);
          }
        }
      } else {
        wrongPressedKeys.remove(midi);
      }
    });
    playSound(midi, velocity);
    if (isFlowActive) return;
    if (waitingForTarget && metronomeEnabled && _metronomeTimer == null) {
      _startWaitMetronome();
    }
    if (isTarget) {
      _eventAttacks.add(midi);
      advanceIfCurrentEventSolved();
    }
  }

  void releaseNote(int midi, {bool sourceIsMidi = false}) {
    _releaseNote(midi, sourceIsMidi ? _NoteSource.midi : _NoteSource.onScreen);
  }

  void _releaseNote(int midi, Object source) {
    if (!mounted) return;
    final notes = _pressedBySource[source];
    if (notes == null || !notes.remove(midi)) return;
    if (notes.isEmpty) _pressedBySource.remove(source);
    if (_pressedBySource.values.any((notes) => notes.contains(midi))) return;
    update(() {
      pressedKeys.remove(midi);
      wrongPressedKeys.remove(midi);
    });
    if (!playbackKeys.contains(midi)) stopSound(midi);
  }

  void _clearPressedKeys() {
    pressedKeys.clear();
    wrongPressedKeys.clear();
    _pressedBySource.clear();
    _eventAttacks.clear();
    _recentlySolvedNotes.clear();
    _lastSolvedAtMs = 0;
    _flowEarlyNextNotes.clear();
    _lastFlowTargetNotes = const {};
    _lastFlowStepAdvanceAtMs = 0;
  }

  Future<void> stopAllSounding() async {
    _cancelBackingTimers();
    playbackNotes.cancelAll();
    playbackKeys.clear();
    _midiOutput.stopAll();
    await soundfont.stopAllSounding();
  }

  void _playBackingNoteWithDuration(
    Piece piece,
    BackingMidiNote note,
    double tempoScale, {
    Duration delay = Duration.zero,
  }) {
    final durMs =
        (piece.secondsBetween(
                  note.tick,
                  note.tick + note.durationDivisions,
                  tempoScale: tempoScale,
                ) *
                1000)
            .clamp(90.0, 4000.0)
            .round();
    void trigger() {
      if (!mounted) return;
      unawaited(
        soundfont.playBackingNote(
          midi: note.midi,
          velocity: note.velocity,
          program: note.program,
          isPercussion: note.isPercussion,
        ),
      );
      if (!note.isPercussion) {
        late final Timer offTimer;
        offTimer = Timer(Duration(milliseconds: durMs), () {
          _backingTimers.remove(offTimer);
          if (!mounted) return;
          unawaited(
            soundfont.stopBackingNote(
              midi: note.midi,
              program: note.program,
              isPercussion: false,
            ),
          );
        });
        _backingTimers.add(offTimer);
      }
    }

    if (delay <= Duration.zero) {
      trigger();
    } else {
      late final Timer delayTimer;
      delayTimer = Timer(delay, () {
        _backingTimers.remove(delayTimer);
        trigger();
      });
      _backingTimers.add(delayTimer);
    }
  }

  void _scheduleBackingWindow(
    Piece piece,
    int fromTick,
    int toTick,
    double tempoScale,
  ) {
    if (piece.backingNotes.isEmpty || toTick <= fromTick) return;
    for (final b in piece.backingNotes) {
      if (b.tick < fromTick) continue;
      if (b.tick >= toTick) break;
      if (hasLoop &&
          (b.measureIndex < loopStartMeasure! ||
              b.measureIndex > loopEndMeasure!)) {
        continue;
      }
      final delayMicros = b.tick == fromTick
          ? 0
          : (piece.secondsBetween(fromTick, b.tick, tempoScale: tempoScale) *
                    1000000)
                .round();
      _playBackingNoteWithDuration(
        piece,
        b,
        tempoScale,
        delay: Duration(microseconds: math.max(0, delayMicros)),
      );
    }
  }

  void _playSimultaneousBacking(Piece piece, int tick) {
    if (piece.backingNotes.isEmpty) return;
    final tempoScale = tempo / (piece.tempo ?? 72);
    for (final b in piece.backingNotes) {
      if (b.tick < tick) continue;
      if (b.tick > tick) break;
      _playBackingNoteWithDuration(piece, b, tempoScale);
    }
  }

  void _playSimultaneousAccompaniment(Piece piece, PracticeEvent event) {
    final accompaniment = event.noteDetails.where(
      (detail) => !matchesSelectedHand(detail),
    );
    if (accompaniment.isEmpty) return;
    final tempoScale = tempo / (piece.tempo ?? 72);
    final midiToDuration = <int, int>{};
    for (final detail in accompaniment) {
      midiToDuration[detail.midi] = math.max(
        midiToDuration[detail.midi] ?? 0,
        detail.durationDivisions,
      );
    }
    for (final entry in midiToDuration.entries) {
      if (pressedKeys.contains(entry.key)) continue;
      final durationMs =
          (piece.secondsBetween(
                    event.tick,
                    event.tick + entry.value,
                    tempoScale: tempoScale,
                  ) *
                  1000)
              .clamp(120.0, 2500.0)
              .round();
      playbackNotes.play(entry.key, Duration(milliseconds: durationMs));
    }
  }

  void _playFlowAccompaniment(
    Piece piece,
    PracticeEvent event,
    double tempoScale,
  ) {
    final accompaniment = event.noteDetails.where(
      (detail) => !matchesSelectedHand(detail),
    );
    if (accompaniment.isEmpty) return;
    final midiToDuration = <int, int>{};
    for (final detail in accompaniment) {
      midiToDuration[detail.midi] = math.max(
        midiToDuration[detail.midi] ?? 0,
        detail.durationDivisions,
      );
    }
    for (final entry in midiToDuration.entries) {
      if (pressedKeys.contains(entry.key)) continue;
      final durationMs =
          (piece.secondsBetween(
                    event.tick,
                    event.tick + entry.value,
                    tempoScale: tempoScale,
                  ) *
                  1000)
              .clamp(1.0, double.maxFinite)
              .round();
      playbackNotes.play(entry.key, Duration(milliseconds: durationMs));
    }
  }

  void advanceIfCurrentEventSolved() {
    final target = currentEvent;
    final piece = this.piece;
    if (target == null || piece == null || completed) return;
    final requiredNotes = currentTargetNotes;
    if (requiredNotes.isEmpty) return;
    // Every untied pitch needs a new attack, including pitches shared with the
    // previous chord. Holding a key cannot satisfy a later repeated note.
    if (!requiredNotes.every(
      (midi) => pressedKeys.contains(midi) && _eventAttacks.contains(midi),
    )) {
      return;
    }
    _eventAttacks.clear();
    _recentlySolvedNotes
      ..clear()
      ..addAll(requiredNotes);
    _lastSolvedAtMs = DateTime.now().millisecondsSinceEpoch;
    playedMeasures.add(target.measureIndex);
    lastWrongNote = null;
    if (accompanimentEnabled && handSelection != HandSelection.both) {
      _playSimultaneousAccompaniment(piece, target);
    }
    _playSimultaneousBacking(piece, target.tick);
    final nextIndex = handSelection == HandSelection.both
        ? (eventIndex < piece.events.length - 1 ? eventIndex + 1 : null)
        : _nextEventIndexForHand(eventIndex + 1);
    if (hasLoop) {
      final nextInLoop =
          nextIndex != null &&
          piece.events[nextIndex].measureIndex >= loopStartMeasure! &&
          piece.events[nextIndex].measureIndex <= loopEndMeasure!;
      final wrapped = nextInLoop
          ? nextIndex
          : (_firstEventInMeasures(loopStartMeasure!, loopEndMeasure!) ??
                eventIndex);
      update(() {
        if (!nextInLoop) _completeLoopPassAndMaybeStepUp(piece);
        eventIndex = wrapped;
        wrongPressedKeys.removeAll(currentTargetNotes);
      });
      return;
    }
    if (nextIndex != null) {
      update(() {
        eventIndex = nextIndex;
        wrongPressedKeys.removeAll(currentTargetNotes);
      });
    } else {
      _metronomeTimer?.cancel();
      _metronomeTimer = null;
      update(() {
        completed = true;
        wrongPressedKeys.clear();
        status = L10n.doneMelodyFinished();
      });
    }
  }

  void setHandSelection(HandSelection value) {
    if (handSelection == value) return;
    final wasPlaying = mode == PracticeMode.play && !playbackPaused;
    final wasFlow = isFlowActive;
    _cancelPlaybackTimers();
    stopAllSounding();
    update(() {
      _eventAttacks.clear();
      _flowSatisfiedNotes.clear();
      _resetLoopProgress();
      lastWrongNote = null;
      wrongPressedKeys.clear();
      playbackKeys.clear();
      handSelection = value;
      if (completed) {
        resetSessionStats();
        completed = false;
        eventIndex = flowModeEnabled
            ? (hasLoop
                  ? (_firstAnyEventInMeasures(
                          loopStartMeasure!,
                          loopEndMeasure!,
                        ) ??
                        0)
                  : 0)
            : (_nextEventIndexForHand(0, value) ?? 0);
      } else if (mode == PracticeMode.wait &&
          !flowModeEnabled &&
          piece != null) {
        final next =
            _nextEventIndexForHand(eventIndex, value) ??
            _nextEventIndexForHand(0, value);
        if (next != null) eventIndex = next;
      }
    });
    if (wasPlaying) {
      _beginPlayback();
    } else if (wasFlow) {
      _beginFlowPractice();
    }
  }

  void setMetronomeEnabled(bool value) {
    if (metronomeEnabled == value) return;
    update(() => metronomeEnabled = value);
    _metronomeTimer?.cancel();
    _metronomeTimer = null;
    if (value &&
        !playbackPaused &&
        countInBeat == null &&
        (mode == PracticeMode.play || isFlowActive)) {
      _startMetronomeIfEnabled();
    }
  }

  void setCountInEnabled(bool value) {
    if (countInEnabled == value) return;
    update(() => countInEnabled = value);
  }

  void setMode(PracticeMode mode) {
    _cancelPlaybackTimers();
    stopAllSounding();
    update(() {
      _eventAttacks.clear();
      _flowSatisfiedNotes.clear();
      lastWrongNote = null;
      wrongPressedKeys.clear();
      if (completed && (mode == PracticeMode.play || this.mode == mode)) {
        if (mode == PracticeMode.wait) resetSessionStats();
        eventIndex = mode == PracticeMode.wait
            ? (_nextEventIndexForHand(0) ?? 0)
            : 0;
        completed = false;
      } else if (mode == PracticeMode.wait &&
          handSelection != HandSelection.both) {
        final next =
            _nextEventIndexForHand(eventIndex) ?? _nextEventIndexForHand(0);
        if (next != null) eventIndex = next;
      }
      this.mode = mode;
      playbackPaused = mode == PracticeMode.wait;
      playbackKeys.clear();
    });
    if (mode == PracticeMode.play) {
      _beginPlayback();
    }
  }

  void togglePlayback() {
    final piece = this.piece;
    if (piece == null || piece.events.isEmpty) return;
    if (mode != PracticeMode.play) {
      if (flowModeEnabled) {
        if (playbackPaused) {
          update(() {
            final firstAll = hasLoop
                ? (_firstAnyEventInMeasures(
                        loopStartMeasure!,
                        loopEndMeasure!,
                      ) ??
                      0)
                : 0;
            if (completed) {
              resetSessionStats();
              completed = false;
              eventIndex = firstAll;
            } else if (handSelection != HandSelection.both &&
                (accompanimentEnabled ||
                    metronomeEnabled ||
                    piece.backingNotes.isNotEmpty)) {
              final firstHuman = hasLoop
                  ? (_firstEventInMeasures(
                          loopStartMeasure!,
                          loopEndMeasure!,
                        ) ??
                        firstAll)
                  : (_nextEventIndexForHand(0) ?? 0);
              if (eventIndex == firstHuman && firstAll < firstHuman) {
                eventIndex = firstAll;
              }
            }
            _flowSatisfiedNotes.clear();
            playbackPaused = false;
            status = L10n.flowPracticeActive(tempo.round());
          });
          _beginFlowPractice();
        } else {
          _cancelPlaybackTimers();
          stopAllSounding();
          update(() {
            playbackPaused = true;
            _flowSatisfiedNotes.clear();
            playbackKeys.clear();
          });
        }
        return;
      }
      setMode(PracticeMode.play);
      return;
    }
    if (playbackPaused) {
      update(() => playbackPaused = false);
      _beginPlayback();
    } else {
      _cancelPlaybackTimers();
      stopAllSounding();
      update(() {
        playbackPaused = true;
        playbackKeys.clear();
      });
    }
  }

  void seekToEvent(int index, {bool preservePlayback = true}) {
    final piece = this.piece;
    if (piece == null || piece.events.isEmpty) return;
    final wasPlaying = mode == PracticeMode.play && !playbackPaused;
    final wasFlow = isFlowActive;
    _cancelPlaybackTimers();
    stopAllSounding();
    update(() {
      playbackKeys.clear();
      _clearPressedKeys();
      _flowSatisfiedNotes.clear();
      _resetLoopProgress();
      lastWrongNote = null;
      completed = false;
      var targetIndex = index.clamp(0, piece.events.length - 1);
      if (!preservePlayback) {
        mode = PracticeMode.wait;
        playbackPaused = true;
      }
      if (mode == PracticeMode.wait &&
          !flowModeEnabled &&
          handSelection != HandSelection.both) {
        targetIndex =
            _nextEventIndexForHand(targetIndex) ??
            _nextEventIndexForHand(0) ??
            targetIndex;
      }
      eventIndex = targetIndex;
    });
    if (preservePlayback && wasPlaying) {
      _beginPlayback();
    } else if (preservePlayback && wasFlow) {
      _beginFlowPractice();
    }
  }

  void changeVisibleMeasures(int delta, {int? maxMeasures}) {
    final upper = maxMeasures ?? 12;
    final next = (visibleMeasureCount + delta).clamp(1, upper).toInt();
    if (next == visibleMeasureCount) return;
    update(() {
      visibleMeasureCount = next;
    });
  }

  void setVisibleMeasures(int count, {int? maxMeasures}) {
    final upper = maxMeasures ?? 12;
    final next = count.clamp(1, upper).toInt();
    if (next == visibleMeasureCount) return;
    update(() {
      visibleMeasureCount = next;
    });
  }

  void clampVisibleMeasures(int maxAllowed) {
    final clamped = math.max(1, maxAllowed);
    if (visibleMeasureCount <= clamped) return;
    update(() {
      visibleMeasureCount = clamped;
    });
  }

  (int, int) _measureTimeSignature(Piece piece, int measureIndex) {
    final raw = piece.scoreMeasures.isEmpty
        ? piece.timeSignature
        : piece
              .scoreMeasures[measureIndex.clamp(
                0,
                piece.scoreMeasures.length - 1,
              )]
              .timeSignature;
    final parts = raw.split('/');
    if (parts.length != 2) return (4, 4);
    final beats = (int.tryParse(parts.first) ?? 4).clamp(1, 32);
    final beatUnit = (int.tryParse(parts.last) ?? 4).clamp(1, 64);
    return (beats, beatUnit);
  }

  void _beginPlayback() {
    final piece = this.piece;
    if (mode != PracticeMode.play ||
        playbackPaused ||
        piece == null ||
        piece.events.isEmpty) {
      return;
    }
    if (countInEnabled) {
      _scheduleCountInStep(1, forFlow: false);
    } else {
      _startMetronomeIfEnabled();
      schedulePlaybackStep(includeLeadIn: eventIndex == 0);
    }
  }

  void _beginFlowPractice() {
    final piece = this.piece;
    if (!isFlowActive || piece == null || piece.events.isEmpty) return;
    if (countInEnabled) {
      _scheduleCountInStep(1, forFlow: true);
    } else {
      _startMetronomeIfEnabled();
      scheduleFlowStep(includeLeadIn: eventIndex == 0);
    }
  }

  void _scheduleCountInStep(int beat, {required bool forFlow}) {
    final piece = this.piece;
    final active = forFlow
        ? isFlowActive
        : (mode == PracticeMode.play && !playbackPaused);
    if (!mounted || !active || piece == null || piece.events.isEmpty) {
      return;
    }
    final measureIdx = piece.measureIndexForEvent(eventIndex);
    final (beats, beatUnit) = _measureTimeSignature(piece, measureIdx);
    final beatTicks = math.max(1, (piece.divisions * 4 / beatUnit).round());
    final refTick = eventIndex == 0 ? 0 : (currentEvent?.tick ?? 0);
    final tempoScale = tempo / (piece.tempo ?? 72);
    final beatMicros =
        (piece.secondsBetween(
                  refTick,
                  refTick + beatTicks,
                  tempoScale: tempoScale,
                ) *
                1000000)
            .clamp(1000.0, double.maxFinite)
            .round();
    update(() {
      countInBeat = beat;
      countInTotalBeats = beats;
    });
    unawaited(soundfont.playMetronomeClick(accent: beat == 1));
    playTimer = Timer(Duration(microseconds: beatMicros), () {
      final stillActive = forFlow
          ? isFlowActive
          : (mode == PracticeMode.play && !playbackPaused);
      if (!mounted || !stillActive) return;
      if (beat < beats) {
        _scheduleCountInStep(beat + 1, forFlow: forFlow);
      } else {
        update(() {
          countInBeat = null;
          countInTotalBeats = 0;
        });
        _startMetronomeIfEnabled();
        if (forFlow) {
          scheduleFlowStep(includeLeadIn: eventIndex == 0);
        } else {
          schedulePlaybackStep(includeLeadIn: eventIndex == 0);
        }
      }
    });
  }

  void _startWaitMetronome() {
    _metronomeTimer?.cancel();
    _metronomeTimer = null;
    final piece = this.piece;
    if (!metronomeEnabled ||
        mode != PracticeMode.wait ||
        flowModeEnabled ||
        completed ||
        piece == null ||
        piece.events.isEmpty) {
      return;
    }
    var beatCounter = 0;
    void pulse() {
      if (!mounted ||
          !metronomeEnabled ||
          mode != PracticeMode.wait ||
          flowModeEnabled ||
          completed ||
          this.piece != piece) {
        return;
      }
      final measureIdx = piece.measureIndexForEvent(eventIndex);
      final (beats, beatUnit) = _measureTimeSignature(piece, measureIdx);
      final accent = (beatCounter % beats) == 0;
      beatCounter++;
      unawaited(soundfont.playMetronomeClick(accent: accent));
      final quarterSeconds = 60.0 / tempo.clamp(20.0, 300.0);
      final beatSeconds = quarterSeconds * (4.0 / beatUnit);
      final waitMicros = (beatSeconds * 1000000)
          .clamp(1000.0, double.maxFinite)
          .round();
      _metronomeTimer = Timer(Duration(microseconds: waitMicros), pulse);
    }

    pulse();
  }

  void _startMetronomeIfEnabled() {
    _metronomeTimer?.cancel();
    _metronomeTimer = null;
    final piece = this.piece;
    if (!metronomeEnabled ||
        playbackPaused ||
        (mode != PracticeMode.play && !isFlowActive) ||
        piece == null ||
        piece.events.isEmpty) {
      return;
    }
    final endTick = piece.events.fold<int>(
      piece.totalTicks,
      (end, item) => math.max(end, item.tick + item.durationDivisions),
    );
    final startTick = eventIndex == 0 ? 0 : (currentEvent?.tick ?? 0);

    void tickAt(int tick) {
      if (!mounted ||
          !metronomeEnabled ||
          playbackPaused ||
          (mode != PracticeMode.play && !isFlowActive) ||
          this.piece != piece) {
        return;
      }
      final measureIdx = piece.measureIndexForEvent(eventIndex);
      final (beats, beatUnit) = _measureTimeSignature(piece, measureIdx);
      final beatTicks = math.max(1, (piece.divisions * 4 / beatUnit).round());
      final accent = ((tick ~/ beatTicks) % beats) == 0;
      unawaited(soundfont.playMetronomeClick(accent: accent));
      final nextTick = tick + beatTicks;
      if (nextTick >= endTick && !hasLoop) return;
      final tempoScale = tempo / (piece.tempo ?? 72);
      final nextTargetTick = nextTick >= endTick && hasLoop
          ? startTick + beatTicks
          : nextTick;
      final waitMicros =
          (piece.secondsBetween(
                    tick,
                    math.max(tick + 1, nextTargetTick),
                    tempoScale: tempoScale,
                  ) *
                  1000000)
              .clamp(1000.0, double.maxFinite)
              .round();
      _metronomeTimer = Timer(
        Duration(microseconds: waitMicros),
        () => tickAt(nextTick >= endTick && hasLoop ? startTick : nextTick),
      );
    }

    tickAt(startTick);
  }

  void scheduleFlowStep({bool includeLeadIn = false}) {
    final piece = this.piece;
    final event = currentEvent;
    if (!isFlowActive || piece == null || event == null) return;

    final tempoScale = tempo / (piece.tempo ?? 72);
    final leadIn = includeLeadIn && event.tick > 0;
    final stepTick = leadIn ? 0 : event.tick;
    if (accompanimentEnabled && handSelection != HandSelection.both) {
      for (final grace
          in piece.gracesByStepTick[stepTick] ?? const <PlaybackGrace>[]) {
        final measure = grace.note.measureIndex;
        if (matchesSelectedHand(grace.note) ||
            (hasLoop &&
                (measure < loopStartMeasure! || measure > loopEndMeasure!))) {
          continue;
        }
        Duration elapsed(int from, int to) => Duration(
          microseconds:
              (piece.secondsBetween(from, to, tempoScale: tempoScale) *
                      1000000)
                  .round(),
        );
        playbackNotes.play(
          grace.note.midi,
          elapsed(grace.tick, grace.endTick),
          delay: elapsed(stepTick, grace.tick),
        );
      }
    }
    if (leadIn) {
      _scheduleBackingWindow(piece, 0, event.tick, tempoScale);
      playTimer = Timer(
        Duration(
          microseconds:
              (piece.secondsBetween(0, event.tick, tempoScale: tempoScale) *
                      1000000)
                  .round(),
        ),
        scheduleFlowStep,
      );
      return;
    }

    // Play full automatic accompaniment for the non-human hand in Flow mode.
    if (accompanimentEnabled && handSelection != HandSelection.both) {
      _playFlowAccompaniment(piece, event, tempoScale);
    }
    // Pre-satisfy any target keys struck just before the beat landed.
    _flowSatisfiedNotes.addAll(pressedKeys.intersection(currentTargetNotes));
    wrongPressedKeys.removeAll(currentTargetNotes);
    update(() {});

    final double stepDurationMs;
    final int windowEndTick;
    final rawHasNext = eventIndex < piece.events.length - 1;
    final nextInLoop =
        rawHasNext &&
        (!hasLoop ||
            piece.events[eventIndex + 1].measureIndex <= loopEndMeasure!);
    if (nextInLoop) {
      final nextEvent = piece.events[eventIndex + 1];
      windowEndTick = nextEvent.tick;
      stepDurationMs =
          (piece.secondsBetween(
                    event.tick,
                    nextEvent.tick,
                    tempoScale: tempoScale,
                  ) *
                  1000)
              .clamp(1.0, double.maxFinite);
    } else if (hasLoop && piece.scoreMeasures.isNotEmpty) {
      final loopEndIdx = loopEndMeasure!.clamp(
        0,
        piece.scoreMeasures.length - 1,
      );
      final measureEndTick = math.max(
        piece.scoreMeasures[loopEndIdx].endTick,
        event.tick +
            event.noteDetails.fold<int>(
              event.durationDivisions,
              (m, d) => math.max(m, d.durationDivisions),
            ),
      );
      windowEndTick = measureEndTick;
      stepDurationMs =
          (piece.secondsBetween(
                    event.tick,
                    measureEndTick,
                    tempoScale: tempoScale,
                  ) *
                  1000)
              .clamp(1.0, double.maxFinite);
    } else {
      final endTick = piece.events.fold<int>(
        piece.totalTicks,
        (end, item) => math.max(end, item.tick + item.durationDivisions),
      );
      windowEndTick = endTick;
      stepDurationMs =
          (piece.secondsBetween(event.tick, endTick, tempoScale: tempoScale) *
                  1000)
              .clamp(1.0, double.maxFinite);
    }
    _scheduleBackingWindow(piece, event.tick, windowEndTick, tempoScale);

    playTimer = Timer(Duration(milliseconds: stepDurationMs.round()), () {
      if (!mounted || !isFlowActive) return;
      final required = currentTargetNotes;
      final missing = required.difference(_flowSatisfiedNotes);
      update(() {
        if (required.isNotEmpty) {
          if (missing.isNotEmpty) {
            wrongAttacks += missing.length;
            measureMistakes[event.measureIndex] =
                (measureMistakes[event.measureIndex] ?? 0) + missing.length;
            _currentLoopPassHadMistake = true;
            cleanLoopStreak = 0;
          } else {
            playedMeasures.add(event.measureIndex);
          }
        } else {
          playedMeasures.add(event.measureIndex);
        }
        _lastFlowTargetNotes = required;
        _lastFlowStepAdvanceAtMs = DateTime.now().millisecondsSinceEpoch;
        _flowSatisfiedNotes
          ..clear()
          ..addAll(_flowEarlyNextNotes);
        _flowEarlyNextNotes.clear();
        if (nextInLoop) {
          eventIndex++;
          wrongPressedKeys.removeAll(currentTargetNotes);
        } else if (hasLoop) {
          _completeLoopPassAndMaybeStepUp(piece);
          eventIndex =
              _firstAnyEventInMeasures(loopStartMeasure!, loopEndMeasure!) ?? 0;
          wrongPressedKeys.removeAll(currentTargetNotes);
        } else {
          _cancelPlaybackTimers();
          playbackPaused = true;
          completed = true;
          wrongPressedKeys.clear();
          status = L10n.doneMelodyFinished();
        }
      });
      if (mounted && isFlowActive && !completed) {
        scheduleFlowStep();
      }
    });
  }

  void schedulePlaybackStep({bool includeLeadIn = false}) {
    final piece = this.piece;
    final event = currentEvent;
    if (mode != PracticeMode.play ||
        playbackPaused ||
        piece == null ||
        event == null) {
      return;
    }

    final tempoScale = tempo / (piece.tempo ?? 72);
    final leadIn = includeLeadIn && event.tick > 0;
    final stepTick = leadIn ? 0 : event.tick;
    for (final grace
        in piece.gracesByStepTick[stepTick] ?? const <PlaybackGrace>[]) {
      final measure = grace.note.measureIndex;
      if (!matchesSelectedHand(grace.note) ||
          (hasLoop &&
              (measure < loopStartMeasure! || measure > loopEndMeasure!))) {
        continue;
      }
      Duration elapsed(int from, int to) => Duration(
        microseconds:
            (piece.secondsBetween(from, to, tempoScale: tempoScale) * 1000000)
                .round(),
      );
      playbackNotes.play(
        grace.note.midi,
        elapsed(grace.tick, grace.endTick),
        delay: elapsed(stepTick, grace.tick),
      );
    }
    if (leadIn) {
      _scheduleBackingWindow(piece, 0, event.tick, tempoScale);
      playTimer = Timer(
        Duration(
          microseconds:
              (piece.secondsBetween(0, event.tick, tempoScale: tempoScale) *
                      1000000)
                  .round(),
        ),
        schedulePlaybackStep,
      );
      return;
    }

    // Collect and play notes for the selected hand(s), scheduling independent note-offs
    final midiToDuration = <int, int>{};
    for (final detail in event.noteDetails.where(matchesSelectedHand)) {
      midiToDuration[detail.midi] = math.max(
        midiToDuration[detail.midi] ?? 0,
        detail.durationDivisions,
      );
    }

    for (final entry in midiToDuration.entries) {
      final noteDurationMs =
          (piece.secondsBetween(
                    event.tick,
                    event.tick + entry.value,
                    tempoScale: tempoScale,
                  ) *
                  1000)
              .clamp(1.0, double.maxFinite)
              .round();
      playbackNotes.play(entry.key, Duration(milliseconds: noteDurationMs));
    }
    update(() {});

    // Determine the step duration to the next event (respecting A-B loop bounds)
    final double stepDurationMs;
    final int windowEndTick;
    final rawHasNext = eventIndex < piece.events.length - 1;
    final nextInLoop =
        rawHasNext &&
        (!hasLoop ||
            piece.events[eventIndex + 1].measureIndex <= loopEndMeasure!);
    if (nextInLoop) {
      final nextEvent = piece.events[eventIndex + 1];
      windowEndTick = nextEvent.tick;
      stepDurationMs =
          (piece.secondsBetween(
                    event.tick,
                    nextEvent.tick,
                    tempoScale: tempoScale,
                  ) *
                  1000)
              .clamp(1.0, double.maxFinite);
    } else if (hasLoop && piece.scoreMeasures.isNotEmpty) {
      final loopEndIdx = loopEndMeasure!.clamp(
        0,
        piece.scoreMeasures.length - 1,
      );
      final measureEndTick = math.max(
        piece.scoreMeasures[loopEndIdx].endTick,
        event.tick +
            event.noteDetails.fold<int>(
              event.durationDivisions,
              (m, d) => math.max(m, d.durationDivisions),
            ),
      );
      windowEndTick = measureEndTick;
      stepDurationMs =
          (piece.secondsBetween(
                    event.tick,
                    measureEndTick,
                    tempoScale: tempoScale,
                  ) *
                  1000)
              .clamp(1.0, double.maxFinite);
    } else {
      final endTick = piece.events.fold<int>(
        piece.totalTicks,
        (end, item) => math.max(end, item.tick + item.durationDivisions),
      );
      windowEndTick = endTick;
      stepDurationMs =
          (piece.secondsBetween(event.tick, endTick, tempoScale: tempoScale) *
                  1000)
              .clamp(1.0, double.maxFinite);
    }
    _scheduleBackingWindow(piece, event.tick, windowEndTick, tempoScale);

    playTimer = Timer(Duration(milliseconds: stepDurationMs.round()), () async {
      if (!mounted) return;
      if (nextInLoop) {
        update(() => eventIndex++);
        schedulePlaybackStep();
      } else if (hasLoop) {
        final loopFirst =
            _firstEventInMeasures(loopStartMeasure!, loopEndMeasure!) ?? 0;
        update(() => eventIndex = loopFirst);
        schedulePlaybackStep();
      } else {
        _cancelPlaybackTimers();
        stopAllSounding();
        update(() {
          mode = PracticeMode.wait;
          completed = true;
          playbackPaused = true;
          playbackKeys.clear();
          status = L10n.playbackFinished();
        });
      }
    });
  }
}
