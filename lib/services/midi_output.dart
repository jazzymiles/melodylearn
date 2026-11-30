import 'dart:async';
import 'package:flutter/services.dart';

/// The macOS virtual MIDI source uses channel 1 for MelodyLearn's piano.
class MidiOutput {
  MidiOutput({required this.onError});

  static const _channel = OptionalMethodChannel('melodylearn/midi_output');
  final void Function(Object error) onError;
  final _held = <int>{};
  bool _pedal = false;
  String? _sourceId;

  bool get available => _sourceId != null;

  Future<String?> querySourceId() => _channel.invokeMethod<String>('sourceId');

  void useSource(String? sourceId) {
    if (_sourceId == sourceId) return;
    _sourceId = sourceId;
    _held.clear();
    _pedal = false;
  }

  // flutter_midi_command identifies a virtual input as "destination:source".
  bool isOwnInput(String deviceId) =>
      available && deviceId.endsWith(':$_sourceId');

  void noteOn(int pitch, int velocity, {required bool pedalDown}) {
    if (!available || !_held.add(pitch)) return;
    sustain(pedalDown);
    _send(0x90, pitch, velocity.clamp(1, 127));
  }

  void noteOff(int pitch) {
    if (!_held.remove(pitch)) return;
    _send(0x80, pitch, 0);
  }

  void sustain(bool down) {
    if (!available || _pedal == down) return;
    _pedal = down;
    _send(0xb0, 64, down ? 127 : 0);
  }

  void stopAll() {
    for (final pitch in _held) {
      _send(0x80, pitch, 0);
    }
    _held.clear();
    sustain(false);
  }

  void _send(int status, int data1, int data2) {
    // MethodChannel preserves dispatch order. Do not wait for the previous
    // native reply to send the next note of a chord or a short ornament.
    final message = Uint8List.fromList([status, data1, data2]);
    unawaited(_channel.invokeMethod<void>('send', message).catchError(onError));
  }
}
