import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_midi_pro/flutter_midi_pro.dart';
import '../app/l10n.dart';

class SoundfontService extends ChangeNotifier {
  SoundfontService({MidiPro? midiPro}) : midiPro = midiPro ?? MidiPro();
  final MidiPro midiPro;
  bool _disposed = false;
  bool get mounted => !_disposed;
  final Set<int> currentlySounding = {};
  bool sustainPedalDown = false;
  bool sustainApplied = false;
  bool soundfontEnabled = false;
  bool soundfontReady = false;
  int? soundfontId;
  String? soundfontPath;
  int selectedProgram = 0;
  final Map<(int bank, int program), int> _backingSfIds = {};
  static const int maxBackingSamplers = 6;
  static const List<int> curatedPrograms = [0, 1, 4, 5, 6, 10, 11, 19, 24, 48];
  String? status;
  Object? _error;
  String? get errorMessage =>
      _error == null ? null : L10n.soundfontLoadFailed(_error!);
  Future<void> audioQueue = Future<void>.value();
  Future<void>? _loading;
  Future<void>? _closing;
  bool _picking = false;

  void update(VoidCallback action) {
    if (!mounted) return;
    action();
    notifyListeners();
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _disposed = true;
    try {
      await _loading;
    } catch (_) {
      /* Loading already reports its error. */
    }
    try {
      await _stopAllSounding();
      await _unloadBackingSamplers();
      await midiPro.dispose();
    } finally {
      super.dispose();
    }
  }

  Future<void> _unloadBackingSamplers() async {
    final ids = _backingSfIds.values.toList();
    _backingSfIds.clear();
    for (final id in ids) {
      try {
        await midiPro.unloadSoundfont(id);
      } catch (_) {}
    }
  }

  Future<void> pickSoundfontFile() async {
    if (_picking || !mounted) return;
    _picking = true;
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['sf2'],
      );
      final path = result?.files.single.path;
      if (!mounted || path == null) return;
      await selectSoundfontFile(path);
    } catch (error) {
      _reportError(error);
    } finally {
      _picking = false;
    }
  }

  /// Keeps the current bank until the replacement is loaded and playable.
  Future<void> selectSoundfontFile(String path) async {
    while (_loading != null) {
      await _loading;
    }
    if (!mounted) return;
    await _trackLoading(() => _replaceSoundfont(path));
  }

  Future<void> _replaceSoundfont(String path) async {
    final previousId = soundfontId;
    final previouslyReady = soundfontReady;
    int? replacementId;
    var committed = false;
    update(() {
      soundfontReady = false;
      _error = null;
      status = L10n.loadingSoundfont();
    });
    try {
      await stopAllSounding();
      if (!mounted) return;
      await verifyReadableSoundfont(path);
      if (!mounted) return;
      var targetProgram = selectedProgram;
      try {
        replacementId = await midiPro.loadSoundfontDirectFile(
          filePath: path,
          bank: 0,
          program: targetProgram,
        );
      } catch (_) {
        if (targetProgram == 0) rethrow;
        targetProgram = 0;
        replacementId = await midiPro.loadSoundfontDirectFile(
          filePath: path,
          bank: 0,
          program: 0,
        );
      }
      if (!mounted) return;
      await midiPro.selectInstrument(
        sfId: replacementId,
        channel: 0,
        bank: 0,
        program: targetProgram,
      );
      if (!mounted) return;
      // Publish the new ID before unloading: late stop/pedal commands must
      // always target a live bank, including while the unload is in flight.
      update(() {
        soundfontId = replacementId;
        soundfontPath = path;
        selectedProgram = targetProgram;
        soundfontReady = true;
        sustainApplied = false;
        status = soundfontEnabled
            ? L10n.pianoSoundfontOn()
            : L10n.soundfontSelected(path.split('/').last);
      });
      committed = true;
      if (previousId != null) await midiPro.unloadSoundfont(previousId);
    } catch (error) {
      if (!mounted) return;
      if (!committed) update(() => soundfontReady = previouslyReady);
      _reportError(error);
    } finally {
      if (!committed && replacementId != null) {
        try {
          await midiPro.unloadSoundfont(replacementId);
        } catch (_) {
          // Preserve the original load error; dispose also releases all banks.
        }
      }
      if (mounted) await enqueueAudio(syncSustainPedal);
    }
  }

  Future<void> setSoundfontEnabled(bool enabled) async {
    if (!mounted) return;
    update(() => soundfontEnabled = enabled);
    if (!enabled) {
      await stopAllSounding();
      return;
    }
    if (_loading != null) return _loading;
    if (soundfontReady) {
      await enqueueAudio(syncSustainPedal);
      return;
    }
    await _trackLoading(_load);
  }

  Future<void> _trackLoading(Future<void> Function() operation) {
    final completion = Completer<void>();
    _loading = completion.future;
    unawaited(() async {
      try {
        await operation();
        _loading = null;
        completion.complete();
      } catch (error, stack) {
        _loading = null;
        completion.completeError(error, stack);
      }
    }());
    return completion.future;
  }

  Future<void> _load() async {
    update(() {
      _error = null;
      status = L10n.loadingSoundfont();
    });
    try {
      soundfontId ??= await loadDefaultSoundfont();
      if (!mounted) return;
      var targetProgram = selectedProgram;
      try {
        await midiPro.selectInstrument(
          sfId: soundfontId!,
          channel: 0,
          bank: 0,
          program: targetProgram,
        );
      } catch (_) {
        if (targetProgram == 0) rethrow;
        targetProgram = 0;
        await midiPro.selectInstrument(
          sfId: soundfontId!,
          channel: 0,
          bank: 0,
          program: 0,
        );
      }
      if (!mounted) return;
      update(() {
        selectedProgram = targetProgram;
        soundfontReady = true;
        if (soundfontEnabled) status = L10n.pianoSoundfontOn();
      });
      sustainApplied = false;
      await enqueueAudio(syncSustainPedal);
    } catch (error) {
      if (!mounted) return;
      update(() {
        soundfontEnabled = false;
        soundfontReady = false;
        _error = error;
        status = L10n.soundfontLoadFailed(error);
      });
    }
  }

  String _bundledGmPath() {
    final contents = File(Platform.resolvedExecutable).parent.parent;
    return '${contents.path}/Resources/FluidR3_GM.sf2';
  }

  Future<int> loadDefaultSoundfont() async {
    final path = soundfontPath ?? _bundledGmPath();
    await verifyReadableSoundfont(path);
    if (!mounted) throw StateError(L10n.soundfontCancelled);
    var prog = selectedProgram;
    int id;
    try {
      id = await midiPro.loadSoundfontDirectFile(
        filePath: path,
        bank: 0,
        program: prog,
      );
    } catch (_) {
      if (prog == 0) rethrow;
      prog = 0;
      id = await midiPro.loadSoundfontDirectFile(
        filePath: path,
        bank: 0,
        program: 0,
      );
    }
    update(() {
      soundfontPath = path;
      selectedProgram = prog;
    });
    return id;
  }

  Future<void> setInstrumentProgram(int program) async {
    final target = program.clamp(0, 127);
    if (selectedProgram == target && soundfontReady) return;
    update(() => selectedProgram = target);
    final sfId = soundfontId;
    if (!soundfontEnabled || !soundfontReady || sfId == null) return;
    await _stopAllSounding();
    await enqueueAudio(() async {
      try {
        await midiPro.selectInstrument(
          sfId: sfId,
          channel: 0,
          bank: 0,
          program: target,
        );
      } catch (_) {
        if (target != 0) {
          await midiPro.selectInstrument(
            sfId: sfId,
            channel: 0,
            bank: 0,
            program: 0,
          );
          update(() => selectedProgram = 0);
        }
      }
      sustainApplied = false;
      await syncSustainPedal();
    });
  }

  Future<void> playBackingNote({
    required int midi,
    required int velocity,
    required int program,
    required bool isPercussion,
  }) async {
    if (!mounted || !soundfontEnabled || !soundfontReady) return;
    final key = (isPercussion ? 128 : 0, isPercussion ? 0 : program.clamp(0, 127));
    final channel = isPercussion ? 9 : 0;
    final scaledVel = (velocity * 0.72).round().clamp(1, 115);
    await enqueueAudio(() async {
      if (!mounted || !soundfontEnabled) return;
      var sfId = _backingSfIds[key];
      if (sfId == null) {
        if (_backingSfIds.length >= maxBackingSamplers) {
          sfId = soundfontId;
        } else {
          final gmCandidate = _bundledGmPath();
          final backingPath = File(gmCandidate).existsSync()
              ? gmCandidate
              : soundfontPath;
          if (backingPath == null) return;
          try {
            sfId = await midiPro.loadSoundfontDirectFile(
              filePath: backingPath,
              bank: key.$1,
              program: key.$2,
            );
            _backingSfIds[key] = sfId;
          } catch (_) {
            sfId = soundfontId;
          }
        }
      }
      if (sfId == null) return;
      await midiPro.playNote(
        sfId: sfId,
        channel: channel,
        key: midi.clamp(0, 127),
        velocity: scaledVel,
      );
    });
  }

  Future<void> stopBackingNote({
    required int midi,
    required int program,
    required bool isPercussion,
  }) async {
    if (!mounted || !soundfontEnabled) return;
    final key = (isPercussion ? 128 : 0, isPercussion ? 0 : program.clamp(0, 127));
    final channel = isPercussion ? 9 : 0;
    await enqueueAudio(() async {
      final sfId = _backingSfIds[key] ?? soundfontId;
      if (sfId == null) return;
      await midiPro.stopNote(
        sfId: sfId,
        channel: channel,
        key: midi.clamp(0, 127),
      );
    });
  }

  Future<void> verifyReadableSoundfont(String path) async {
    final file = File(path);
    final length = await file.length();
    if (length < 16) {
      throw FormatException(L10n.sf2TooSmall(path));
    }
    final header = await file.openRead(0, 12).first;
    final riff = ascii.decode(header.take(4).toList(), allowInvalid: true);
    final type = ascii.decode(
      header.skip(8).take(4).toList(),
      allowInvalid: true,
    );
    if (riff != 'RIFF' || type != 'sfbk') {
      throw FormatException(L10n.notSf2(path));
    }
  }

  Future<void> enqueueAudio(Future<void> Function() operation) {
    audioQueue = audioQueue.then((_) => operation()).catchError((Object error) {
      _reportError(error);
    });
    return audioQueue;
  }

  Future<void> playSound(int midi, int velocity) async {
    if (!mounted) return;
    final sfId = soundfontId;
    if (!soundfontEnabled || !soundfontReady || sfId == null) return;
    if (!currentlySounding.add(midi)) return;
    final pedalDown = sustainPedalDown;
    await enqueueAudio(() async {
      await syncSustainPedal(down: pedalDown);
      await midiPro.playNote(
        sfId: sfId,
        channel: 0,
        key: midi,
        velocity: velocity.clamp(1, 127),
      );
    });
  }

  Future<void> stopSound(int midi) async {
    if (!mounted) return;
    final sfId = soundfontId;
    currentlySounding.remove(midi);
    if (!soundfontEnabled || !soundfontReady || sfId == null) return;
    await enqueueAudio(
      () => midiPro.stopNote(sfId: sfId, channel: 0, key: midi),
    );
  }

  Future<void> stopAllSounding() async {
    if (!mounted) return;
    await _stopAllSounding();
  }

  Future<void> _stopAllSounding() async {
    currentlySounding.clear();
    await enqueueAudio(() async {
      final sfId = soundfontId;
      if (sfId != null) await midiPro.stopAllNotes(sfId: sfId);
      for (final backingId in _backingSfIds.values) {
        await midiPro.stopAllNotes(sfId: backingId);
      }
      sustainApplied = false;
    });
  }

  Future<void> setSustainPedal(bool down) async {
    if (!mounted) return;
    sustainPedalDown = down;
    await enqueueAudio(() => syncSustainPedal(down: down));
  }

  Future<void> playMetronomeClick({bool accent = false}) async {
    if (!mounted || !soundfontEnabled) return;
    await enqueueAudio(() => midiPro.playMetronomeClick(accent: accent));
  }

  Future<void> syncSustainPedal({bool? down}) async {
    final sfId = soundfontId;
    if (!soundfontEnabled || !soundfontReady || sfId == null) return;
    final desired = down ?? sustainPedalDown;
    if (sustainApplied == desired) return;
    await midiPro.setSustain(enabled: desired, channel: 0, sfId: sfId);
    sustainApplied = desired;
  }

  void _reportError(Object error) => update(() {
    _error = error;
    status = L10n.soundfontLoadFailed(error);
  });
}
