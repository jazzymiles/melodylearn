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
  static const defaultSoundfontPath = 'assets/soundfonts/TimGM.sf2';
  bool _disposed = false;
  bool get mounted => !_disposed;
  final Set<int> currentlySounding = {};
  bool sustainPedalDown = false;
  bool sustainApplied = false;
  bool soundfontEnabled = false;
  bool soundfontReady = false;
  int? soundfontId;
  String? soundfontPath;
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
      await midiPro.dispose();
    } finally {
      super.dispose();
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
      replacementId = await midiPro.loadSoundfontDirectFile(
        filePath: path,
        bank: 0,
        program: 0,
      );
      if (!mounted) return;
      await midiPro.selectInstrument(
        sfId: replacementId,
        channel: 0,
        bank: 0,
        program: 0,
      );
      if (!mounted) return;
      // Publish the new ID before unloading: late stop/pedal commands must
      // always target a live bank, including while the unload is in flight.
      update(() {
        soundfontId = replacementId;
        soundfontPath = path;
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
      await midiPro.selectInstrument(
        sfId: soundfontId!,
        channel: 0,
        bank: 0,
        program: 0,
      );
      if (!mounted) return;
      update(() {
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

  Future<int> loadDefaultSoundfont() async {
    final selected = soundfontPath;
    if (selected != null) {
      await verifyReadableSoundfont(selected);
      return midiPro.loadSoundfontDirectFile(
        filePath: selected,
        bank: 0,
        program: 0,
      );
    }
    final devDefault = File('${Directory.current.path}/$defaultSoundfontPath');
    if (await devDefault.exists()) {
      if (!mounted) throw StateError(L10n.soundfontCancelled);
      update(() => soundfontPath = devDefault.path);
      return midiPro.loadSoundfontDirectFile(
        filePath: devDefault.path,
        bank: 0,
        program: 0,
      );
    }
    final bundledDefault = File(bundledAssetPath(defaultSoundfontPath));
    if (await bundledDefault.exists()) {
      if (!mounted) throw StateError(L10n.soundfontCancelled);
      update(() => soundfontPath = bundledDefault.path);
      return midiPro.loadSoundfontDirectFile(
        filePath: bundledDefault.path,
        bank: 0,
        program: 0,
      );
    }
    throw FormatException(L10n.selectSf2);
  }

  String bundledAssetPath(String assetPath) {
    final executable = File(Platform.resolvedExecutable);
    final contentsDirectory = executable.parent.parent.path;
    return '$contentsDirectory/Frameworks/App.framework/Resources/flutter_assets/$assetPath';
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
