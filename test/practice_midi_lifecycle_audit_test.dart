import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/services/soundfont_service.dart';

const _midiChannel = MethodChannel(
  'plugins.invisiblewrench.com/flutter_midi_command',
);

class _RecordingSoundfont extends SoundfontService {
  final calls = <String>[];

  @override
  Future<void> playSound(int midi, int velocity) async => calls.add('on $midi');

  @override
  Future<void> stopSound(int midi) async => calls.add('off $midi');

  @override
  Future<void> setSustainPedal(bool down) async {
    sustainPedalDown = down;
    calls.add('pedal $down');
  }

  @override
  Future<void> close() async => dispose();
}

Map<String, Object> _device(String id, {bool connected = true}) => {
  'id': id,
  'name': id,
  'type': 'native',
  'connected': connected.toString(),
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late _RecordingSoundfont soundfont;
  late PracticeController controller;
  late List<Map<String, Object>> devices;

  void packet(String deviceId, List<int> bytes) =>
      controller.handleMidiBytes(Uint8List.fromList(bytes), deviceId: deviceId);

  setUp(() {
    devices = [_device('a'), _device('b')];
    soundfont = _RecordingSoundfont();
    controller = PracticeController(soundfont: soundfont);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _midiChannel,
      (call) async => call.method == 'getDevices' ? devices : null,
    );
  });

  tearDown(() {
    controller.dispose();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_midiChannel, null);
  });

  test('pedal ownership is independent across MIDI devices and channels', () {
    packet('a', [0xb0, 64, 127, 0xb1, 64, 127]);
    packet('b', [0xb0, 64, 127]);
    packet('a', [0xb0, 64, 0, 0xb1, 64, 0]);
    expect(soundfont.sustainPedalDown, isTrue);
    expect(soundfont.calls, ['pedal true']);

    packet('b', [0xb0, 64, 0]);
    expect(soundfont.sustainPedalDown, isFalse);
    expect(soundfont.calls, ['pedal true', 'pedal false']);
  });

  test('an unrelated or duplicate pedal release cannot cancel a hold', () {
    packet('a', [0xb0, 64, 127, 64, 127]);
    packet('b', [0xb0, 64, 0, 64, 0]);
    expect(soundfont.sustainPedalDown, isTrue);
    expect(soundfont.calls, ['pedal true']);
  });

  test(
    'selected device disconnect preserves other input and its pedal',
    () async {
      controller.connectedDevice = MidiDevice('a', 'a', 'native', true);
      packet('a', [0x90, 60, 100, 0x90, 62, 100, 0xb0, 64, 127]);
      packet('b', [0x90, 60, 100, 0x90, 64, 100, 0xb0, 64, 127]);
      controller.pressNote(65);
      soundfont.calls.clear();

      devices = [_device('b')];
      await controller.refreshMidiDevices();
      expect(controller.connectedDevice, isNull);
      expect(controller.pressedKeys, {60, 64, 65});
      expect(controller.midiDecoders.keys, ['b']);
      expect(soundfont.sustainPedalDown, isTrue);
      expect(soundfont.calls, ['off 62']);

      packet('b', [0x80, 60, 0, 0x80, 64, 0, 0xb0, 64, 0]);
      expect(controller.pressedKeys, {65});
      expect(soundfont.sustainPedalDown, isFalse);
    },
  );

  test('unselected device disconnect releases its notes and pedal', () async {
    controller.connectedDevice = MidiDevice('b', 'b', 'native', true);
    packet('a', [0x90, 60, 100, 0xb0, 64, 127]);
    packet('b', [0x90, 64, 100]);
    soundfont.calls.clear();

    devices = [_device('b')];
    await controller.refreshMidiDevices();
    expect(controller.connectedDevice?.id, 'b');
    expect(controller.pressedKeys, {64});
    expect(soundfont.calls, ['off 60', 'pedal false']);
  });

  test('a discoverable but disconnected device releases held inputs', () async {
    controller.connectedDevice = MidiDevice('a', 'a', 'native', true);
    packet('a', [0x90, 60, 100, 0xb0, 64, 127]);
    soundfont.calls.clear();

    devices = [_device('a', connected: false)];
    await controller.refreshMidiDevices();
    expect(controller.connectedDevice, isNull);
    expect(controller.pressedKeys, isEmpty);
    expect(soundfont.calls, ['off 60', 'pedal false']);
  });

  test(
    'disconnect preserves a local pedal and discards stale MIDI bytes',
    () async {
      await controller.setSustainPedal(true);
      packet('a', [0xb0, 64, 127, 0x90, 60]);
      packet('b', [0x90, 64]);
      devices = [_device('b')];
      await controller.refreshMidiDevices();

      packet('a', [100]);
      packet('b', [100]);
      expect(controller.pressedKeys, {64});
      expect(soundfont.sustainPedalDown, isTrue);
      await controller.setSustainPedal(false);
      expect(soundfont.sustainPedalDown, isFalse);
    },
  );

  test(
    'an older device refresh cannot release a newly confirmed keyboard',
    () async {
      final oldSnapshot = Completer<Object?>();
      final newSnapshot = Completer<Object?>();
      var requestCount = 0;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _midiChannel,
        (_) => requestCount++ == 0 ? oldSnapshot.future : newSnapshot.future,
      );
      packet('a', [0x90, 60, 100]);
      controller.connectedDevice = MidiDevice('a', 'a', 'native', true);
      final oldRefresh = controller.refreshMidiDevices();
      final newRefresh = controller.refreshMidiDevices();

      newSnapshot.complete([_device('a')]);
      await newRefresh;
      oldSnapshot.complete([]);
      await oldRefresh;
      expect(controller.connectedDevice?.id, 'a');
      expect(controller.midiDevices.map((device) => device.id), ['a']);
      expect(controller.pressedKeys, {60});
    },
  );

  test(
    'a stale refresh failure does not overwrite a successful refresh',
    () async {
      final oldSnapshot = Completer<void>();
      var requestCount = 0;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _midiChannel,
        (_) async {
          if (requestCount++ == 0) {
            await oldSnapshot.future;
            throw PlatformException(code: 'stale');
          }
          return [_device('a')];
        },
      );
      final oldRefresh = controller.refreshMidiDevices();
      await controller.refreshMidiDevices();
      oldSnapshot.complete();
      await oldRefresh;
      expect(controller.midiError, isNull);
      expect(controller.midiDevices.map((device) => device.id), ['a']);
    },
  );

  test(
    'a preconnection refresh cannot undo a completed MIDI connection',
    () async {
      final oldSnapshot = Completer<Object?>();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _midiChannel,
        (call) async => call.method == 'getDevices' ? oldSnapshot.future : null,
      );
      final refresh = controller.refreshMidiDevices();
      await controller.connectMidiDevice(MidiDevice('a', 'a', 'native', false));
      packet('a', [0x90, 60, 100]);
      oldSnapshot.complete([]);
      await refresh;
      expect(controller.connectedDevice?.id, 'a');
      expect(controller.pressedKeys, {60});
    },
  );
}
