import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart' as notation;
import '../../models/piece.dart';
import '../../models/music_helpers.dart';
import '../../app/design_tokens.dart';

class MusicNotationScoreView extends StatefulWidget {
  const MusicNotationScoreView({
    super.key,
    required this.piece,
    required this.currentIndex,
    required this.playbackNotes,
    required this.showTargets,
    required this.visibleMeasureCount,
    required this.onSeekToEvent,
    this.handSelection = HandSelection.both,
    this.loopStartMeasure,
    this.loopEndMeasure,
    this.elevatedCard = true,
    this.showHeader = true,
  });

  final Piece piece;
  final int currentIndex;
  final Set<int> playbackNotes;
  final bool showTargets;
  final int visibleMeasureCount;
  final ValueChanged<int> onSeekToEvent;
  final HandSelection handSelection;
  final int? loopStartMeasure;
  final int? loopEndMeasure;
  final bool elevatedCard;
  final bool showHeader;

  @override
  State<MusicNotationScoreView> createState() => _MusicNotationScoreViewState();
}

class _MusicNotationScoreViewState extends State<MusicNotationScoreView> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final piece = widget.piece;
    final currentIndex = widget.currentIndex;
    final visibleMeasureCount = widget.visibleMeasureCount;
    final showTargets = widget.showTargets;
    final playbackNotes = widget.playbackNotes;
    final palette = AppPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final model = _ScoreNotationModel.fromPiece(
          piece: piece,
          currentIndex: currentIndex,
          visibleMeasureCount: visibleMeasureCount,
        );
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final narrow = constraints.maxWidth < 420;
        final cardPadding = widget.elevatedCard && !widget.showHeader
            ? EdgeInsets.symmetric(
                horizontal: narrow ? 4 : 14,
                vertical: constraints.maxHeight < 250 ? 4 : 8,
              )
            : EdgeInsets.symmetric(
                horizontal: widget.showHeader ? 20 : 0,
                vertical: 8,
              );
        final viewportHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : 300.0;
        final contentHeight = math.max(
          0.0,
          viewportHeight - cardPadding.vertical - (widget.elevatedCard ? 2 : 0),
        );
        final scoreHeight = (contentHeight - (widget.showHeader ? 36 : 0))
            .clamp(172.0, 350.0);
        final staffSpace = (scoreHeight / 25).clamp(7.5, 10.0);
        final configBase = notation.NotationConfig(
          width: math.max(
            1,
            constraints.maxWidth -
                cardPadding.horizontal -
                (widget.elevatedCard ? 2 : 0),
          ),
          height: scoreHeight,
          padding: const EdgeInsets.fromLTRB(4, 4, 18, 4),
          staffSpaceSize: staffSpace,
          leftMargin: 18,
          noteWidth: 54,
          measureSpacing: 18,
          noteColor: palette.text,
          staffLineColor: palette.textMuted.withValues(alpha: 0.45),
          activeNoteColor: playbackNotes.isEmpty
              ? palette.target
              : palette.primary,
        );
        final activeTreble = model.activeNotes(
          model.trebleNotes,
          showTargets:
              showTargets && widget.handSelection != HandSelection.left,
          playbackNotes: playbackNotes,
        );
        final activeBass = model.activeNotes(
          model.bassNotes,
          showTargets:
              showTargets && widget.handSelection != HandSelection.right,
          playbackNotes: playbackNotes,
        );

        final pageStart = model.firstMeasureIndex;
        final pageEnd = pageStart + model.trebleMeasures.length - 1;
        final currentMeasure = piece.scoreMeasures.isEmpty
            ? 0
            : piece
                  .measureIndexForEvent(currentIndex)
                  .clamp(0, piece.scoreMeasures.length - 1);
        final activeVisualMeasure =
            (currentMeasure >= pageStart && currentMeasure <= pageEnd)
            ? currentMeasure - pageStart
            : null;

        (int, int)? visibleLoopRange;
        var showLoopA = false;
        var showLoopB = false;
        if (widget.loopStartMeasure != null &&
            widget.loopEndMeasure != null &&
            model.trebleMeasures.isNotEmpty) {
          final lStart = widget.loopStartMeasure!;
          final lEnd = widget.loopEndMeasure!;
          if (lEnd >= pageStart && lStart <= pageEnd) {
            visibleLoopRange = (
              math.max(0, lStart - pageStart),
              math.min(model.trebleMeasures.length - 1, lEnd - pageStart),
            );
            showLoopA = lStart >= pageStart && lStart <= pageEnd;
            showLoopB = lEnd >= pageStart && lEnd <= pageEnd;
          }
        }

        return Container(
          decoration: widget.elevatedCard
              ? BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.border),
                  boxShadow: isDark
                      ? const [
                          BoxShadow(
                            color: Color(0x3D000000),
                            blurRadius: 22,
                            offset: Offset(0, 8),
                          ),
                        ]
                      : AppShadows.primarySurface,
                )
              : BoxDecoration(
                  color: widget.showHeader
                      ? palette.surface
                      : Colors.transparent,
                ),
          padding: cardPadding,
          child: Scrollbar(
            controller: _scrollController,
            child: SingleChildScrollView(
              key: const ValueKey('score-vertical-scroll'),
              controller: _scrollController,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: contentHeight),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.showHeader) ...[
                      Text(
                        '${piece.title}   ${piece.timeSignature}   ${keyName(piece.fifths)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: palette.text,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    notation.GrandStaffNotationView(
                      key: ValueKey((piece, model.firstMeasureIndex)),
                      trebleMeasures: model.trebleMeasures,
                      bassMeasures: model.bassMeasures,
                      activeTrebleNotes: activeTreble,
                      activeBassNotes: activeBass,
                      activeBassNoteColor: playbackNotes.isEmpty
                          ? palette.leftHand
                          : palette.primary,
                      measureLabels: model.measureLabels,
                      followBeat: model.currentBeat,
                      showPlayhead: true,
                      activeMeasureIndex: activeVisualMeasure,
                      loopMeasureRange: visibleLoopRange,
                      showLoopStartBadge: showLoopA,
                      showLoopEndBadge: showLoopB,
                      loopColor: palette.primary,
                      config: configBase,
                      onBeatTap: (beat) {
                        final index = model.nearestEventIndexForBeat(beat);
                        if (index != null) widget.onSeekToEvent(index);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScoreNotationModel {
  const _ScoreNotationModel({
    required this.trebleMeasures,
    required this.bassMeasures,
    required this.trebleNotes,
    required this.bassNotes,
    required this.currentBeat,
    required this.tapTargets,
    required this.measureLabels,
    required this.firstMeasureIndex,
  });

  final List<notation.Measure> trebleMeasures;
  final List<notation.Measure> bassMeasures;
  final List<notation.Note> trebleNotes;
  final List<notation.Note> bassNotes;
  final double currentBeat;
  final List<_ScoreTapTarget> tapTargets;
  final List<String> measureLabels;
  final int firstMeasureIndex;

  int? nearestEventIndexForBeat(double beat) {
    if (tapTargets.isEmpty) return null;
    var nearest = tapTargets.first;
    var nearestDistance = (nearest.beat - beat).abs();
    for (final target in tapTargets.skip(1)) {
      final distance = (target.beat - beat).abs();
      if (distance < nearestDistance) {
        nearest = target;
        nearestDistance = distance;
      }
    }
    return nearest.eventIndex;
  }

  Set<notation.Note> activeNotes(
    List<notation.Note> notes, {
    required bool showTargets,
    required Set<int> playbackNotes,
  }) {
    return notes.where((note) {
      final isCurrent =
          note.startBeat <= currentBeat && note.endBeat > currentBeat;
      return isCurrent &&
          (showTargets || playbackNotes.contains(note.pitch.midiNumber));
    }).toSet();
  }

  static _ScoreNotationModel fromPiece({
    required Piece piece,
    required int currentIndex,
    required int visibleMeasureCount,
  }) {
    final sourceMeasures = piece.scoreMeasures;
    if (sourceMeasures.isEmpty) {
      final empty = _emptyMeasure(piece, 0);
      return _ScoreNotationModel(
        trebleMeasures: [empty],
        bassMeasures: [empty],
        trebleNotes: const [],
        bassNotes: const [],
        currentBeat: 0,
        tapTargets: const [],
        measureLabels: const [],
        firstMeasureIndex: 0,
      );
    }

    final currentMeasure = piece
        .measureIndexForEvent(currentIndex)
        .clamp(0, sourceMeasures.length - 1)
        .toInt();
    final pageSize = math.max(1, visibleMeasureCount);
    final startMeasure = currentMeasure ~/ pageSize * pageSize;
    final endMeasure = math
        .min(sourceMeasures.length, startMeasure + pageSize)
        .toInt();
    final visibleMeasures = sourceMeasures.sublist(startMeasure, endMeasure);
    final trebleMeasures = <notation.Measure>[];
    final bassMeasures = <notation.Measure>[];
    final trebleNotes = <notation.Note>[];
    final bassNotes = <notation.Note>[];
    final tempTapTargets = <(int, double)>[];
    var beatOffset = 0.0;
    var currentBeat = 0.0;

    for (
      var visualIndex = 0;
      visualIndex < visibleMeasures.length;
      visualIndex++
    ) {
      final measure = visibleMeasures[visualIndex];
      final trebleMeasureNotes = <notation.Note>[];
      final bassMeasureNotes = <notation.Note>[];
      final trebleMeasureRests = <notation.Rest>[];
      final bassMeasureRests = <notation.Rest>[];
      final measureBeatLength = _measureBeatLength(measure);

      for (final element in measure.elements) {
        if (element.isGrace) continue;
        final localBeat =
            ((element.tick - measure.startTick) / measure.divisions)
                .clamp(0.0, double.infinity)
                .toDouble();
        final globalBeat = beatOffset + localBeat;
        if (element.isRest) {
          final rest = _restFromElement(element, measure.divisions, globalBeat);
          if (element.staff == 2) {
            bassMeasureRests.add(rest);
          } else {
            trebleMeasureRests.add(rest);
          }
          continue;
        }

        for (final detail in element.notes) {
          final note = _toNotationNote(
            detail,
            measure.fifths,
            measure.divisions,
            globalBeat,
          );
          if (detail.staff == 2) {
            bassMeasureNotes.add(note);
            bassNotes.add(note);
          } else {
            trebleMeasureNotes.add(note);
            trebleNotes.add(note);
          }
        }
      }

      final mappedNumber = visualIndex;
      final isFinalMeasure =
          startMeasure + visualIndex == sourceMeasures.length - 1;
      trebleMeasures.add(
        _measureFor(
          fifths: measure.fifths,
          timeSignature: measure.timeSignature,
          number: mappedNumber,
          notes: trebleMeasureNotes,
          rests: trebleMeasureRests,
          isLast: isFinalMeasure,
        ),
      );
      bassMeasures.add(
        _measureFor(
          fifths: measure.fifths,
          timeSignature: measure.timeSignature,
          number: mappedNumber,
          notes: bassMeasureNotes,
          rests: bassMeasureRests,
          isLast: isFinalMeasure,
        ),
      );
      beatOffset += measureBeatLength;
    }

    for (var eventIndex = 0; eventIndex < piece.events.length; eventIndex++) {
      final event = piece.events[eventIndex];
      if (event.measureIndex < startMeasure ||
          event.measureIndex >= endMeasure) {
        continue;
      }
      final measure = sourceMeasures[event.measureIndex];
      var precedingBeats = 0.0;
      for (var index = startMeasure; index < event.measureIndex; index++) {
        precedingBeats += _measureBeatLength(sourceMeasures[index]);
      }
      final beat =
          precedingBeats +
          (event.sourceTick - measure.startTick) /
              math.max(1, measure.divisions);
      final existing = tempTapTargets.indexWhere((target) => target.$2 == beat);
      if (existing == -1) {
        tempTapTargets.add((eventIndex, beat));
      } else if ((eventIndex - currentIndex).abs() <
          (tempTapTargets[existing].$1 - currentIndex).abs()) {
        tempTapTargets[existing] = (eventIndex, beat);
      }
      if (eventIndex == currentIndex) currentBeat = beat;
    }

    final tapTargets = tempTapTargets
        .map((item) => _ScoreTapTarget(eventIndex: item.$1, beat: item.$2))
        .toList();

    return _ScoreNotationModel(
      trebleMeasures: trebleMeasures,
      bassMeasures: bassMeasures,
      trebleNotes: trebleNotes,
      bassNotes: bassNotes,
      currentBeat: currentBeat,
      tapTargets: tapTargets..sort((a, b) => a.beat.compareTo(b.beat)),
      measureLabels: visibleMeasures
          .map((measure) => measure.number == '0' ? '' : measure.number)
          .toList(),
      firstMeasureIndex: startMeasure,
    );
  }

  static notation.Measure _emptyMeasure(Piece piece, int number) {
    return _measureFor(
      fifths: piece.fifths,
      timeSignature: piece.timeSignature,
      number: number,
      notes: const [],
      rests: const [],
      isLast: true,
    );
  }

  static notation.Measure _measureFor({
    required int fifths,
    required String timeSignature,
    required int number,
    required List<notation.Note> notes,
    required List<notation.Rest> rests,
    required bool isLast,
  }) {
    final time = _timeSignature(timeSignature);
    return notation.Measure(
      number: number,
      timeSignature: notation.TimeSignature(beats: time.$1, beatUnit: time.$2),
      keySignature: notation.KeySignature(accidentals: fifths.clamp(-7, 7)),
      notes: notes,
      rests: rests,
      endBarline: isLast
          ? notation.BarlineType.final_
          : notation.BarlineType.single,
    );
  }

  static notation.Rest _restFromElement(
    ScoreElement element,
    int divisions,
    double startBeat,
  ) {
    return notation.Rest(
      duration: _durationFor(
        type: element.type,
        durationDivisions: element.durationDivisions,
        divisions: divisions,
        dots: element.dots,
        tupletActual: element.tupletActual,
        tupletNormal: element.tupletNormal,
      ),
      startBeat: startBeat,
    );
  }

  static notation.Note _toNotationNote(
    NoteDetail detail,
    int fifths,
    int divisions,
    double startBeat,
  ) {
    return notation.Note(
      pitch: detail.step != null && detail.octave != null
          ? notation.Pitch(
              noteName: notation.NoteName.values.byName(detail.step!),
              octave: detail.octave!,
              accidental: notation.Accidental.values.firstWhere(
                (accidental) => accidental.semitoneOffset == detail.alter,
                orElse: () => notation.Accidental.natural,
              ),
            )
          : notation.Pitch.fromMidiNumber(
              detail.midi.clamp(0, 127),
              preferredAccidental: _preferredAccidental(detail, fifths),
            ),
      duration: _duration(detail, divisions),
      forceShowAccidental: detail.explicitAccidental ? true : null,
      velocity: 90,
      startBeat: startBeat,
      voice: detail.voice,
      tieStart: detail.tieStart,
      tieStop: detail.tieStop,
      beams: detail.beams
          .map(
            (beam) => notation.BeamMark(
              number: beam.number,
              state: _beamState(beam.value),
            ),
          )
          .toList(growable: false),
    );
  }

  static notation.BeamState _beamState(String value) {
    return switch (value) {
      'begin' => notation.BeamState.begin,
      'continue' => notation.BeamState.continue_,
      'end' => notation.BeamState.end,
      'forward hook' => notation.BeamState.forwardHook,
      'backward hook' => notation.BeamState.backwardHook,
      _ => notation.BeamState.continue_,
    };
  }

  static notation.Accidental _preferredAccidental(
    NoteDetail detail,
    int fifths,
  ) {
    return switch (detail.accidental) {
      '♭' || '𝄫' => notation.Accidental.flat,
      '♯' || '𝄪' => notation.Accidental.sharp,
      _ => fifths < 0 ? notation.Accidental.flat : notation.Accidental.sharp,
    };
  }

  static notation.NoteDuration _duration(NoteDetail detail, int divisions) {
    return _durationFor(
      type: detail.type,
      durationDivisions: detail.durationDivisions,
      divisions: divisions,
      dots: detail.dots,
      tupletActual: detail.tupletActual,
      tupletNormal: detail.tupletNormal,
    );
  }

  static notation.NoteDuration _durationFor({
    required String? type,
    required int durationDivisions,
    required int divisions,
    required int dots,
    required int? tupletActual,
    required int? tupletNormal,
  }) {
    final durationType = switch (type) {
      'maxima' => notation.DurationType.maxima,
      'long' => notation.DurationType.long,
      'breve' => notation.DurationType.breve,
      'whole' => notation.DurationType.whole,
      'half' => notation.DurationType.half,
      'quarter' => notation.DurationType.quarter,
      'eighth' => notation.DurationType.eighth,
      '16th' => notation.DurationType.sixteenth,
      '32nd' => notation.DurationType.thirtySecond,
      '64th' => notation.DurationType.sixtyFourth,
      _ => _durationFromDivisions(durationDivisions, divisions),
    };
    final tuplet = tupletActual != null && tupletNormal != null
        ? notation.Tuplet(actualNotes: tupletActual, normalNotes: tupletNormal)
        : null;
    return notation.NoteDuration(
      type: durationType,
      dots: dots.clamp(0, 2),
      tuplet: tuplet,
    );
  }

  static notation.DurationType _durationFromDivisions(
    int duration,
    int divisions,
  ) {
    final quarters = duration / math.max(1, divisions);
    if (quarters >= 4) return notation.DurationType.whole;
    if (quarters >= 2) return notation.DurationType.half;
    if (quarters >= 1) return notation.DurationType.quarter;
    if (quarters >= 0.5) return notation.DurationType.eighth;
    if (quarters >= 0.25) return notation.DurationType.sixteenth;
    if (quarters >= 0.125) return notation.DurationType.thirtySecond;
    return notation.DurationType.sixtyFourth;
  }

  static (int, int) _timeSignature(String value) {
    final parts = value.split('/');
    if (parts.length != 2) return (4, 4);
    return (int.tryParse(parts.first) ?? 4, int.tryParse(parts.last) ?? 4);
  }

  static double _measureBeatLength(ScoreMeasure measure) {
    final length =
        (measure.endTick - measure.startTick) / math.max(1, measure.divisions);
    if (length > 0) return length;
    final time = _timeSignature(measure.timeSignature);
    return time.$1 * (4 / time.$2);
  }
}

class _ScoreTapTarget {
  const _ScoreTapTarget({required this.eventIndex, required this.beat});

  final int eventIndex;
  final double beat;
}
