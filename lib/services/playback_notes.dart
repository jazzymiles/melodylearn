import 'dart:async';

/// Owns note lifetimes independently of the cursor moving through the score.
class PlaybackNotes {
  PlaybackNotes({required this.onNoteOn, required this.onNoteOff});

  final void Function(int midi) onNoteOn;
  final void Function(int midi) onNoteOff;
  final Map<int, Set<Timer>> _timers = {};
  final Set<Timer> _pendingAttacks = {};

  void play(int midi, Duration duration, {Duration delay = Duration.zero}) {
    if (delay > Duration.zero) {
      late final Timer attack;
      attack = Timer(delay, () {
        _pendingAttacks.remove(attack);
        play(midi, duration);
      });
      _pendingAttacks.add(attack);
      return;
    }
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
    for (final attack in _pendingAttacks) {
      attack.cancel();
    }
    _pendingAttacks.clear();
    for (final lifetimes in _timers.values) {
      for (final timer in lifetimes) {
        timer.cancel();
      }
    }
    _timers.clear();
  }
}
