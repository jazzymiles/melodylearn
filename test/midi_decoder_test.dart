import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/services/midi_decoder.dart';

void main() {
  test('all note and sustain messages in a packet are delivered', () {
    final messages = MidiDecoder().add(
      Uint8List.fromList([
        0x90,
        60,
        100,
        0x90,
        64,
        90,
        0xb0,
        64,
        127,
        0x80,
        60,
        0,
      ]),
    );
    expect(messages.map((m) => m.type), [
      MidiMessageType.noteOn,
      MidiMessageType.noteOn,
      MidiMessageType.sustain,
      MidiMessageType.noteOff,
    ]);
    expect(messages.map((m) => m.data1), [60, 64, 64, 60]);
  });

  test('running status and partial messages survive packet boundaries', () {
    final decoder = MidiDecoder();
    expect(decoder.add(Uint8List.fromList([0x92, 60])), isEmpty);
    final messages = decoder.add(Uint8List.fromList([100, 64, 100, 60, 0]));
    expect(messages.map((m) => m.channel), [2, 2, 2]);
    expect(messages.map((m) => m.type), [
      MidiMessageType.noteOn,
      MidiMessageType.noteOn,
      MidiMessageType.noteOff,
    ]);
  });

  test('realtime bytes do not interrupt notes or running status', () {
    final messages = MidiDecoder().add(
      Uint8List.fromList([0x90, 60, 0xf8, 100, 0xfe, 64, 100]),
    );
    expect(messages.map((m) => m.data1), [60, 64]);
  });

  test('system messages cancel running status and ignore their payload', () {
    final decoder = MidiDecoder();
    final messages = decoder.add(
      Uint8List.fromList([
        0x90,
        60,
        100,
        0xf0,
        60,
        100,
        0xf7,
        64,
        100,
        0x80,
        60,
        0,
      ]),
    );
    expect(messages.map((m) => m.type), [
      MidiMessageType.noteOn,
      MidiMessageType.noteOff,
    ]);
  });

  test('one-byte channel messages do not corrupt subsequent note messages', () {
    final messages = MidiDecoder().add(
      Uint8List.fromList([0xc0, 10, 11, 0xd0, 30, 0x90, 60, 100]),
    );
    expect(messages.single.data1, 60);
  });

  test('device reset drops a partial message and running status', () {
    final decoder = MidiDecoder();
    decoder.add(Uint8List.fromList([0x90, 60]));
    decoder.reset();
    expect(decoder.add(Uint8List.fromList([100, 64, 100])), isEmpty);
  });
}
