import '../app/l10n.dart';
import 'piece.dart';

bool isBlackKey(int midi) {
  return const {1, 3, 6, 8, 10}.contains(midi % 12);
}

String sharpNoteName(int midi) =>
    '${const ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'][midi % 12]}${midi ~/ 12 - 1}';

String writtenNoteName(NoteDetail note) {
  if (note.step == null || note.octave == null) return sharpNoteName(note.midi);
  final accidental = switch (note.alter) {
    -2 => '𝄫',
    -1 => '♭',
    0 => '',
    1 => '♯',
    2 => '𝄪',
    _ => null,
  };
  if (accidental == null) return sharpNoteName(note.midi);
  return '${note.step}$accidental${note.octave}';
}

String keyName(int fifths) {
  const names = {
    -7: ('Cb', 'Ab'),
    -6: ('Gb', 'Eb'),
    -5: ('Db', 'Bb'),
    -4: ('Ab', 'F'),
    -3: ('Eb', 'C'),
    -2: ('Bb', 'G'),
    -1: ('F', 'D'),
    0: ('C', 'A'),
    1: ('G', 'E'),
    2: ('D', 'B'),
    3: ('A', 'F#'),
    4: ('E', 'C#'),
    5: ('B', 'G#'),
    6: ('F#', 'D#'),
    7: ('C#', 'A#'),
  };
  final notes = names[fifths];
  return notes == null
      ? L10n.fifths(fifths)
      : L10n.majorMinor(notes.$1, notes.$2);
}
