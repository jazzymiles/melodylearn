import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/models/piece.dart';
import 'package:melodylearn/services/mxl_parser.dart';
import 'package:melodylearn/services/soundfont_service.dart';

import 'soundfont_service_test.dart' show FakeMidiPro;

class _TestPiano extends SoundfontService {
  _TestPiano() : super(midiPro: FakeMidiPro());

  @override
  Future<int> loadDefaultSoundfont() async => 1;
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const output = MethodChannel('melodylearn/midi_output');
  const input = MethodChannel(
    'plugins.invisiblewrench.com/flutter_midi_command',
  );
  late List<List<int>> messages;
  late List<String> inputCalls;
  late List<Map<String, String>> devices;
  String? endpoint;
  Completer<void>? response;

  PracticeController createController() {
    final controller = PracticeController(soundfont: _TestPiano());
    addTearDown(() {
      if (controller.mounted) controller.dispose();
    });
    return controller;
  }

  setUp(() {
    messages = [];
    inputCalls = [];
    devices = [];
    endpoint = '42';
    response = null;
    messenger.setMockMethodCallHandler(output, (call) async {
      if (call.method == 'sourceId') return endpoint;
      if (call.method != 'send') throw MissingPluginException(call.method);
      messages.add((call.arguments as Uint8List).toList());
      await response?.future;
      return null;
    });
    messenger.setMockMethodCallHandler(input, (call) async {
      inputCalls.add(call.method);
      return call.method == 'getDevices' ? devices : null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(input, null);
    messenger.setMockMethodCallHandler(output, null);
  });

  test(
    'discovers availability and excludes its own source by endpoint ID',
    () async {
      final controller = createController();
      for (final id in [':42', '89:42', ':21']) {
        devices.add({
          'id': id,
          'type': 'virtual',
          'name': 'MelodyLearn',
          'connected': 'true',
        });
      }
      await controller.refreshMidiDevices();
      expect(controller.midiOutputAvailable, isTrue);
      expect(controller.midiDevices.map((d) => d.id), [':21']);
      await controller.connectMidiDevice(
        MidiDevice('89:42', 'MelodyLearn', 'virtual', true),
      );
      expect(inputCalls, ['getDevices']);
      controller.handleMidiBytes(
        Uint8List.fromList([0x90, 60, 80]),
        deviceId: ':42',
      );
      expect(controller.pressedKeys, isEmpty);
      expect(messages, isEmpty);
      endpoint = null;
      await controller.refreshMidiDevices();
      expect(controller.midiOutputAvailable, isFalse);
    },
  );

  test(
    'muted local piano merges live key and pedal owners in send order',
    () async {
      final controller = createController();
      await controller.refreshMidiDevices();
      expect(controller.soundfontEnabled, isFalse);
      response = Completer<void>();
      controller.pressComputerKey(60, velocity: 79);
      controller.pressNote(60);
      controller.handleMidiBytes(
        Uint8List.fromList([0x92, 60, 66, 64, 105, 0xb2, 64, 111]),
        deviceId: 'usb',
      );
      await controller.setSustainPedal(true);
      controller.releaseComputerKey(60);
      controller.releaseNote(60);
      expect(messages, [
        [0x90, 60, 79],
        [0x90, 64, 105],
        [0xb0, 64, 127],
      ]);
      // Disconnect the keyboard while the local pedal is still down.
      await controller.refreshMidiDevices();
      await controller.setSustainPedal(false);
      expect(messages.sublist(3), [
        [0x80, 60, 0],
        [0x80, 64, 0],
        [0xb0, 64, 0],
      ]);
      response!.complete();
    },
  );

  test('muting or restoring the sampler leaves the DAW note held', () async {
    final controller = createController();
    await controller.refreshMidiDevices();
    await controller.setSoundfontEnabled(true);
    expect(controller.soundfontReady, isTrue);
    controller.pressNote(69, velocity: 90);
    await controller.setSoundfontEnabled(false);
    expect(controller.soundfontEnabled, isFalse);
    await controller.setSoundfontEnabled(true);
    expect(messages, [
      [0x90, 69, 90],
    ]);
    controller.releaseNote(69);
    expect(messages.last, [0x80, 69, 0]);
  });

  testWidgets(
    'Listen sends timed chords and grace notes while muted, then releases on seek and pause',
    (tester) async {
      final controller = createController();
      await controller.refreshMidiDevices();
      final score = File('musicfiles/Gnossienne_No._1.mxl');
      controller.piece = MxlParser.parse(score.readAsBytesSync(), score.path);
      controller.tempo = 100;
      controller.togglePlayback();
      expect(messages.first, [0x90, 41, 96]);
      controller.pressNote(41);
      controller.releaseNote(41);
      expect(messages, [
        [0x90, 41, 96],
      ]);
      await tester.pump(const Duration(milliseconds: 600));
      for (final pitch in [56, 60, 65, 72]) {
        expect(messages, contains(equals([0x90, pitch, 96])));
      }
      await controller.setSoundfontEnabled(false);
      await tester.pump(const Duration(microseconds: 1731249));
      final beforeGrace = messages.length;
      await tester.pump(const Duration(microseconds: 1));
      expect(messages.sublist(beforeGrace), [
        [0x80, 72, 0],
        [0x90, 72, 96],
      ]);
      await tester.pump(const Duration(microseconds: 68750));
      expect(
        messages.sublist(beforeGrace + 2),
        contains(equals([0x80, 72, 0])),
      );
      controller.seekToEvent(0);
      expect(messages.last, [0x90, 41, 96]);
      controller.togglePlayback();
      expect(messages.last, [0x80, 41, 0]);
      final count = messages.length;
      await tester.pump(const Duration(seconds: 3));
      expect(messages.length, count);
    },
  );

  test(
    'workspace change and dispose release held notes and sustain exactly once',
    () async {
      final controller = createController();
      await controller.refreshMidiDevices();
      controller.pressNote(62);
      await controller.setSustainPedal(true);
      controller.setWorkspace(StudioWorkspace.trainer);
      expect(messages.sublist(2), [
        [0x80, 62, 0],
        [0xb0, 64, 0],
      ]);
      messages.clear();
      controller.pressComputerKey(65);
      controller.dispose();
      controller.releaseComputerKey(65);
      expect(messages, [
        [0x90, 65, 104],
        [0x80, 65, 0],
      ]);
    },
  );
}
