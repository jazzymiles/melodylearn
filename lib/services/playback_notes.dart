import 'dart:async';

/// Owns note lifetimes independently of the cursor moving through the score.
class PlaybackNotes {
  PlaybackNotes({required this.onNoteOn, required this.onNoteOff});

  final void Function(int midi) onNoteOn;
  final void Function(int midi) onNoteOff;
  final Map<int, Set<Timer>> _timers = {};

  void play(int midi, Duration duration) {
    final lifetimes = _timers.putIfAbsent(midi, () => <Timer>{});
    if (lifetimes.isNotEmpty) {
      // Retrigger the attack, but retain an overlapping voice's longer hold.
      onNoteOff(midi);
    }
    onNoteOn(midi);
    late final Timer timer;
    timer = Timer(duration, () {
      lifetimes.remove(timer);
      if (lifetimes.isEmpty) {
        _timers.remove(midi);
        onNoteOff(midi);
      }
    });
    lifetimes.add(timer);
  }

  void cancelAll() {
    for (final lifetimes in _timers.values) {
      for (final timer in lifetimes) {
        timer.cancel();
      }
    }
    _timers.clear();
  }
}
