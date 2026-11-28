import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../geometry/staff_position.dart';
import '../geometry/staff_units.dart';
import '../layout/grand_staff_layout.dart';
import '../models/measure.dart';
import '../models/note.dart';
import '../rendering/barline_renderer.dart';
import '../rendering/accidental_state.dart';
import '../rendering/clef_renderer.dart';
import '../rendering/key_signature_renderer.dart';
import '../rendering/note_renderer.dart';
import '../rendering/stem_renderer.dart';
import '../rendering/time_signature_renderer.dart';
import 'notation_view.dart';

class GrandStaffNotationView extends StatelessWidget {
  const GrandStaffNotationView({
    super.key,
    required this.trebleMeasures,
    required this.bassMeasures,
    this.activeTrebleNotes = const {},
    this.activeBassNotes = const {},
    this.activeBassNoteColor,
    this.measureLabels = const [],
    this.followBeat,
    this.showPlayhead = false,
    this.activeMeasureIndex,
    this.loopMeasureRange,
    this.showLoopStartBadge = false,
    this.showLoopEndBadge = false,
    this.loopColor,
    this.onBeatTap,
    this.config = const NotationConfig(),
  }) : assert(trebleMeasures.length == bassMeasures.length);

  final List<Measure> trebleMeasures;
  final List<Measure> bassMeasures;
  final Set<Note> activeTrebleNotes;
  final Set<Note> activeBassNotes;
  final Color? activeBassNoteColor;
  final List<String> measureLabels;
  final double? followBeat;
  final bool showPlayhead;
  final int? activeMeasureIndex;
  final (int, int)? loopMeasureRange;
  final bool showLoopStartBadge;
  final bool showLoopEndBadge;
  final Color? loopColor;
  final ValueChanged<double>? onBeatTap;
  final NotationConfig config;

  @override
  Widget build(BuildContext context) {
    final configuredViewportWidth = config.width == null
        ? 0.0
        : math.max(1.0, config.width! - config.padding.horizontal);
    final layout = GrandStaffLayoutEngine.calculate(
      trebleMeasures: trebleMeasures,
      bassMeasures: bassMeasures,
      staffSpaceSize: config.staffSpaceSize,
      leftMargin: config.leftMargin,
      pixelsPerBeat: config.noteWidth,
      measureSpacing: config.measureSpacing,
      minimumContentWidth: configuredViewportWidth,
    );
    final viewportWidth = math.max(
      1.0,
      (config.width ?? layout.contentWidth) - config.padding.horizontal,
    );
    final paintWidth = math.max(viewportWidth, layout.contentWidth);
    final paintHeight = math.max(
      180.0,
      (config.height ?? 280) - config.padding.vertical,
    );
    final followX = followBeat == null
        ? null
        : layout.measures
              .map((measure) => measure.xForBeat(followBeat!))
              .whereType<double>()
              .firstOrNull;

    final score = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: onBeatTap == null
          ? null
          : (details) {
              final beat = layout.nearestBeatForX(details.localPosition.dx);
              if (beat != null) onBeatTap!(beat);
            },
      child: SizedBox(
        width: paintWidth,
        height: paintHeight,
        child: CustomPaint(
          painter: _GrandStaffPainter(
            trebleMeasures: trebleMeasures,
            bassMeasures: bassMeasures,
            activeTrebleNotes: activeTrebleNotes,
            activeBassNotes: activeBassNotes,
            activeBassNoteColor: activeBassNoteColor,
            measureLabels: measureLabels,
            playheadX: showPlayhead ? followX : null,
            activeMeasureIndex: activeMeasureIndex,
            loopMeasureRange: loopMeasureRange,
            showLoopStartBadge: showLoopStartBadge,
            showLoopEndBadge: showLoopEndBadge,
            loopColor: loopColor,
            config: config,
            layout: layout,
          ),
        ),
      ),
    );

    return SizedBox(
      width: config.width,
      height: config.height,
      child: Padding(
        padding: config.padding,
        child: _ScoreHorizontalViewport(followX: followX, child: score),
      ),
    );
  }
}

class _ScoreHorizontalViewport extends StatefulWidget {
  const _ScoreHorizontalViewport({required this.child, this.followX});

  final Widget child;
  final double? followX;

  @override
  State<_ScoreHorizontalViewport> createState() =>
      _ScoreHorizontalViewportState();
}

class _ScoreHorizontalViewportState extends State<_ScoreHorizontalViewport> {
  final _controller = ScrollController();
  double? _lastFollowX;
  double? _lastViewportWidth;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients || widget.followX == null) {
        return;
      }
      final position = _controller.position;
      final x = widget.followX!;
      final width = position.viewportDimension;
      if (x == _lastFollowX && width == _lastViewportWidth) return;
      _lastFollowX = x;
      _lastViewportWidth = width;
      final inset = math.min(40.0, width / 4);
      if (x < position.pixels + inset || x > position.pixels + width - inset) {
        _controller.jumpTo(
          (x - width * 0.35).clamp(0.0, position.maxScrollExtent),
        );
      }
    });
    return SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      child: widget.child,
    );
  }
}

class _GrandStaffPainter extends CustomPainter {
  _GrandStaffPainter({
    required this.trebleMeasures,
    required this.bassMeasures,
    required this.activeTrebleNotes,
    required this.activeBassNotes,
    this.activeBassNoteColor,
    required this.measureLabels,
    this.playheadX,
    this.activeMeasureIndex,
    this.loopMeasureRange,
    this.showLoopStartBadge = false,
    this.showLoopEndBadge = false,
    this.loopColor,
    required this.config,
    required this.layout,
  });

  final List<Measure> trebleMeasures;
  final List<Measure> bassMeasures;
  final Set<Note> activeTrebleNotes;
  final Set<Note> activeBassNotes;
  final Color? activeBassNoteColor;
  final List<String> measureLabels;
  final double? playheadX;
  final int? activeMeasureIndex;
  final (int, int)? loopMeasureRange;
  final bool showLoopStartBadge;
  final bool showLoopEndBadge;
  final Color? loopColor;
  final NotationConfig config;
  final GrandStaffLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    if (trebleMeasures.isEmpty) return;

    final bassActiveColor = activeBassNoteColor ?? config.activeNoteColor;
    final noteRenderer = NoteRenderer(
      staffSpaceSize: config.staffSpaceSize,
      color: config.noteColor,
      activeColor: config.activeNoteColor,
      staffLineColor: config.staffLineColor,
    );
    final bassNoteRenderer = NoteRenderer(
      staffSpaceSize: config.staffSpaceSize,
      color: config.noteColor,
      activeColor: bassActiveColor,
      staffLineColor: config.staffLineColor,
    );
    final clefRenderer = ClefRenderer(
      staffSpaceSize: config.staffSpaceSize,
      color: config.noteColor,
    );
    final keyRenderer = KeySignatureRenderer(
      staffSpaceSize: config.staffSpaceSize,
      color: config.noteColor,
    );
    final timeRenderer = TimeSignatureRenderer(
      staffSpaceSize: config.staffSpaceSize,
      color: config.noteColor,
    );
    final barlineRenderer = BarlineRenderer(
      staffSpaceSize: config.staffSpaceSize,
      color: config.noteColor,
    );

    final staffHeight = noteRenderer.staffRenderer.height;
    final interStaffGap = config.staffSpaceSize * 7;
    final systemHeight = staffHeight * 2 + interStaffGap;
    final trebleTop = math.max(0.0, (size.height - systemHeight) / 2);
    final bassTop = trebleTop + staffHeight + interStaffGap;
    final trebleOrigin = Offset(config.leftMargin, trebleTop);
    final bassOrigin = Offset(config.leftMargin, bassTop);
    final staffWidth = layout.measures.isEmpty
        ? config.staffSpaceSize * 8
        : layout.measures.last.endX - config.leftMargin;

    // 1. A-B Loop Region Overlay (behind staves)
    if (loopMeasureRange != null &&
        loopColor != null &&
        layout.measures.isNotEmpty) {
      final startIdx = loopMeasureRange!.$1.clamp(0, layout.measures.length - 1);
      final endIdx = loopMeasureRange!.$2.clamp(0, layout.measures.length - 1);
      final loopLeft = layout.measures[startIdx].startX;
      final loopRight = layout.measures[endIdx].endX;
      final loopTop = math.max(4.0, trebleTop - config.staffSpaceSize * 2.0);
      final loopBottom = math.min(
        size.height - 4.0,
        bassTop + staffHeight + config.staffSpaceSize * 1.8,
      );
      final loopRect = RRect.fromRectAndRadius(
        Rect.fromLTRB(loopLeft, loopTop, loopRight, loopBottom),
        const Radius.circular(8),
      );
      canvas.drawRRect(
        loopRect,
        Paint()..color = loopColor!.withValues(alpha: 0.065),
      );
      _paintDashedRRect(
        canvas,
        loopRect,
        Paint()
          ..color = loopColor!.withValues(alpha: 0.36)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      if (showLoopStartBadge) {
        _paintLoopBadge(canvas, Offset(loopLeft, math.max(0.0, loopTop - 7)), 'A', loopColor!);
      }
      if (showLoopEndBadge) {
        _paintLoopBadge(
          canvas,
          Offset(math.max(loopLeft + 20, loopRight - 18), math.max(0.0, loopTop - 7)),
          'B',
          loopColor!,
        );
      }
    }

    // 2. Active Measure Soft Studio Highlight
    if (activeMeasureIndex != null &&
        activeMeasureIndex! >= 0 &&
        activeMeasureIndex! < layout.measures.length) {
      final mLayout = layout.measures[activeMeasureIndex!];
      final barTop = math.max(6.0, trebleTop - config.staffSpaceSize * 1.4);
      final barBottom = math.min(
        size.height - 6.0,
        bassTop + staffHeight + config.staffSpaceSize * 1.4,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(mLayout.startX + 1, barTop, mLayout.endX - 1, barBottom),
          const Radius.circular(6),
        ),
        Paint()..color = config.activeNoteColor.withValues(alpha: 0.058),
      );
    }

    noteRenderer.staffRenderer.paint(canvas, trebleOrigin, staffWidth);
    noteRenderer.staffRenderer.paint(canvas, bassOrigin, staffWidth);

    final firstMeasure = trebleMeasures.first;
    final clefWidth = math.max(
      clefRenderer.getWidth(ClefType.treble),
      clefRenderer.getWidth(ClefType.bass),
    );
    var headerX = config.leftMargin;
    clefRenderer.paint(canvas, headerX, trebleTop, ClefType.treble);
    clefRenderer.paint(canvas, headerX, bassTop, ClefType.bass);
    headerX += clefWidth + config.staffSpaceSize * 1.15;

    if (firstMeasure.keySignature.accidentals != 0) {
      keyRenderer.paint(
        canvas,
        headerX,
        trebleTop,
        firstMeasure.keySignature,
        ClefType.treble,
      );
      keyRenderer.paint(
        canvas,
        headerX,
        bassTop,
        firstMeasure.keySignature,
        ClefType.bass,
      );
      headerX +=
          keyRenderer.getWidth(firstMeasure.keySignature) +
          config.staffSpaceSize * 0.75;
    }

    timeRenderer.paint(canvas, headerX, trebleTop, firstMeasure.timeSignature);
    timeRenderer.paint(canvas, headerX, bassTop, firstMeasure.timeSignature);

    final systemBarPaint = Paint()
      ..color = config.staffLineColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(config.leftMargin, trebleTop),
      Offset(config.leftMargin, bassTop + staffHeight),
      systemBarPaint,
    );

    // 3. Vertical Playhead Cursor (behind noteheads so glyphs remain razor sharp)
    if (playheadX != null) {
      final pTop = math.max(6.0, trebleTop - config.staffSpaceSize * 1.5);
      final pBottom = math.min(
        size.height - 6.0,
        bassTop + staffHeight + config.staffSpaceSize * 1.3,
      );
      final lineRect = Rect.fromLTRB(playheadX! - 1, pTop, playheadX! + 1, pBottom);
      final linePaint = Paint()
        ..strokeWidth = 1.8
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            config.activeNoteColor.withValues(alpha: 0.12),
            config.activeNoteColor.withValues(alpha: 0.85),
            bassActiveColor.withValues(alpha: 0.85),
            bassActiveColor.withValues(alpha: 0.12),
          ],
          stops: const [0.0, 0.18, 0.82, 1.0],
        ).createShader(lineRect);
      canvas.drawLine(
        Offset(playheadX!, pTop + 4),
        Offset(playheadX!, pBottom),
        linePaint,
      );
      canvas.drawCircle(
        Offset(playheadX!, pTop + 3.5),
        3.2,
        Paint()..color = config.activeNoteColor,
      );
    }

    for (var index = 0; index < layout.measures.length; index++) {
      final measureLayout = layout.measures[index];
      if (index < measureLabels.length && measureLabels[index].isNotEmpty) {
        final label = TextPainter(
          text: TextSpan(
            text: measureLabels[index],
            style: TextStyle(
              fontFamily: 'Arial',
              fontSize: 11,
              color: config.noteColor.withValues(alpha: 0.48),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(
          canvas,
          Offset(
            measureLayout.startX,
            math.max(0.0, trebleTop - config.staffSpaceSize * 3.5),
          ),
        );
        label.dispose();
      }
      if (playheadX != null) {
        _paintActiveHalos(
          canvas: canvas,
          measure: trebleMeasures[index],
          measureLayout: measureLayout,
          staffOrigin: trebleOrigin,
          clef: ClefType.treble,
          noteRenderer: noteRenderer,
          activeNotes: activeTrebleNotes,
          haloColor: config.activeNoteColor,
        );
        _paintActiveHalos(
          canvas: canvas,
          measure: bassMeasures[index],
          measureLayout: measureLayout,
          staffOrigin: bassOrigin,
          clef: ClefType.bass,
          noteRenderer: bassNoteRenderer,
          activeNotes: activeBassNotes,
          haloColor: bassActiveColor,
        );
      }
      _paintMeasure(
        canvas: canvas,
        measure: trebleMeasures[index],
        measureLayout: measureLayout,
        staffOrigin: trebleOrigin,
        clef: ClefType.treble,
        noteRenderer: noteRenderer,
        activeNotes: activeTrebleNotes,
      );
      _paintMeasure(
        canvas: canvas,
        measure: bassMeasures[index],
        measureLayout: measureLayout,
        staffOrigin: bassOrigin,
        clef: ClefType.bass,
        noteRenderer: bassNoteRenderer,
        activeNotes: activeBassNotes,
      );
      barlineRenderer.paint(
        canvas,
        measureLayout.endX,
        trebleTop,
        bassTop + staffHeight,
        trebleMeasures[index].endBarline,
      );
    }

    _paintTies(
      canvas: canvas,
      measures: trebleMeasures,
      staffOrigin: trebleOrigin,
      clef: ClefType.treble,
      noteRenderer: noteRenderer,
    );
    _paintTies(
      canvas: canvas,
      measures: bassMeasures,
      staffOrigin: bassOrigin,
      clef: ClefType.bass,
      noteRenderer: bassNoteRenderer,
    );
  }

  void _paintActiveHalos({
    required Canvas canvas,
    required Measure measure,
    required GrandStaffMeasureLayout measureLayout,
    required Offset staffOrigin,
    required ClefType clef,
    required NoteRenderer noteRenderer,
    required Set<Note> activeNotes,
    required Color haloColor,
  }) {
    if (activeNotes.isEmpty) return;
    final haloPaint = Paint()..color = haloColor.withValues(alpha: 0.16);
    final radius = config.staffSpaceSize * 1.05;
    for (final note in measure.notes) {
      if (!activeNotes.contains(note)) continue;
      final x = measureLayout.xForBeat(note.startBeat);
      if (x == null) continue;
      final pos = StaffPosition.forPitch(note.pitch, clef);
      final y = staffOrigin.dy + noteRenderer.staffRenderer.positionToY(pos);
      canvas.drawCircle(Offset(x, y), radius, haloPaint);
    }
  }

  void _paintLoopBadge(Canvas canvas, Offset topLeft, String text, Color color) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(topLeft.dx, topLeft.dy, 18, 14),
      const Radius.circular(3.5),
    );
    canvas.drawRRect(rect, Paint()..color = color);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontFamily: 'Arial',
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: Color(0xffffffff),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        topLeft.dx + (18 - tp.width) / 2,
        topLeft.dy + (14 - tp.height) / 2,
      ),
    );
    tp.dispose();
  }

  void _paintDashedRRect(Canvas canvas, RRect rrect, Paint paint) {
    const dash = 4.5;
    const gap = 3.5;
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  void _paintMeasure({
    required Canvas canvas,
    required Measure measure,
    required GrandStaffMeasureLayout measureLayout,
    required Offset staffOrigin,
    required ClefType clef,
    required NoteRenderer noteRenderer,
    required Set<Note> activeNotes,
  }) {
    final beamGroups = _beamGroups(measure, clef);
    final beamDirectionByNote = <Note, StemDirection>{};
    for (final group in beamGroups) {
      for (final event in group.events) {
        for (final note in event.notes) {
          beamDirectionByNote[note] = group.direction;
        }
      }
    }
    final elementsByBeat = <double, List<dynamic>>{};
    for (final element in measure.elements) {
      final beat = element is Note
          ? element.startBeat
          : (element as Rest).startBeat;
      elementsByBeat.putIfAbsent(beat, () => []).add(element);
    }
    final accidentalState = AccidentalState(measure.keySignature);

    for (final entry in elementsByBeat.entries) {
      final x = measureLayout.xForBeat(entry.key);
      if (x == null) continue;
      final notes = entry.value.whereType<Note>().toList();
      for (final rest in entry.value.whereType<Rest>()) {
        noteRenderer.paintRest(
          canvas,
          rest: rest,
          staffTopLeft: staffOrigin,
          xPosition: x,
        );
      }
      if (notes.isEmpty) continue;

      final notesByVoice = <String, List<Note>>{};
      for (final note in notes) {
        notesByVoice.putIfAbsent(note.voice, () => []).add(note);
      }

      for (final voiceNotes in notesByVoice.values) {
        final beamDirection = voiceNotes
            .map((note) => beamDirectionByNote[note])
            .whereType<StemDirection>()
            .firstOrNull;
        final isBeamed = beamDirection != null;
        if (voiceNotes.length == 1) {
          final note = voiceNotes.first;
          final showAccidental = accidentalState.shouldShow(note);
          noteRenderer.paintNote(
            canvas,
            note: note,
            staffTopLeft: staffOrigin,
            xPosition: x,
            clef: clef,
            showAccidental: showAccidental,
            isActive: activeNotes.contains(note),
            forcedStemDirection: beamDirection,
            paintStem: !isBeamed,
            paintFlag: !isBeamed,
          );
          continue;
        }

        final accidentalMidis = <int>{};
        for (final note in voiceNotes) {
          if (accidentalState.shouldShow(note)) {
            accidentalMidis.add(note.pitch.midiNumber);
          }
        }
        noteRenderer.paintChord(
          canvas,
          chord: Chord(notes: voiceNotes),
          staffTopLeft: staffOrigin,
          xPosition: x,
          clef: clef,
          notesShowingAccidentals: accidentalMidis,
          isActive: voiceNotes.any(activeNotes.contains),
          forcedStemDirection: beamDirection,
          paintStem: !isBeamed,
          paintFlag: !isBeamed,
        );
      }
    }

    for (final group in beamGroups) {
      _paintBeamGroup(
        canvas: canvas,
        group: group,
        measureLayout: measureLayout,
        staffOrigin: staffOrigin,
        clef: clef,
        noteRenderer: noteRenderer,
        activeNotes: activeNotes,
      );
    }
  }

  List<_BeamGroup> _beamGroups(Measure measure, ClefType clef) {
    final notesByVoiceAndBeat = <String, Map<double, List<Note>>>{};
    for (final note in measure.notes.where((note) => note.beams.isNotEmpty)) {
      notesByVoiceAndBeat
          .putIfAbsent(note.voice, () => {})
          .putIfAbsent(note.startBeat, () => [])
          .add(note);
    }

    final groups = <_BeamGroup>[];
    for (final voiceEntry in notesByVoiceAndBeat.entries) {
      final beats = voiceEntry.value.keys.toList()..sort();
      List<_BeamEvent>? current;
      for (final beat in beats) {
        final notes = voiceEntry.value[beat]!;
        final primary = notes
            .expand((note) => note.beams)
            .where((beam) => beam.number == 1)
            .firstOrNull;
        if (primary == null) continue;
        final event = _BeamEvent(beat: beat, notes: notes);
        switch (primary.state) {
          case BeamState.begin:
            if (current != null && current.length > 1) {
              groups.add(_createBeamGroup(current, clef));
            }
            current = [event];
          case BeamState.continue_:
            current ??= [];
            current.add(event);
          case BeamState.end:
            current ??= [];
            current.add(event);
            if (current.length > 1) groups.add(_createBeamGroup(current, clef));
            current = null;
          case BeamState.forwardHook:
          case BeamState.backwardHook:
            break;
        }
      }
      if (current != null && current.length > 1) {
        groups.add(_createBeamGroup(current, clef));
      }
    }
    return groups;
  }

  _BeamGroup _createBeamGroup(List<_BeamEvent> events, ClefType clef) {
    final positions = events
        .expand((event) => event.notes)
        .map((note) => StaffPosition.forPitch(note.pitch, clef))
        .toList();
    return _BeamGroup(
      events: List.unmodifiable(events),
      direction: StemRenderer.determineStemDirectionForChord(positions),
    );
  }

  void _paintBeamGroup({
    required Canvas canvas,
    required _BeamGroup group,
    required GrandStaffMeasureLayout measureLayout,
    required Offset staffOrigin,
    required ClefType clef,
    required NoteRenderer noteRenderer,
    required Set<Note> activeNotes,
  }) {
    final points = <_BeamPoint>[];
    final noteheadWidth = StaffUnits.noteheadWidth.toPixels(
      config.staffSpaceSize,
    );
    final stemLength = StaffUnits.stemLength.toPixels(config.staffSpaceSize);
    for (final event in group.events) {
      final x = measureLayout.xForBeat(event.beat);
      if (x == null) continue;
      final sorted = [...event.notes]
        ..sort((a, b) => a.pitch.midiNumber.compareTo(b.pitch.midiNumber));
      final anchorNote = group.direction == StemDirection.up
          ? sorted.last
          : sorted.first;
      final position = StaffPosition.forPitch(anchorNote.pitch, clef);
      final centerY =
          staffOrigin.dy + noteRenderer.staffRenderer.positionToY(position);
      final stemX =
          x +
          (group.direction == StemDirection.up
              ? noteheadWidth / 2
              : -noteheadWidth / 2);
      final naturalEndY =
          centerY +
          (group.direction == StemDirection.up ? -stemLength : stemLength);
      points.add(
        _BeamPoint(
          x: stemX,
          noteY: centerY,
          naturalEndY: naturalEndY,
          event: event,
        ),
      );
    }
    if (points.length < 2) return;

    final first = points.first;
    final last = points.last;
    final run = math.max(1.0, last.x - first.x);
    final slope = ((last.naturalEndY - first.naturalEndY) / run).clamp(
      -0.22,
      0.22,
    );
    final intercepts = points.map(
      (point) => point.naturalEndY - slope * (point.x - first.x),
    );
    final anchorY = group.direction == StemDirection.up
        ? intercepts.reduce(math.min)
        : intercepts.reduce(math.max);
    double beamY(_BeamPoint point) => anchorY + slope * (point.x - first.x);

    final isActive = group.events
        .expand((event) => event.notes)
        .any(activeNotes.contains);
    final color = isActive ? noteRenderer.activeColor : config.noteColor;
    final stemPaint = Paint()
      ..color = color
      ..strokeWidth = StaffUnits.stemThickness.toPixels(config.staffSpaceSize)
      ..style = PaintingStyle.stroke;
    for (final point in points) {
      canvas.drawLine(
        Offset(point.x, point.noteY),
        Offset(point.x, beamY(point)),
        stemPaint,
      );
    }

    _paintBeamSegment(
      canvas,
      Offset(first.x, beamY(first)),
      Offset(last.x, beamY(last)),
      color,
    );
    final maxLevel = group.events
        .expand((event) => event.notes)
        .expand((note) => note.beams)
        .fold<int>(1, (value, beam) => math.max(value, beam.number));
    for (var level = 2; level <= maxLevel; level++) {
      _paintSecondaryBeams(
        canvas: canvas,
        points: points,
        level: level,
        beamY: beamY,
        direction: group.direction,
        color: color,
      );
    }
  }

  void _paintSecondaryBeams({
    required Canvas canvas,
    required List<_BeamPoint> points,
    required int level,
    required double Function(_BeamPoint) beamY,
    required StemDirection direction,
    required Color color,
  }) {
    final offset =
        (level - 1) *
        config.staffSpaceSize *
        0.72 *
        (direction == StemDirection.up ? 1 : -1);
    int? startIndex;
    for (var index = 0; index < points.length; index++) {
      final mark = points[index].event.notes
          .expand((note) => note.beams)
          .where((beam) => beam.number == level)
          .firstOrNull;
      if (mark == null) {
        startIndex = null;
        continue;
      }
      if (mark.state == BeamState.forwardHook ||
          mark.state == BeamState.backwardHook) {
        final hookLength = config.staffSpaceSize * 1.25;
        final directionX = mark.state == BeamState.forwardHook ? 1.0 : -1.0;
        final start = Offset(points[index].x, beamY(points[index]) + offset);
        _paintBeamSegment(
          canvas,
          start,
          Offset(start.dx + hookLength * directionX, start.dy),
          color,
        );
        continue;
      }
      if (mark.state == BeamState.begin) startIndex = index;
      if (mark.state == BeamState.continue_ && startIndex == null) {
        startIndex = math.max(0, index - 1);
      }
      if (mark.state == BeamState.end) {
        final start = startIndex ?? math.max(0, index - 1);
        _paintBeamSegment(
          canvas,
          Offset(points[start].x, beamY(points[start]) + offset),
          Offset(points[index].x, beamY(points[index]) + offset),
          color,
        );
        startIndex = null;
      }
    }
  }

  void _paintBeamSegment(Canvas canvas, Offset start, Offset end, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = StaffUnits.beamThickness.toPixels(config.staffSpaceSize)
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(start, end, paint);
  }

  void _paintTies({
    required Canvas canvas,
    required List<Measure> measures,
    required Offset staffOrigin,
    required ClefType clef,
    required NoteRenderer noteRenderer,
  }) {
    final pending = <String, _TieAnchor>{};
    final noteheadWidth = StaffUnits.noteheadWidth.toPixels(
      config.staffSpaceSize,
    );
    for (var measureIndex = 0; measureIndex < measures.length; measureIndex++) {
      final notes = [...measures[measureIndex].notes]
        ..sort((a, b) => a.startBeat.compareTo(b.startBeat));
      for (final note in notes) {
        final x = layout.measures[measureIndex].xForBeat(note.startBeat);
        if (x == null) continue;
        final position = StaffPosition.forPitch(note.pitch, clef);
        final anchor = _TieAnchor(
          center: Offset(
            x,
            staffOrigin.dy + noteRenderer.staffRenderer.positionToY(position),
          ),
          stemDirection: StemRenderer.determineStemDirection(position),
        );
        final key = '${note.voice}:${note.pitch.midiNumber}';
        if (note.tieStop && pending[key] != null) {
          final start = pending.remove(key)!;
          final above = start.stemDirection == StemDirection.down;
          final startPoint = Offset(
            start.center.dx + noteheadWidth * 0.55,
            start.center.dy,
          );
          final endPoint = Offset(
            anchor.center.dx - noteheadWidth * 0.55,
            anchor.center.dy,
          );
          if (endPoint.dx > startPoint.dx) {
            final curve = config.staffSpaceSize * (above ? -1.05 : 1.05);
            final path = Path()
              ..moveTo(startPoint.dx, startPoint.dy)
              ..cubicTo(
                startPoint.dx + (endPoint.dx - startPoint.dx) * 0.3,
                startPoint.dy + curve,
                startPoint.dx + (endPoint.dx - startPoint.dx) * 0.7,
                endPoint.dy + curve,
                endPoint.dx,
                endPoint.dy,
              );
            canvas.drawPath(
              path,
              Paint()
                ..color = config.noteColor
                ..strokeWidth = math.max(1.1, config.staffSpaceSize * 0.12)
                ..style = PaintingStyle.stroke
                ..strokeCap = StrokeCap.round,
            );
          }
        }
        if (note.tieStart) pending[key] = anchor;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GrandStaffPainter oldDelegate) {
    return oldDelegate.trebleMeasures != trebleMeasures ||
        oldDelegate.bassMeasures != bassMeasures ||
        oldDelegate.activeTrebleNotes != activeTrebleNotes ||
        oldDelegate.activeBassNotes != activeBassNotes ||
        oldDelegate.activeBassNoteColor != activeBassNoteColor ||
        oldDelegate.measureLabels != measureLabels ||
        oldDelegate.playheadX != playheadX ||
        oldDelegate.activeMeasureIndex != activeMeasureIndex ||
        oldDelegate.loopMeasureRange != loopMeasureRange ||
        oldDelegate.showLoopStartBadge != showLoopStartBadge ||
        oldDelegate.showLoopEndBadge != showLoopEndBadge ||
        oldDelegate.loopColor != loopColor ||
        oldDelegate.config != config ||
        oldDelegate.layout != layout;
  }
}

class _BeamEvent {
  const _BeamEvent({required this.beat, required this.notes});

  final double beat;
  final List<Note> notes;
}

class _BeamGroup {
  const _BeamGroup({required this.events, required this.direction});

  final List<_BeamEvent> events;
  final StemDirection direction;
}

class _BeamPoint {
  const _BeamPoint({
    required this.x,
    required this.noteY,
    required this.naturalEndY,
    required this.event,
  });

  final double x;
  final double noteY;
  final double naturalEndY;
  final _BeamEvent event;
}

class _TieAnchor {
  const _TieAnchor({required this.center, required this.stemDirection});

  final Offset center;
  final StemDirection stemDirection;
}
