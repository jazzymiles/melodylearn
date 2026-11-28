import '../models/key_signature.dart';
import '../models/note.dart';

/// Accidental state belongs to a staff and measure, by written name and octave.
class AccidentalState {
  AccidentalState(this.keySignature);
  final KeySignature keySignature;
  final _state = <(String, int), int>{};

  bool shouldShow(Note note) {
    final pitch = note.pitch;
    final key = (pitch.noteName.name, pitch.octave);
    final previous = _state[key];
    final changed = previous == null
        ? keySignature.needsAccidental(pitch)
        : previous != pitch.accidental.semitoneOffset;
    _state[key] = pitch.accidental.semitoneOffset;
    return note.forceShowAccidental ?? changed;
  }
}
