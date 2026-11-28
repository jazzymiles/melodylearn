import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import '../../models/music_helpers.dart';
import '../../models/piece.dart';
import '../../services/mxl_parser.dart';
import '../../services/midi_decoder.dart';
import '../../services/playback_notes.dart';
import '../../app/l10n.dart';
import '../../services/soundfont_service.dart';
import '../trainer/sight_reading_controller.dart';

enum _NoteSource { onScreen, midi, computerKeyboard }

class PracticeController extends ChangeNotifier {
  PracticeController({SoundfontService? soundfont})
    : soundfont = soundfont ?? SoundfontService() {
    this.soundfont.addListener(_soundfontChanged);
    trainer.addListener(_trainerChanged);
  }
  final SoundfontService soundfont;
  final SightReadingController trainer = SightReadingController();
  void _trainerChanged() {
    if (mounted) notifyListeners();
  }
  bool get soundfontEnabled => soundfont.soundfontEnabled;
  bool get soundfontReady => soundfont.soundfontReady;
  String? get soundfontPath => soundfont.soundfontPath;
  void _soundfontChanged() => update(() => status = soundfont.status);

  bool _disposed = false;
  bool get mounted => !_disposed;
  void update(VoidCallback action) {
    if (!mounted) return;
    action();
    notifyListeners();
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

  StreamSubscription<MidiPacket>? midiSubscription;
  StreamSubscription<String>? midiSetupSubscription;
  List<MidiDevice> midiDevices = [];
  MidiDevice? connectedDevice;
  Piece? piece;
  int eventIndex = 0;
  bool showTargets = true;
  String? status;
  String? documentError;
  String? midiError;
  bool pieceLoading = false;
  StudioWorkspace workspace = StudioWorkspace.scores;
  PracticeMode mode = PracticeMode.wait;
  HandSelection handSelection = HandSelection.both;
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
      if (piece.events[i].noteDetails.any((d) => matchesSelectedHand(d, hand))) {
        return i;
      }
    }
    for (var i = 0; i < piece.events.length; i++) {
      final m = piece.events[i].measureIndex;
      if (m >= startMeasure && m <= endMeasure) return i;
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
    final currentMeasure = piece.measureIndexForEvent(eventIndex);
    final needsSeek =
        completed || currentMeasure < start || currentMeasure > end;
    update(() {
      loopStartMeasure = start;
      loopEndMeasure = end;
      completed = false;
      lastWrongNote = null;
      if (needsSeek) {
        final target = _firstEventInMeasures(start, end);
        if (target != null) eventIndex = target;
      }
    });
  }

  void clearLoop() {
    if (!hasLoop) return;
    update(() {
      loopStartMeasure = null;
      loopEndMeasure = null;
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
    var targetIdx = _firstEventInMeasures(
      clamped,
      math.max(0, piece.scoreMeasures.length - 1),
    );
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
      if (piece.events[i].noteDetails.any((d) => matchesSelectedHand(d, hand))) {
        return i;
      }
    }
    return null;
  }

  void _cancelPlaybackTimers() {
    playTimer?.cancel();
    playTimer = null;
    _metronomeTimer?.cancel();
    _metronomeTimer = null;
    countInBeat = null;
    countInTotalBeats = 0;
  }

  void initialize() {
    initMidi();
    loadAssetPiece(defaultPiecePath);
    setSoundfontEnabled(true);
  }

  void setWorkspace(StudioWorkspace value) {
    if (workspace == value) return;
    if (workspace == StudioWorkspace.scores &&
        mode == PracticeMode.play &&
        !playbackPaused) {
      _cancelPlaybackTimers();
      stopAllSounding();
      playbackPaused = true;
      playbackKeys.clear();
    }
    if (workspace == StudioWorkspace.trainer) {
      trainer.pauseTimers();
    }
    update(() {
      _clearPressedKeys();
      lastWrongNote = null;
      workspace = value;
    });
  }

  @override
  void dispose() {
    _cancelPlaybackTimers();
    midiSubscription?.cancel();
    midiSetupSubscription?.cancel();
    playbackNotes.cancelAll();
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
    try {
      final devices = await midiCommand.devices ?? [];
      if (!mounted || request != _midiRefreshRequest) return;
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
    } catch (error) {
      if (!mounted || request != _midiRefreshRequest) return;
      update(() {
        midiError = L10n.midiFailed(error);
        status = midiError;
      });
    }
  }

  Future<void> connectMidiDevice(MidiDevice device) async {
    try {
      await midiCommand.connectToDevice(device);
      if (!mounted) return;
      // A device snapshot started before connection completed is stale.
      _midiRefreshRequest++;
      midiDecoders.remove(device.id);
      update(() {
        connectedDevice = device;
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

  void handleMidiBytes(Uint8List data, {required String deviceId}) {
    if (!mounted) return;
    final decoder = midiDecoders.putIfAbsent(deviceId, MidiDecoder.new);
    for (final message in decoder.add(data)) {
      switch (message.type) {
        case MidiMessageType.noteOn:
          _pressNote(message.data1, message.data2, (deviceId, message.channel));
        case MidiMessageType.noteOff:
          _releaseNote(message.data1, (deviceId, message.channel));
        case MidiMessageType.sustain:
          _setSustainPedal(message.data2 >= 64, (deviceId, message.channel));
      }
    }
  }

  Future<void> loadAssetPiece(String assetPath) async {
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
      final piece = MxlParser.parse(bytes, assetPath.split('/').last);
      if (!mounted || request != pieceLoadRequest) return;
      _cancelPlaybackTimers();
      stopAllSounding();
      update(() {
        _clearPressedKeys();
        resetSessionStats();
        loopStartMeasure = null;
        loopEndMeasure = null;
        this.piece = piece;
        eventIndex = _nextEventIndexForHandForPiece(piece, 0) ?? 0;
        completed = false;
        mode = PracticeMode.wait;
        playbackPaused = true;
        tempo = piece.tempo?.toDouble() ?? tempo;
        status = L10n.opened(piece.title);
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

  int? _nextEventIndexForHandForPiece(Piece piece, int startIndex) {
    for (var i = math.max(0, startIndex); i < piece.events.length; i++) {
      if (piece.events[i].noteDetails.any(matchesSelectedHand)) return i;
    }
    return null;
  }

  Future<void> pickMxlFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mxl', 'xml', 'musicxml'],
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

  Future<void> loadScoreFile(String path, {String? displayName}) async {
    final request = ++pieceLoadRequest;
    update(() {
      pieceLoading = true;
      documentError = null;
    });
    try {
      final bytes = await File(path).readAsBytes();
      if (!mounted || request != pieceLoadRequest) return;
      final fallback = displayName ?? path.split(RegExp(r'[/\\]')).last;
      final piece = MxlParser.parse(bytes, fallback);
      _cancelPlaybackTimers();
      stopAllSounding();
      update(() {
        this.piece = piece;
        eventIndex = _nextEventIndexForHandForPiece(piece, 0) ?? 0;
        completed = false;
        _clearPressedKeys();
        resetSessionStats();
        loopStartMeasure = null;
        loopEndMeasure = null;
        mode = PracticeMode.wait;
        playbackPaused = true;
        tempo = piece.tempo?.toDouble() ?? tempo;
        status = L10n.opened(piece.title);
      });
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
        lower.endsWith('.musicxml')) {
      await loadScoreFile(path);
    }
  }

  Future<void> pickSoundfontFile() => soundfont.pickSoundfontFile();
  Future<void> setSoundfontEnabled(bool enabled) =>
      soundfont.setSoundfontEnabled(enabled);
  Future<void> playSound(int midi, int velocity) =>
      soundfont.playSound(midi, velocity);
  Future<void> stopSound(int midi) => soundfont.stopSound(midi);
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
    if (wasDown != isDown) await soundfont.setSustainPedal(isDown);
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

  void _pressNote(int midi, int velocity, Object source) {
    if (!mounted || midi < 21 || midi > 108) return;
    if (!_pressedBySource.putIfAbsent(source, () => <int>{}).add(midi)) {
      return;
    }
    if (workspace == StudioWorkspace.trainer) {
      playSound(midi, velocity);
      final accepted = trainer.handleNoteInput(midi);
      update(() {
        pressedKeys.add(midi);
        if (accepted == false) {
          wrongPressedKeys.add(midi);
          lastWrongNote = midi;
          wrongNoteSequence++;
        } else {
          wrongPressedKeys.remove(midi);
          lastWrongNote = null;
        }
      });
      return;
    }
    final waitingForTarget =
        mode == PracticeMode.wait &&
        piece != null &&
        !completed &&
        currentTargetNotes.isNotEmpty;
    final isTarget = waitingForTarget && currentTargetNotes.contains(midi);
    final isWrong = waitingForTarget && !isTarget;
    update(() {
      pressedKeys.add(midi);
      if (isWrong) {
        wrongPressedKeys.add(midi);
        lastWrongNote = midi;
        wrongNoteSequence++;
        wrongAttacks++;
        final measureIdx = currentEvent?.measureIndex;
        if (measureIdx != null) {
          measureMistakes[measureIdx] = (measureMistakes[measureIdx] ?? 0) + 1;
        }
      } else if (isTarget) {
        wrongPressedKeys.remove(midi);
        correctAttacks++;
      }
    });
    playSound(midi, velocity);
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
  }

  Future<void> stopAllSounding() async {
    playbackNotes.cancelAll();
    playbackKeys.clear();
    await soundfont.stopAllSounding();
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
    playedMeasures.add(target.measureIndex);
    lastWrongNote = null;
    if (handSelection != HandSelection.both) {
      _playSimultaneousAccompaniment(piece, target);
    }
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
    _cancelPlaybackTimers();
    stopAllSounding();
    update(() {
      _eventAttacks.clear();
      lastWrongNote = null;
      wrongPressedKeys.clear();
      playbackKeys.clear();
      handSelection = value;
      if (completed) {
        resetSessionStats();
        completed = false;
        eventIndex = _nextEventIndexForHand(0, value) ?? 0;
      } else if (mode == PracticeMode.wait && piece != null) {
        final next =
            _nextEventIndexForHand(eventIndex, value) ??
            _nextEventIndexForHand(0, value);
        if (next != null) eventIndex = next;
      }
    });
    if (wasPlaying) {
      _beginPlayback();
    }
  }

  void setMetronomeEnabled(bool value) {
    if (metronomeEnabled == value) return;
    update(() => metronomeEnabled = value);
    _metronomeTimer?.cancel();
    _metronomeTimer = null;
    if (value &&
        mode == PracticeMode.play &&
        !playbackPaused &&
        countInBeat == null) {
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
    _cancelPlaybackTimers();
    stopAllSounding();
    update(() {
      playbackKeys.clear();
      _clearPressedKeys();
      lastWrongNote = null;
      completed = false;
      var targetIndex = index.clamp(0, piece.events.length - 1);
      if (!preservePlayback) {
        mode = PracticeMode.wait;
        playbackPaused = true;
      }
      if (mode == PracticeMode.wait && handSelection != HandSelection.both) {
        targetIndex =
            _nextEventIndexForHand(targetIndex) ??
            _nextEventIndexForHand(0) ??
            targetIndex;
      }
      eventIndex = targetIndex;
    });
    if (preservePlayback && wasPlaying) {
      _beginPlayback();
    }
  }

  void changeVisibleMeasures(int delta) {
    update(() {
      visibleMeasureCount = math.max(1, visibleMeasureCount + delta);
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
      _scheduleCountInStep(1);
    } else {
      _startMetronomeIfEnabled();
      schedulePlaybackStep(includeLeadIn: eventIndex == 0);
    }
  }

  void _scheduleCountInStep(int beat) {
    final piece = this.piece;
    if (!mounted ||
        mode != PracticeMode.play ||
        playbackPaused ||
        piece == null ||
        piece.events.isEmpty) {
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
      if (!mounted || mode != PracticeMode.play || playbackPaused) return;
      if (beat < beats) {
        _scheduleCountInStep(beat + 1);
      } else {
        update(() {
          countInBeat = null;
          countInTotalBeats = 0;
        });
        _startMetronomeIfEnabled();
        schedulePlaybackStep(includeLeadIn: eventIndex == 0);
      }
    });
  }

  void _startMetronomeIfEnabled() {
    _metronomeTimer?.cancel();
    _metronomeTimer = null;
    final piece = this.piece;
    if (!metronomeEnabled ||
        mode != PracticeMode.play ||
        playbackPaused ||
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
          mode != PracticeMode.play ||
          playbackPaused ||
          this.piece != piece) {
        return;
      }
      final measureIdx = piece.measureIndexForEvent(eventIndex);
      final (beats, beatUnit) = _measureTimeSignature(piece, measureIdx);
      final beatTicks = math.max(1, (piece.divisions * 4 / beatUnit).round());
      final accent = ((tick ~/ beatTicks) % beats) == 0;
      unawaited(soundfont.playMetronomeClick(accent: accent));
      final nextTick = tick + beatTicks;
      if (nextTick >= endTick) return;
      final tempoScale = tempo / (piece.tempo ?? 72);
      final waitMicros =
          (piece.secondsBetween(tick, nextTick, tempoScale: tempoScale) *
                  1000000)
              .clamp(1000.0, double.maxFinite)
              .round();
      _metronomeTimer = Timer(
        Duration(microseconds: waitMicros),
        () => tickAt(nextTick),
      );
    }

    tickAt(startTick);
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
    if (includeLeadIn && event.tick > 0) {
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
    final rawHasNext = eventIndex < piece.events.length - 1;
    final nextInLoop =
        rawHasNext &&
        (!hasLoop ||
            piece.events[eventIndex + 1].measureIndex <= loopEndMeasure!);
    if (nextInLoop) {
      final nextEvent = piece.events[eventIndex + 1];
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
      stepDurationMs =
          (piece.secondsBetween(event.tick, endTick, tempoScale: tempoScale) *
                  1000)
              .clamp(1.0, double.maxFinite);
    }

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
