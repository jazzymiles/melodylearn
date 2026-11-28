import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/services/soundfont_service.dart';

import 'soundfont_service_test.dart' show DelayedSoundfont, FakeMidiPro;

class _ReplacementMidi extends FakeMidiPro {
  Future<int> Function(String path)? onLoad;
  Future<void> Function(int id)? onSelect;
  Future<void> Function(int id)? onUnload;
  int nextId = 2;

  @override
  Future<int> loadSoundfontDirectFile({
    required String filePath,
    int bank = 0,
    int program = 0,
  }) async {
    calls.add('load ${filePath.split('/').last}');
    return onLoad == null ? nextId++ : await onLoad!(filePath);
  }

  @override
  Future<void> selectInstrument({
    required int sfId,
    required int program,
    int channel = 0,
    int bank = 0,
  }) async {
    calls.add('select $sfId');
    await onSelect?.call(sfId);
  }

  @override
  Future<void> unloadSoundfont(int sfId) async {
    calls.add('unload $sfId');
    await onUnload?.call(sfId);
  }

  @override
  Future<void> playNote({
    int channel = 0,
    required int key,
    int velocity = 127,
    int sfId = 1,
  }) async {
    calls.add('on $key bank $sfId');
  }

  @override
  Future<void> stopNote({
    int channel = 0,
    required int key,
    int sfId = 1,
  }) async {
    calls.add('off $key bank $sfId');
  }

  @override
  Future<void> stopAllNotes({int sfId = 1}) async {
    calls.add('stop $sfId');
  }
}

SoundfontService _playingService(_ReplacementMidi midi) =>
    SoundfontService(midiPro: midi)
      ..soundfontId = 1
      ..soundfontPath = '/previous.sf2'
      ..soundfontEnabled = true
      ..soundfontReady = true;

void main() {
  late Directory directory;
  late String candidatePath;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('melodylearn-sf2-swap-');
    candidatePath = '${directory.path}/candidate.sf2';
    await File(candidatePath).writeAsBytes([
      ...ascii.encode('RIFF'),
      8,
      0,
      0,
      0,
      ...ascii.encode('sfbk'),
      0,
      0,
      0,
      0,
    ]);
  });

  tearDown(() => directory.delete(recursive: true));

  test(
    'invalid replacement preserves the working bank and releases notes',
    () async {
      final midi = _ReplacementMidi();
      final service = _playingService(midi);
      addTearDown(service.close);
      await service.playSound(60, 100);

      await service.selectSoundfontFile('${directory.path}/missing.sf2');

      expect(service.soundfontId, 1);
      expect(service.soundfontPath, '/previous.sf2');
      expect(service.soundfontEnabled, isTrue);
      expect(service.soundfontReady, isTrue);
      expect(service.errorMessage, contains('missing.sf2'));
      expect(service.currentlySounding, isEmpty);
      expect(midi.calls, ['on 60 bank 1', 'stop 1']);

      await service.playSound(60, 100);
      expect(midi.calls.last, 'on 60 bank 1');
    },
  );

  test('native load failure keeps the previous bank usable', () async {
    final midi = _ReplacementMidi()
      ..onLoad = (_) => Future.error(StateError('unsupported bank'));
    final service = _playingService(midi);
    addTearDown(service.close);

    await service.selectSoundfontFile(candidatePath);

    expect(service.soundfontId, 1);
    expect(service.soundfontPath, '/previous.sf2');
    expect(service.soundfontReady, isTrue);
    expect(service.soundfontEnabled, isTrue);
    expect(service.errorMessage, contains('unsupported bank'));
    expect(midi.calls, ['stop 1', 'load candidate.sf2']);
    await service.playSound(62, 100);
    expect(midi.calls.last, 'on 62 bank 1');
  });

  test(
    'instrument failure releases only the candidate and allows retry',
    () async {
      final midi = _ReplacementMidi()
        ..onSelect = (_) => Future.error(StateError('piano unavailable'));
      final service = _playingService(midi);
      addTearDown(service.close);

      await service.selectSoundfontFile(candidatePath);

      expect(service.soundfontId, 1);
      expect(service.soundfontPath, '/previous.sf2');
      expect(service.soundfontReady, isTrue);
      expect(service.errorMessage, contains('piano unavailable'));
      expect(midi.calls, [
        'stop 1',
        'load candidate.sf2',
        'select 2',
        'unload 2',
      ]);

      midi.onSelect = null;
      await service.selectSoundfontFile(candidatePath);

      expect(service.soundfontId, 3);
      expect(service.soundfontPath, candidatePath);
      expect(service.errorMessage, isNull);
      expect(midi.calls.last, 'unload 1');
    },
  );

  test(
    'the old bank is unloaded only after the replacement is ready',
    () async {
      final selected = Completer<void>();
      final selecting = Completer<void>();
      final midi = _ReplacementMidi()
        ..onSelect = (_) {
          selecting.complete();
          return selected.future;
        };
      final service = _playingService(midi);
      addTearDown(service.close);

      final replacement = service.selectSoundfontFile(candidatePath);
      await selecting.future;
      expect(service.soundfontId, 1);
      expect(service.soundfontPath, '/previous.sf2');
      expect(midi.calls, ['stop 1', 'load candidate.sf2', 'select 2']);

      selected.complete();
      await replacement;

      expect(service.soundfontId, 2);
      expect(service.soundfontPath, candidatePath);
      expect(service.soundfontReady, isTrue);
      expect(midi.calls.last, 'unload 1');
    },
  );

  test('a later mute remains off when replacement completes', () async {
    final loaded = Completer<int>();
    final loading = Completer<void>();
    final midi = _ReplacementMidi()
      ..onLoad = (_) {
        loading.complete();
        return loaded.future;
      };
    final service = _playingService(midi);
    addTearDown(service.close);
    final replacement = service.selectSoundfontFile(candidatePath);
    await loading.future;

    await service.setSoundfontEnabled(false);
    loaded.complete(2);
    await replacement;

    expect(service.soundfontEnabled, isFalse);
    expect(service.soundfontReady, isTrue);
    await service.playSound(60, 100);
    expect(midi.calls.where((call) => call.startsWith('on ')), isEmpty);
    await service.setSoundfontEnabled(true);
    await service.playSound(60, 100);
    expect(midi.calls.last, 'on 60 bank 2');
    expect(midi.calls.where((call) => call.startsWith('load ')), hasLength(1));
  });

  test(
    'choosing while muted validates the new bank before discarding the old',
    () async {
      final midi = _ReplacementMidi()
        ..onLoad = (_) => Future.error(StateError('invalid sound bank'));
      final service = _playingService(midi)..soundfontEnabled = false;
      addTearDown(service.close);

      await service.selectSoundfontFile(candidatePath);

      expect(service.soundfontId, 1);
      expect(service.soundfontPath, '/previous.sf2');
      expect(service.soundfontEnabled, isFalse);
      expect(service.errorMessage, contains('invalid sound bank'));
      await service.setSoundfontEnabled(true);
      await service.playSound(60, 100);
      expect(midi.calls.last, 'on 60 bank 1');
    },
  );

  test('file selection waits for the initial native load', () async {
    final midi = _ReplacementMidi();
    final service = DelayedSoundfont(midi);
    addTearDown(service.close);
    final enabling = service.setSoundfontEnabled(true);
    final replacement = service.selectSoundfontFile(candidatePath);
    expect(midi.calls, isEmpty);

    service.loaded.complete(1);
    await Future.wait([enabling, replacement]);

    expect(service.loads, 1);
    expect(service.soundfontId, 2);
    expect(midi.calls, [
      'select 1',
      'stop 1',
      'load candidate.sf2',
      'select 2',
      'unload 1',
    ]);
  });

  test('concurrent replacements finish in selection order', () async {
    final firstLoaded = Completer<int>();
    final firstLoading = Completer<void>();
    final secondPath = '${directory.path}/second.sf2';
    await File(candidatePath).copy(secondPath);
    final midi = _ReplacementMidi()
      ..onLoad = (path) {
        if (path == candidatePath) {
          firstLoading.complete();
          return firstLoaded.future;
        }
        return Future.value(3);
      };
    final service = _playingService(midi);
    addTearDown(service.close);
    final first = service.selectSoundfontFile(candidatePath);
    await firstLoading.future;
    final second = service.selectSoundfontFile(secondPath);
    expect(midi.calls.where((call) => call == 'load second.sf2'), isEmpty);

    firstLoaded.complete(2);
    await Future.wait([first, second]);

    expect(service.soundfontId, 3);
    expect(service.soundfontPath, secondPath);
    expect(midi.calls, [
      'stop 1',
      'load candidate.sf2',
      'select 2',
      'unload 1',
      'stop 2',
      'load second.sf2',
      'select 3',
      'unload 2',
    ]);
  });

  test(
    'closing during replacement waits and releases the pending bank',
    () async {
      final loaded = Completer<int>();
      final loading = Completer<void>();
      final midi = _ReplacementMidi()
        ..onLoad = (_) {
          loading.complete();
          return loaded.future;
        };
      final service = _playingService(midi);
      final replacement = service.selectSoundfontFile(candidatePath);
      await loading.future;
      final closing = service.close();
      final secondClosing = service.close();
      expect(identical(closing, secondClosing), isTrue);
      expect(midi.calls, ['stop 1', 'load candidate.sf2']);

      loaded.complete(2);
      await Future.wait([replacement, closing, secondClosing]);

      expect(midi.calls, [
        'stop 1',
        'load candidate.sf2',
        'unload 2',
        'stop 1',
        'dispose',
      ]);
      midi.calls.clear();
      await service.stopAllSounding();
      await service.selectSoundfontFile(candidatePath);
      expect(midi.calls, isEmpty);
    },
  );

  test(
    'late stop commands during old-bank unload target the new bank',
    () async {
      final unloaded = Completer<void>();
      final unloading = Completer<void>();
      final midi = _ReplacementMidi()
        ..onUnload = (_) {
          unloading.complete();
          return unloaded.future;
        };
      final service = _playingService(midi);
      addTearDown(service.close);
      final replacement = service.selectSoundfontFile(candidatePath);
      await unloading.future;

      await service.stopSound(60);
      await service.stopAllSounding();
      expect(midi.calls.sublist(midi.calls.length - 2), [
        'off 60 bank 2',
        'stop 2',
      ]);

      unloaded.complete();
      await replacement;
      expect(service.soundfontId, 2);
      expect(service.errorMessage, isNull);
    },
  );
}
