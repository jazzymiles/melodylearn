import '../app/l10n.dart';
import 'dart:math' as math;
import '../models/piece.dart';

/// Expands barline repeats into playback time while keeping source engraving intact.
class ScoreTimeline {
  ScoreTimeline(
    this.events,
    this.tempos,
    this.totalTicks,
    this.gracesByStepTick,
  );
  final List<PracticeEvent> events;
  final List<TempoChange> tempos;
  final int totalTicks;
  final Map<int, List<PlaybackGrace>> gracesByStepTick;

  static List<int> measureOrder(List<ScoreMeasure> measures) {
    final stack = <int>[];
    final pairs = <int, int>{};
    var implicitStart = 0;
    for (var i = 0; i < measures.length; i++) {
      if (measures[i].repeatStart) stack.add(i);
      if (measures[i].repeatTimes > 0) {
        final start = stack.isEmpty ? implicitStart : stack.removeLast();
        pairs[start] = i;
        implicitStart = i + 1;
      }
    }
    final result = <int>[];
    void visit(int start, int end, {int? pass, int? skipRepeat}) {
      var i = start;
      var endingPass = pass ?? 1;
      while (i <= end) {
        final repeatEnd = pairs[i];
        if (repeatEnd != null && repeatEnd <= end && i != skipRepeat) {
          final times = measures[repeatEnd].repeatTimes;
          for (var p = 1; p <= times; p++) {
            visit(i, repeatEnd, pass: p, skipRepeat: i);
          }
          if (pass == null) endingPass = times;
          i = repeatEnd + 1;
          continue;
        }
        final endings = measures[i].endingNumbers;
        if (endings.isEmpty || endings.contains(endingPass)) result.add(i);
        if (result.length > 100000) {
          throw FormatException(L10n.tooManyRepeats);
        }
        i++;
      }
    }

    visit(0, measures.length - 1);
    return result;
  }

  static ScoreTimeline build(
    List<ScoreMeasure> measures,
    List<TempoChange> sourceTempos,
  ) {
    final order = measureOrder(measures);
    final attacks = <_Attack>[];
    final graces = <PlaybackGrace>[];
    final ties = <(int, String, int), _Attack>{};
    final tempos = <TempoChange>[];
    var tick = 0;
    var bpm = 72;
    int? previousMeasureIndex;
    final sortedTempos = [...sourceTempos]
      ..sort((a, b) => a.tick.compareTo(b.tick));
    for (final measureIndex in order) {
      final measure = measures[measureIndex];
      final shift = tick - measure.startTick;
      for (final grace in measure.playbackGraces) {
        final end = grace.endTick + shift;
        if (end > 0) {
          graces.add((
            tick: math.max(0, grace.tick + shift),
            endTick: end,
            note: grace.note,
          ));
        }
      }
      // A backward jump restores the section's original tempo. Forward jumps
      // over an ending retain the played tempo, ignoring markings in that ending.
      final restarting =
          previousMeasureIndex == null || measureIndex <= previousMeasureIndex;
      final atStart = sortedTempos
          .where(
            (change) => restarting
                ? change.tick <= measure.startTick
                : change.tick == measure.startTick,
          )
          .lastOrNull;
      bpm = atStart?.bpm ?? (restarting ? 72 : bpm);
      tempos.add(TempoChange(tick, bpm));
      for (final change in sortedTempos.where(
        (t) => t.tick > measure.startTick && t.tick < measure.endTick,
      )) {
        tempos.add(
          TempoChange(tick + change.tick - measure.startTick, change.bpm),
        );
        bpm = change.bpm;
      }
      final elements = [...measure.elements]
        ..sort((a, b) => a.tick.compareTo(b.tick));
      for (final element in elements) {
        if (element.isGrace) continue;
        for (final detail in element.notes) {
          final onset = tick + element.tick - measure.startTick;
          final key = (detail.staff, detail.voice, detail.midi);
          final previous = ties[key];
          if (detail.tieStop &&
              previous != null &&
              previous.tick + previous.duration == onset) {
            previous.duration += detail.durationDivisions;
            if (!detail.tieStart) ties.remove(key);
          } else {
            final attack = _Attack(onset, element.tick, detail);
            attacks.add(attack);
            if (detail.tieStart) {
              ties[key] = attack;
            } else {
              ties.remove(key);
            }
          }
        }
      }
      tick += measure.endTick - measure.startTick;
      previousMeasureIndex = measureIndex;
    }
    final byTick = <int, List<_Attack>>{};
    for (final attack in attacks) {
      byTick.putIfAbsent(attack.tick, () => []).add(attack);
    }
    final events = byTick.entries.map((entry) {
      final notes =
          entry.value.map((a) => a.detail.withDuration(a.duration)).toList()
            ..sort((a, b) => a.midi.compareTo(b.midi));
      return PracticeEvent(
        tick: entry.key,
        sourceTick: entry.value.first.sourceTick,
        durationDivisions: notes
            .map((n) => n.durationDivisions)
            .reduce(math.max),
        noteDetails: notes,
        measureIndex: notes.first.measureIndex,
      );
    }).toList()..sort((a, b) => a.tick.compareTo(b.tick));
    // Assign each ornament to the playback step that spans its sounding onset.
    // Tick zero also covers an opening rest before the first practice attack.
    final gracesByStepTick = <int, List<PlaybackGrace>>{};
    graces.sort((a, b) => a.tick.compareTo(b.tick));
    var nextEvent = 0;
    var stepTick = 0;
    for (final grace in graces) {
      while (nextEvent < events.length &&
          events[nextEvent].tick <= grace.tick) {
        stepTick = events[nextEvent++].tick;
      }
      gracesByStepTick.putIfAbsent(stepTick, () => []).add(grace);
    }
    return ScoreTimeline(events, tempos, tick, gracesByStepTick);
  }
}

class _Attack {
  _Attack(this.tick, this.sourceTick, this.detail)
    : duration = detail.durationDivisions;
  final int tick, sourceTick;
  final NoteDetail detail;
  int duration;
}
