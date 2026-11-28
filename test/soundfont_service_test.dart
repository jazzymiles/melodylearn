import 'dart:async';
import 'package:flutter_midi_pro/flutter_midi_pro.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/services/soundfont_service.dart';

class FakeMidiPro extends MidiPro {
  final calls = <String>[];
  @override
  Future<void> selectInstrument({
    required int sfId,
    required int program,
    int channel = 0,
    int bank = 0,
  }) async {
    calls.add('select');
  }

  @override
  Future<void> playNote({
    int channel = 0,
    required int key,
    int velocity = 127,
    int sfId = 1,
  }) async {
    calls.add('on $key');
  }

  @override
  Future<void> stopNote({
    int channel = 0,
    required int key,
    int sfId = 1,
  }) async {
    calls.add('off $key');
  }

  @override
  Future<void> setSustain({
    required bool enabled,
    int channel = 0,
    int sfId = 1,
  }) async {
    calls.add('sustain $enabled');
  }

  @override
  Future<void> stopAllNotes({int sfId = 1}) async {
    calls.add('stop');
  }

  @override
  Future<void> playMetronomeClick({bool accent = false}) async {
    calls.add(accent ? 'click!' : 'click');
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
  }
}

class DelayedSoundfont extends SoundfontService {
  DelayedSoundfont(FakeMidiPro midi) : super(midiPro: midi);
  final loaded = Completer<int>();
  int loads = 0;
  @override
  Future<int> loadDefaultSoundfont() {
    loads++;
    return loaded.future;
  }
}

void main() {
  test(
    'rapid enable calls share one native load and preserve a later disable',
    () async {
      final midi = FakeMidiPro();
      final service = DelayedSoundfont(midi);
      final first = service.setSoundfontEnabled(true);
      final second = service.setSoundfontEnabled(true);
      await service.setSoundfontEnabled(false);
      service.loaded.complete(1);
      await Future.wait([first, second]);
      expect(service.loads, 1);
      expect(service.soundfontEnabled, isFalse);
      expect(service.soundfontReady, isTrue);
      expect(midi.calls.where((c) => c == 'select'), hasLength(1));
      await service.close();
    },
  );

  test(
    'close waits for an in-flight load before disposing native resources',
    () async {
      final midi = FakeMidiPro();
      final service = DelayedSoundfont(midi);
      final loading = service.setSoundfontEnabled(true);
      final closing = service.close();
      expect(midi.calls, isEmpty);
      service.loaded.complete(1);
      await Future.wait([loading, closing]);
      expect(midi.calls, ['stop', 'dispose']);
    },
  );

  test(
    'sustain and note commands preserve order within one incoming packet',
    () async {
      final midi = FakeMidiPro();
      final service = DelayedSoundfont(midi);
      service.loaded.complete(1);
      await service.setSoundfontEnabled(true);
      midi.calls.clear();
      final down = service.setSustainPedal(true);
      final note = service.playSound(60, 100);
      final up = service.setSustainPedal(false);
      final release = service.stopSound(60);
      await Future.wait([down, note, up, release]);
      expect(midi.calls, ['sustain true', 'on 60', 'sustain false', 'off 60']);
      await service.close();
    },
  );
}
