import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart'
    show NotationStyle;
import '../app/studio_preferences.dart';
import '../features/trainer/sight_reading_models.dart';
import '../models/piece.dart';

enum MidiTransportAction {
  restart,
  slower,
  faster,
  toggleListen,
  cycleHand,
  toggleLoop,
  toggleMetronome;

  /// White-key pitch class (0 = C .. 11 = B) used in piano command-key mode.
  int get commandPitchClass => switch (this) {
    MidiTransportAction.restart => 0,
    MidiTransportAction.slower => 2,
    MidiTransportAction.faster => 4,
    MidiTransportAction.toggleListen => 5,
    MidiTransportAction.cycleHand => 7,
    MidiTransportAction.toggleLoop => 9,
    MidiTransportAction.toggleMetronome => 11,
  };

  static MidiTransportAction? fromPitchClass(int pitchClass) {
    final normalized = (pitchClass % 12 + 12) % 12;
    for (final action in values) {
      if (action.commandPitchClass == normalized) return action;
    }
    return null;
  }
}

class StoredPieceState {
  const StoredPieceState({
    required this.scoreId,
    required this.title,
    this.composer,
    this.cachedFileName,
    this.assetPath,
    this.eventIndex = 0,
    this.measureNumber = 1,
    this.tempo = 72,
    this.handSelection = HandSelection.both,
    this.loopStartMeasure,
    this.loopEndMeasure,
    this.midiSplitPoint,
    this.midiBackingEnabled,
    this.midiTrackRoles,
    this.selectedPartId,
    required this.updatedAtMs,
  });

  final String scoreId;
  final String title;
  final String? composer;
  final String? cachedFileName;
  final String? assetPath;
  final int eventIndex;
  final int measureNumber;
  final double tempo;
  final HandSelection handSelection;
  final int? loopStartMeasure;
  final int? loopEndMeasure;
  final int? midiSplitPoint;
  final bool? midiBackingEnabled;
  final Map<int, MidiTrackRole>? midiTrackRoles;
  final String? selectedPartId;
  final int updatedAtMs;

  bool get isUserFile => cachedFileName != null && cachedFileName!.isNotEmpty;

  MidiImportConfig? get midiImportConfig {
    if (midiSplitPoint == null &&
        midiBackingEnabled == null &&
        midiTrackRoles == null) {
      return null;
    }
    return MidiImportConfig(
      splitPointMidi: midiSplitPoint ?? 60,
      backingEnabled: midiBackingEnabled ?? true,
      trackRoles: midiTrackRoles ?? const {},
    );
  }

  StoredPieceState copyWith({
    String? title,
    String? composer,
    String? cachedFileName,
    String? assetPath,
    int? eventIndex,
    int? measureNumber,
    double? tempo,
    HandSelection? handSelection,
    Object? loopStartMeasure = _sentinel,
    Object? loopEndMeasure = _sentinel,
    int? midiSplitPoint,
    bool? midiBackingEnabled,
    Map<int, MidiTrackRole>? midiTrackRoles,
    String? selectedPartId,
    int? updatedAtMs,
  }) {
    return StoredPieceState(
      scoreId: scoreId,
      title: title ?? this.title,
      composer: composer ?? this.composer,
      cachedFileName: cachedFileName ?? this.cachedFileName,
      assetPath: assetPath ?? this.assetPath,
      eventIndex: eventIndex ?? this.eventIndex,
      measureNumber: measureNumber ?? this.measureNumber,
      tempo: tempo ?? this.tempo,
      handSelection: handSelection ?? this.handSelection,
      loopStartMeasure: identical(loopStartMeasure, _sentinel)
          ? this.loopStartMeasure
          : loopStartMeasure as int?,
      loopEndMeasure: identical(loopEndMeasure, _sentinel)
          ? this.loopEndMeasure
          : loopEndMeasure as int?,
      midiSplitPoint: midiSplitPoint ?? this.midiSplitPoint,
      midiBackingEnabled: midiBackingEnabled ?? this.midiBackingEnabled,
      midiTrackRoles: midiTrackRoles ?? this.midiTrackRoles,
      selectedPartId: selectedPartId ?? this.selectedPartId,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  Map<String, Object?> toJson() => {
    'scoreId': scoreId,
    'title': title,
    if (composer != null) 'composer': composer,
    if (cachedFileName != null) 'cachedFileName': cachedFileName,
    if (assetPath != null) 'assetPath': assetPath,
    'eventIndex': eventIndex,
    'measureNumber': measureNumber,
    'tempo': tempo,
    'handSelection': handSelection.name,
    if (loopStartMeasure != null) 'loopStartMeasure': loopStartMeasure,
    if (loopEndMeasure != null) 'loopEndMeasure': loopEndMeasure,
    if (midiSplitPoint != null) 'midiSplitPoint': midiSplitPoint,
    if (midiBackingEnabled != null) 'midiBackingEnabled': midiBackingEnabled,
    if (midiTrackRoles != null)
      'midiTrackRoles': {
        for (final entry in midiTrackRoles!.entries)
          '${entry.key}': entry.value.name,
      },
    if (selectedPartId != null) 'selectedPartId': selectedPartId,
    'updatedAtMs': updatedAtMs,
  };

  static StoredPieceState? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final scoreId = raw['scoreId'];
    final title = raw['title'];
    if (scoreId is! String || scoreId.isEmpty || title is! String) return null;
    final handName = raw['handSelection'];
    final hand = HandSelection.values
        .where((h) => h.name == handName)
        .firstOrNull;
    Map<int, MidiTrackRole>? roles;
    final rawRoles = raw['midiTrackRoles'];
    if (rawRoles is Map) {
      roles = {};
      for (final entry in rawRoles.entries) {
        final idx = int.tryParse('${entry.key}');
        final role = MidiTrackRole.values
            .where((r) => r.name == entry.value)
            .firstOrNull;
        if (idx != null && role != null) roles[idx] = role;
      }
    }
    return StoredPieceState(
      scoreId: scoreId,
      title: title,
      composer: raw['composer'] is String ? raw['composer'] as String : null,
      cachedFileName: raw['cachedFileName'] is String
          ? raw['cachedFileName'] as String
          : null,
      assetPath: raw['assetPath'] is String ? raw['assetPath'] as String : null,
      eventIndex: (raw['eventIndex'] as num?)?.toInt() ?? 0,
      measureNumber: (raw['measureNumber'] as num?)?.toInt() ?? 1,
      tempo: ((raw['tempo'] as num?)?.toDouble() ?? 72).clamp(20.0, 300.0),
      handSelection: hand ?? HandSelection.both,
      loopStartMeasure: (raw['loopStartMeasure'] as num?)?.toInt(),
      loopEndMeasure: (raw['loopEndMeasure'] as num?)?.toInt(),
      midiSplitPoint: (raw['midiSplitPoint'] as num?)?.toInt(),
      midiBackingEnabled: raw['midiBackingEnabled'] is bool
          ? raw['midiBackingEnabled'] as bool
          : null,
      midiTrackRoles: roles,
      selectedPartId: raw['selectedPartId'] is String
          ? raw['selectedPartId'] as String
          : null,
      updatedAtMs: (raw['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

const Object _sentinel = Object();

class TrainerSnapshot {
  const TrainerSnapshot({
    required this.clefs,
    required this.keySignatures,
    required this.notation,
    required this.lowerStaffRange,
    required this.upperStaffRange,
    required this.advanceDelayMs,
    required this.autoAdvance,
    required this.keyLabelMode,
    required this.validationMode,
    this.grandStaff = false,
    this.exerciseMode = TrainerExerciseMode.singleNotes,
    this.adaptivePractice = true,
    this.calibratedMinMidi,
    this.calibratedMaxMidi,
  });

  final List<TrainerClef> clefs;
  final List<int> keySignatures;
  final TrainerNotation notation;
  final int lowerStaffRange;
  final int upperStaffRange;
  final int advanceDelayMs;
  final bool autoAdvance;
  final TrainerKeyLabelMode keyLabelMode;
  final TrainerValidationMode validationMode;
  final bool grandStaff;
  final TrainerExerciseMode exerciseMode;
  final bool adaptivePractice;
  final int? calibratedMinMidi;
  final int? calibratedMaxMidi;

  Map<String, Object?> toJson() => {
    'clefs': clefs.map((c) => c.name).toList(),
    'keySignatures': keySignatures,
    'notation': notation.name,
    'lowerStaffRange': lowerStaffRange,
    'upperStaffRange': upperStaffRange,
    'advanceDelayMs': advanceDelayMs,
    'autoAdvance': autoAdvance,
    'keyLabelMode': keyLabelMode.name,
    'validationMode': validationMode.name,
    'grandStaff': grandStaff,
    'exerciseMode': exerciseMode.name,
    'adaptivePractice': adaptivePractice,
    if (calibratedMinMidi != null) 'calibratedMinMidi': calibratedMinMidi,
    if (calibratedMaxMidi != null) 'calibratedMaxMidi': calibratedMaxMidi,
  };

  static TrainerSnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawClefs = raw['clefs'];
    final clefs = rawClefs is List
        ? rawClefs
              .map(
                (name) => TrainerClef.values
                    .where((c) => c.name == name)
                    .firstOrNull,
              )
              .whereType<TrainerClef>()
              .toList()
        : <TrainerClef>[];
    final rawKeys = raw['keySignatures'];
    final keys = rawKeys is List
        ? rawKeys
              .whereType<num>()
              .map((n) => n.toInt().clamp(-7, 7))
              .toList()
        : <int>[];
    final notation = TrainerNotation.values
        .where((n) => n.name == raw['notation'])
        .firstOrNull;
    final keyLabelMode = TrainerKeyLabelMode.values
        .where((m) => m.name == raw['keyLabelMode'])
        .firstOrNull;
    final validationMode = TrainerValidationMode.values
        .where((m) => m.name == raw['validationMode'])
        .firstOrNull;
    final exerciseMode = TrainerExerciseMode.values
        .where((m) => m.name == raw['exerciseMode'])
        .firstOrNull;
    final lower = (raw['lowerStaffRange'] as num?)?.toInt() ?? 0;
    final upper = (raw['upperStaffRange'] as num?)?.toInt() ?? 0;
    return TrainerSnapshot(
      clefs: clefs.isEmpty ? const [TrainerClef.treble] : clefs,
      keySignatures: keys.isEmpty ? const [0] : keys,
      notation: notation ?? TrainerNotation.english,
      lowerStaffRange: TrainerSettings.lowerStaffRangeOptions.contains(lower)
          ? lower
          : 0,
      upperStaffRange: TrainerSettings.upperStaffRangeOptions.contains(upper)
          ? upper
          : 0,
      advanceDelayMs: ((raw['advanceDelayMs'] as num?)?.toInt() ?? 450).clamp(
        0,
        5000,
      ),
      autoAdvance: raw['autoAdvance'] is bool
          ? raw['autoAdvance'] as bool
          : true,
      keyLabelMode: keyLabelMode ?? TrainerKeyLabelMode.cOnly,
      validationMode: validationMode ?? TrainerValidationMode.exact,
      grandStaff: raw['grandStaff'] == true,
      exerciseMode: exerciseMode ?? TrainerExerciseMode.singleNotes,
      adaptivePractice: raw['adaptivePractice'] is bool
          ? raw['adaptivePractice'] as bool
          : true,
      calibratedMinMidi: (raw['calibratedMinMidi'] as num?)?.toInt(),
      calibratedMaxMidi: (raw['calibratedMaxMidi'] as num?)?.toInt(),
    );
  }
}

class StudioSnapshot {
  const StudioSnapshot({
    this.themeMode = ThemeMode.system,
    this.focusMode = false,
    this.keyboardVisible = true,
    this.pianoRollVisible = false,
    this.sheetView = false,
    this.scoreViewMode = ScoreViewMode.singleLine,
    this.notationStyle = NotationStyle.leland,
    this.workspace = StudioWorkspace.scores,
    this.soundfontEnabled = true,
    this.accompanimentEnabled = true,
    this.selectedInstrumentProgram = 0,
    this.customSoundfontPath,
    this.preferredMidiDeviceId,
    this.preferredMidiDeviceName,
    this.qwertyEnabled = true,
    this.qwertyOctave = 4,
    this.showTargets = true,
    this.showFingering = true,
    this.visibleMeasureCount = 4,
    this.metronomeEnabled = false,
    this.countInEnabled = false,
    this.flowModeEnabled = false,
    this.tempoLadderEnabled = false,
    this.tempoLadderStepBpm = 4,
    this.tempoLadderCleanPasses = 2,
    this.midiCommandKeyEnabled = true,
    this.customMidiCommandKey,
    this.midiCcBindings = const {},
    this.lastScoreId,
    this.pieceStates = const {},
    this.trainer,
  });

  final ThemeMode themeMode;
  final bool focusMode;
  final bool keyboardVisible;
  final bool pianoRollVisible;
  final bool sheetView;
  final ScoreViewMode scoreViewMode;
  final NotationStyle notationStyle;
  final StudioWorkspace workspace;
  final bool soundfontEnabled;
  final bool accompanimentEnabled;
  final int selectedInstrumentProgram;
  final String? customSoundfontPath;
  final String? preferredMidiDeviceId;
  final String? preferredMidiDeviceName;
  final bool qwertyEnabled;
  final int qwertyOctave;
  final bool showTargets;
  final bool showFingering;
  final int visibleMeasureCount;
  final bool metronomeEnabled;
  final bool countInEnabled;
  final bool flowModeEnabled;
  final bool tempoLadderEnabled;
  final int tempoLadderStepBpm;
  final int tempoLadderCleanPasses;
  final bool midiCommandKeyEnabled;
  final int? customMidiCommandKey;
  final Map<MidiTransportAction, int> midiCcBindings;
  final String? lastScoreId;
  final Map<String, StoredPieceState> pieceStates;
  final TrainerSnapshot? trainer;

  Map<String, Object?> toJson() => {
    'version': 1,
    'themeMode': themeMode.name,
    'focusMode': focusMode,
    'keyboardVisible': keyboardVisible,
    'pianoRollVisible': pianoRollVisible,
    'sheetView': sheetView,
    'scoreViewMode': scoreViewMode.name,
    'notationStyle': notationStyle.name,
    'workspace': workspace.name,
    'soundfontEnabled': soundfontEnabled,
    'accompanimentEnabled': accompanimentEnabled,
    'selectedInstrumentProgram': selectedInstrumentProgram,
    if (customSoundfontPath != null) 'customSoundfontPath': customSoundfontPath,
    if (preferredMidiDeviceId != null)
      'preferredMidiDeviceId': preferredMidiDeviceId,
    if (preferredMidiDeviceName != null)
      'preferredMidiDeviceName': preferredMidiDeviceName,
    'qwertyEnabled': qwertyEnabled,
    'qwertyOctave': qwertyOctave,
    'showTargets': showTargets,
    'showFingering': showFingering,
    'visibleMeasureCount': visibleMeasureCount,
    'metronomeEnabled': metronomeEnabled,
    'countInEnabled': countInEnabled,
    'flowModeEnabled': flowModeEnabled,
    'tempoLadderEnabled': tempoLadderEnabled,
    'tempoLadderStepBpm': tempoLadderStepBpm,
    'tempoLadderCleanPasses': tempoLadderCleanPasses,
    'midiCommandKeyEnabled': midiCommandKeyEnabled,
    if (customMidiCommandKey != null)
      'customMidiCommandKey': customMidiCommandKey,
    'midiCcBindings': {
      for (final entry in midiCcBindings.entries) entry.key.name: entry.value,
    },
    if (lastScoreId != null) 'lastScoreId': lastScoreId,
    'pieceStates': {
      for (final entry in pieceStates.entries)
        entry.key: entry.value.toJson(),
    },
    if (trainer != null) 'trainer': trainer!.toJson(),
  };

  static StudioSnapshot fromJson(Object? raw) {
    if (raw is! Map) return const StudioSnapshot();
    final theme = ThemeMode.values
        .where((m) => m.name == raw['themeMode'])
        .firstOrNull;
    final workspace = StudioWorkspace.values
        .where((w) => w.name == raw['workspace'])
        .firstOrNull;
    final rawBindings = raw['midiCcBindings'];
    final bindings = <MidiTransportAction, int>{};
    if (rawBindings is Map) {
      for (final entry in rawBindings.entries) {
        final action = MidiTransportAction.values
            .where((a) => a.name == entry.key)
            .firstOrNull;
        final cc = entry.value;
        if (action != null && cc is num) {
          final clamped = cc.toInt();
          if (clamped >= 0 && clamped <= 127 && clamped != 64) {
            bindings[action] = clamped;
          }
        }
      }
    }
    final rawPieces = raw['pieceStates'];
    final pieces = <String, StoredPieceState>{};
    if (rawPieces is Map) {
      for (final entry in rawPieces.entries) {
        final parsed = StoredPieceState.fromJson(entry.value);
        if (parsed != null) pieces[parsed.scoreId] = parsed;
      }
    }
    final customCmd = (raw['customMidiCommandKey'] as num?)?.toInt();
    final rawViewMode = raw['scoreViewMode'];
    final ScoreViewMode? parsedViewMode = rawViewMode == 'hidden'
        ? ScoreViewMode.off
        : ScoreViewMode.values.where((m) => m.name == rawViewMode).firstOrNull;
    final legacySheet = raw['sheetView'] == true;
    final resolvedViewMode =
        parsedViewMode ??
        (legacySheet ? ScoreViewMode.sheet : ScoreViewMode.singleLine);
    final rawStyle = raw['notationStyle'];
    final parsedStyle = NotationStyle.values
        .where((s) => s.name == rawStyle)
        .firstOrNull;
    return StudioSnapshot(
      themeMode: theme ?? ThemeMode.system,
      focusMode: raw['focusMode'] == true,
      keyboardVisible: raw['keyboardVisible'] is bool
          ? raw['keyboardVisible'] as bool
          : true,
      pianoRollVisible:
          resolvedViewMode != ScoreViewMode.sheet &&
          raw['pianoRollVisible'] == true,
      sheetView: resolvedViewMode == ScoreViewMode.sheet,
      scoreViewMode: resolvedViewMode,
      notationStyle: parsedStyle ?? NotationStyle.leland,
      workspace: workspace ?? StudioWorkspace.scores,
      soundfontEnabled: raw['soundfontEnabled'] is bool
          ? raw['soundfontEnabled'] as bool
          : true,
      accompanimentEnabled: raw['accompanimentEnabled'] is bool
          ? raw['accompanimentEnabled'] as bool
          : true,
      selectedInstrumentProgram:
          ((raw['selectedInstrumentProgram'] as num?)?.toInt() ?? 0).clamp(
            0,
            127,
          ),
      customSoundfontPath: raw['customSoundfontPath'] is String
          ? raw['customSoundfontPath'] as String
          : null,
      preferredMidiDeviceId: raw['preferredMidiDeviceId'] is String
          ? raw['preferredMidiDeviceId'] as String
          : null,
      preferredMidiDeviceName: raw['preferredMidiDeviceName'] is String
          ? raw['preferredMidiDeviceName'] as String
          : null,
      qwertyEnabled: raw['qwertyEnabled'] is bool
          ? raw['qwertyEnabled'] as bool
          : true,
      qwertyOctave: ((raw['qwertyOctave'] as num?)?.toInt() ?? 4).clamp(0, 7),
      showTargets: raw['showTargets'] is bool
          ? raw['showTargets'] as bool
          : true,
      showFingering: raw['showFingering'] is bool
          ? raw['showFingering'] as bool
          : true,
      visibleMeasureCount: ((raw['visibleMeasureCount'] as num?)?.toInt() ?? 4)
          .clamp(1, 32),
      metronomeEnabled: raw['metronomeEnabled'] == true,
      countInEnabled: raw['countInEnabled'] == true,
      flowModeEnabled: raw['flowModeEnabled'] == true,
      tempoLadderEnabled: raw['tempoLadderEnabled'] == true,
      tempoLadderStepBpm: ((raw['tempoLadderStepBpm'] as num?)?.toInt() ?? 4)
          .clamp(1, 20),
      tempoLadderCleanPasses:
          ((raw['tempoLadderCleanPasses'] as num?)?.toInt() ?? 2).clamp(1, 10),
      midiCommandKeyEnabled: raw['midiCommandKeyEnabled'] is bool
          ? raw['midiCommandKeyEnabled'] as bool
          : true,
      customMidiCommandKey:
          customCmd != null && customCmd >= 21 && customCmd <= 108
          ? customCmd
          : null,
      midiCcBindings: bindings,
      lastScoreId: raw['lastScoreId'] is String
          ? raw['lastScoreId'] as String
          : null,
      pieceStates: pieces,
      trainer: TrainerSnapshot.fromJson(raw['trainer']),
    );
  }
}

/// Persists studio settings, recent scores, and per-piece session state inside
/// macOS Application Support (sandbox container safe, zero external plugins).
class StudioStorage {
  StudioStorage({required this.baseDirectory});

  factory StudioStorage.defaultMacOS() {
    final home = Platform.environment['HOME'];
    final path = home != null && home.isNotEmpty
        ? '$home/Library/Application Support/MelodyLearn'
        : '${Directory.systemTemp.path}/MelodyLearn';
    return StudioStorage(baseDirectory: Directory(path));
  }

  final Directory baseDirectory;
  static const int maxPieceStates = 25;
  static const int maxCachedUserScores = 12;

  File get _stateFile => File('${baseDirectory.path}/studio_state.json');
  Directory get _recentScoresDir =>
      Directory('${baseDirectory.path}/recent_scores');

  Timer? _debounceTimer;
  StudioSnapshot? _pendingSnapshot;

  StudioSnapshot loadSync() {
    try {
      if (!_stateFile.existsSync()) return const StudioSnapshot();
      final text = _stateFile.readAsStringSync();
      return StudioSnapshot.fromJson(jsonDecode(text));
    } catch (_) {
      return const StudioSnapshot();
    }
  }

  void scheduleSave(
    StudioSnapshot snapshot, {
    Duration debounce = const Duration(milliseconds: 350),
  }) {
    _pendingSnapshot = snapshot;
    _debounceTimer?.cancel();
    if (debounce <= Duration.zero) {
      flushSync();
      return;
    }
    _debounceTimer = Timer(debounce, flushSync);
  }

  Future<void> flush() async => flushSync();

  void flushSync() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final snapshot = _pendingSnapshot;
    if (snapshot == null) return;
    _pendingSnapshot = null;
    try {
      baseDirectory.createSync(recursive: true);
      final tempFile = File('${_stateFile.path}.tmp');
      final encoded = const JsonEncoder.withIndent('  ').convert(
        snapshot.toJson(),
      );
      tempFile.writeAsStringSync(encoded, flush: true);
      tempFile.renameSync(_stateFile.path);
    } catch (_) {
      // Never crash the studio if disk space or permissions fail.
    }
  }

  File cachedScoreFile(String cachedFileName) =>
      File('${_recentScoresDir.path}/$cachedFileName');

  /// Caches an imported score inside Application Support so macOS App Sandbox
  /// allows reopening it across launches without re-prompting.
  (String scoreId, String cachedFileName) cacheUserScoreSync({
    required List<int> bytes,
    required String originalFileName,
  }) {
    _recentScoresDir.createSync(recursive: true);
    final hash = _fnv1aHex(bytes);
    final safeName = originalFileName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final trimmedName = safeName.length > 60
        ? safeName.substring(safeName.length - 60)
        : safeName;
    final cachedFileName = '${hash}_$trimmedName';
    final target = cachedScoreFile(cachedFileName);
    if (!target.existsSync()) {
      target.writeAsBytesSync(bytes, flush: true);
    }
    return ('file:$cachedFileName', cachedFileName);
  }

  void pruneCachedScoresSync(Iterable<String> activeCachedFileNames) {
    try {
      if (!_recentScoresDir.existsSync()) return;
      final keep = activeCachedFileNames.toSet();
      for (final entity in _recentScoresDir.listSync()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!keep.contains(name)) {
          entity.deleteSync();
        }
      }
    } catch (_) {
      // Best-effort cache cleanup.
    }
  }

  static String _fnv1aHex(List<int> bytes) {
    var hash = 0xcbf29ce484222325;
    for (final byte in bytes) {
      hash ^= byte & 0xff;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}
