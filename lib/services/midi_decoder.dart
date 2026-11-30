import 'dart:typed_data';

enum MidiMessageType { noteOn, noteOff, sustain, controlChange }

class DecodedMidiMessage {
  const DecodedMidiMessage({
    required this.type,
    required this.channel,
    required this.data1,
    required this.data2,
  });

  final MidiMessageType type;
  final int channel;
  final int data1;
  final int data2;
}

DecodedMidiMessage? decodeMidiMessage(
  Uint8List data, {
  bool includeControlChanges = false,
}) {
  if (data.length < 3 || data[1] >= 0x80 || data[2] >= 0x80) return null;
  final command = data[0] & 0xf0;
  final channel = data[0] & 0x0f;
  final data1 = data[1] & 0x7f;
  final data2 = data[2] & 0x7f;
  if (command == 0x90 && data2 > 0) {
    return DecodedMidiMessage(
      type: MidiMessageType.noteOn,
      channel: channel,
      data1: data1,
      data2: data2,
    );
  }
  if (command == 0x80 || (command == 0x90 && data2 == 0)) {
    return DecodedMidiMessage(
      type: MidiMessageType.noteOff,
      channel: channel,
      data1: data1,
      data2: data2,
    );
  }
  if (command == 0xb0 && data1 == 64) {
    return DecodedMidiMessage(
      type: MidiMessageType.sustain,
      channel: channel,
      data1: data1,
      data2: data2,
    );
  }
  if (includeControlChanges && command == 0xb0) {
    return DecodedMidiMessage(
      type: MidiMessageType.controlChange,
      channel: channel,
      data1: data1,
      data2: data2,
    );
  }
  return null;
}

/// MIDI packets can contain several messages, a partial message, or running
/// status. Realtime bytes may appear anywhere without interrupting a message.
class MidiDecoder {
  MidiDecoder({this.includeControlChanges = false});

  final bool includeControlChanges;
  int? _status;
  final List<int> _data = [];

  void reset() {
    _status = null;
    _data.clear();
  }

  List<DecodedMidiMessage> add(Uint8List bytes) {
    final messages = <DecodedMidiMessage>[];
    for (final byte in bytes) {
      if (byte >= 0xf8) continue;
      if (byte >= 0x80) {
        reset();
        if (byte < 0xf0) _status = byte;
        continue;
      }
      final status = _status;
      if (status == null) continue;
      _data.add(byte);
      final command = status & 0xf0;
      final length = command == 0xc0 || command == 0xd0 ? 1 : 2;
      if (_data.length < length) continue;
      final message = decodeMidiMessage(
        Uint8List.fromList([status, ..._data]),
        includeControlChanges: includeControlChanges,
      );
      if (message != null) messages.add(message);
      _data.clear();
    }
    return messages;
  }
}
