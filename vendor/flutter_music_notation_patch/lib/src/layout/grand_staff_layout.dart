import 'dart:math' as math;

import '../geometry/staff_position.dart';
import '../models/measure.dart';
import '../models/note.dart';
import '../rendering/clef_renderer.dart';
import '../rendering/key_signature_renderer.dart';
import '../rendering/time_signature_renderer.dart';

class GrandStaffLayout {
  const GrandStaffLayout({
    required this.headerEndX,
    required this.contentWidth,
    required this.measures,
  });

  final double headerEndX;
  final double contentWidth;
  final List<GrandStaffMeasureLayout> measures;

  double? nearestBeatForX(double x) {
    GrandStaffBeatColumn? nearest;
    var nearestDistance = double.infinity;
    for (final measure in measures) {
      for (final column in measure.columns) {
        final distance = (column.x - x).abs();
        if (distance < nearestDistance) {
          nearest = column;
          nearestDistance = distance;
        }
      }
    }
    return nearest?.beat;
  }
}

class GrandStaffMeasureLayout {
  const GrandStaffMeasureLayout({
    required this.index,
    required this.startX,
    required this.endX,
    required this.columns,
  });

  final int index;
  final double startX;
  final double endX;
  final List<GrandStaffBeatColumn> columns;

  double? xForBeat(double beat) {
    for (final column in columns) {
      if ((column.beat - beat).abs() < 0.0001) return column.x;
    }
    return null;
  }
}

class GrandStaffBeatColumn {
  const GrandStaffBeatColumn({required this.beat, required this.x});

  final double beat;
  final double x;
}

class GrandStaffLayoutEngine {
  const GrandStaffLayoutEngine._();

  static GrandStaffLayout calculate({
    required List<Measure> trebleMeasures,
    required List<Measure> bassMeasures,
    required double staffSpaceSize,
    required double leftMargin,
    required double pixelsPerBeat,
    required double measureSpacing,
    double minimumContentWidth = 0,
    double? exactContentWidth,
    int? visibleMeasuresInViewport,
    double? viewportWidth,
  }) {
    assert(trebleMeasures.length == bassMeasures.length);
    if (trebleMeasures.isEmpty) {
      return GrandStaffLayout(
        headerEndX: leftMargin,
        contentWidth: leftMargin + staffSpaceSize * 4,
        measures: const [],
      );
    }

    final clefRenderer = ClefRenderer(staffSpaceSize: staffSpaceSize);
    final keyRenderer = KeySignatureRenderer(staffSpaceSize: staffSpaceSize);
    final timeRenderer = TimeSignatureRenderer(staffSpaceSize: staffSpaceSize);
    final first = trebleMeasures.first;
    final clefWidth = math.max(
      clefRenderer.getWidth(ClefType.treble),
      clefRenderer.getWidth(ClefType.bass),
    );

    var currentX = leftMargin + clefWidth + staffSpaceSize * 1.1;
    if (first.keySignature.accidentals != 0) {
      currentX +=
          keyRenderer.getWidth(first.keySignature) + staffSpaceSize * 0.85;
    }
    if (first.timeSignature.visible) {
      currentX +=
          timeRenderer.getWidth(first.timeSignature) + staffSpaceSize * 1.45;
    } else {
      currentX += staffSpaceSize * 0.7;
    }
    final headerEndX = currentX;

    final layouts = <GrandStaffMeasureLayout>[];
    final measureDurations = <double>[];
    final minimumColumnSpacing = staffSpaceSize * 2.5;
    final trailingInset = staffSpaceSize * 2.0;

    for (var index = 0; index < trebleMeasures.length; index++) {
      final treble = trebleMeasures[index];
      final bass = bassMeasures[index];
      final beats = <double>{
        ..._elementBeats(treble),
        ..._elementBeats(bass),
      }.toList()..sort();

      final measureStartBeat = beats.isEmpty ? 0.0 : beats.first;
      final measureStartX = currentX;
      final leadingInset =
          staffSpaceSize * 2.0 + (index > 0 ? measureSpacing * 0.55 : 0.0);
      final columns = <GrandStaffBeatColumn>[];
      var previousX = measureStartX;

      for (var beatIndex = 0; beatIndex < beats.length; beatIndex++) {
        final beat = beats[beatIndex];
        final ornamentWidth =
            math.max(
              treble.graceNotes[beat]?.length ?? 0,
              bass.graceNotes[beat]?.length ?? 0,
            ) *
            GraceNoteGroup.spacingInStaffSpaces *
            staffSpaceSize;
        final proportionalX =
            measureStartX +
            leadingInset +
            (beat - measureStartBeat) * pixelsPerBeat;
        final x = beatIndex == 0
            ? proportionalX + ornamentWidth
            : math.max(
                proportionalX,
                previousX + minimumColumnSpacing + ornamentWidth,
              );
        columns.add(GrandStaffBeatColumn(beat: beat, x: x));
        previousX = x;
      }

      final nominalDuration = math.max(
        _engravedDuration(treble),
        _engravedDuration(bass),
      );
      measureDurations.add(nominalDuration);
      final proportionalEnd =
          measureStartX +
          leadingInset +
          trailingInset +
          nominalDuration * pixelsPerBeat;
      final collisionEnd = columns.isEmpty
          ? measureStartX + leadingInset + trailingInset
          : columns.last.x + trailingInset;
      final measureEndX = math.max(proportionalEnd, collisionEnd);

      layouts.add(
        GrandStaffMeasureLayout(
          index: index,
          startX: measureStartX,
          endX: measureEndX,
          columns: columns,
        ),
      );
      // Contiguous measures share barlines cleanly without dead outer gaps.
      currentX = measureEndX;
    }

    if (exactContentWidth != null && exactContentWidth > 0) {
      final targetEnd = math.max(
        headerEndX + staffSpaceSize * 6,
        exactContentWidth - staffSpaceSize * 2,
      );
      final fitted = _fitMeasuresToEndX(
        layouts: layouts,
        headerEndX: headerEndX,
        targetFinalEndX: targetEnd,
        durations: measureDurations,
      );
      return GrandStaffLayout(
        headerEndX: headerEndX,
        contentWidth: targetEnd + staffSpaceSize * 2,
        measures: fitted,
      );
    }

    if (visibleMeasuresInViewport != null &&
        visibleMeasuresInViewport > 0 &&
        viewportWidth != null &&
        viewportWidth > 0) {
      final count = visibleMeasuresInViewport;
      final usableViewport = math.max(
        staffSpaceSize * 12,
        viewportWidth - headerEndX - staffSpaceSize * 2.0,
      );
      final standardBeats = math.max(
        0.5,
        trebleMeasures.first.timeSignature.beatsPerMeasure,
      );
      final beatRatios = List<double>.generate(
        layouts.length,
        (i) => (measureDurations[i] / standardBeats).clamp(0.42, 1.35),
        growable: false,
      );
      final initialCount = math.min(count, layouts.length);
      var initialWeight = 0.0;
      for (var i = 0; i < initialCount; i++) {
        initialWeight += beatRatios[i];
      }
      if (initialWeight <= 0) initialWeight = initialCount.toDouble();
      final unitMeasureWidth = math.max(
        staffSpaceSize * 10,
        usableViewport / initialWeight,
      );
      final ribbonLayouts = <GrandStaffMeasureLayout>[];
      var xCursor = headerEndX;
      for (var i = 0; i < layouts.length; i++) {
        final orig = layouts[i];
        final origWidth = math.max(1.0, orig.endX - orig.startX);
        final desiredWidth = unitMeasureWidth * beatRatios[i];
        final scale = desiredWidth / origWidth;
        ribbonLayouts.add(
          GrandStaffMeasureLayout(
            index: i,
            startX: xCursor,
            endX: xCursor + desiredWidth,
            columns: orig.columns
                .map(
                  (col) => GrandStaffBeatColumn(
                    beat: col.beat,
                    x: xCursor + (col.x - orig.startX) * scale,
                  ),
                )
                .toList(growable: false),
          ),
        );
        xCursor += desiredWidth;
      }
      final ribbonEnd = ribbonLayouts.last.endX;
      final minEnd = math.max(ribbonEnd, viewportWidth - staffSpaceSize * 2);
      final finalRibbon = minEnd > ribbonEnd
          ? _justifyMeasures(
              ribbonLayouts,
              minEnd - ribbonEnd,
              measureDurations,
            )
          : ribbonLayouts;
      return GrandStaffLayout(
        headerEndX: headerEndX,
        contentWidth: finalRibbon.last.endX + staffSpaceSize * 2,
        measures: finalRibbon,
      );
    }

    final finalBarlineX = layouts.last.endX;
    final targetBarlineX = minimumContentWidth > 0
        ? math.max(finalBarlineX, minimumContentWidth - staffSpaceSize * 2)
        : finalBarlineX;
    final justifiedLayouts = targetBarlineX > finalBarlineX
        ? _justifyMeasures(
            layouts,
            targetBarlineX - finalBarlineX,
            measureDurations,
          )
        : layouts;
    return GrandStaffLayout(
      headerEndX: headerEndX,
      contentWidth: targetBarlineX + staffSpaceSize * 2,
      measures: justifiedLayouts,
    );
  }

  static List<GrandStaffMeasureLayout> _fitMeasuresToEndX({
    required List<GrandStaffMeasureLayout> layouts,
    required double headerEndX,
    required double targetFinalEndX,
    required List<double> durations,
  }) {
    if (layouts.isEmpty) return layouts;
    final availableForMeasures = math.max(
      40.0,
      targetFinalEndX - headerEndX,
    );
    final totalDuration = durations.fold<double>(0, (s, v) => s + v);
    var cursorX = headerEndX;
    return List<GrandStaffMeasureLayout>.generate(layouts.length, (i) {
      final orig = layouts[i];
      final origWidth = math.max(1.0, orig.endX - orig.startX);
      final weight = totalDuration <= 0
          ? 1.0 / layouts.length
          : durations[i] / totalDuration;
      final newWidth = math.max(24.0, availableForMeasures * weight);
      final scale = newWidth / origWidth;
      final fitted = GrandStaffMeasureLayout(
        index: orig.index,
        startX: cursorX,
        endX: cursorX + newWidth,
        columns: orig.columns
            .map(
              (col) => GrandStaffBeatColumn(
                beat: col.beat,
                x: cursorX + (col.x - orig.startX) * scale,
              ),
            )
            .toList(growable: false),
      );
      cursorX += newWidth;
      return fitted;
    }, growable: false);
  }

  static List<GrandStaffMeasureLayout> _justifyMeasures(
    List<GrandStaffMeasureLayout> layouts,
    double extraWidth,
    List<double> durations,
  ) {
    final totalDuration = durations.fold<double>(
      0,
      (sum, value) => sum + value,
    );
    var accumulatedOffset = 0.0;
    return layouts
        .map((layout) {
          final weight = totalDuration <= 0
              ? 1 / layouts.length
              : durations[layout.index] / totalDuration;
          final extraForMeasure = extraWidth * weight;
          final oldWidth = layout.endX - layout.startX;
          final newWidth = oldWidth + extraForMeasure;
          final scale = oldWidth <= 0 ? 1.0 : newWidth / oldWidth;
          final startX = layout.startX + accumulatedOffset;
          final justified = GrandStaffMeasureLayout(
            index: layout.index,
            startX: startX,
            endX: startX + newWidth,
            columns: layout.columns
                .map(
                  (column) => GrandStaffBeatColumn(
                    beat: column.beat,
                    x: startX + (column.x - layout.startX) * scale,
                  ),
                )
                .toList(growable: false),
          );
          accumulatedOffset += extraForMeasure;
          return justified;
        })
        .toList(growable: false);
  }

  static double _engravedDuration(Measure measure) {
    if (measure.elements.isEmpty) return measure.timeSignature.beatsPerMeasure;
    final starts = measure.elements.map(
      (element) =>
          element is Note ? element.startBeat : (element as Rest).startBeat,
    );
    final ends = measure.elements.map(
      (element) =>
          element is Note ? element.endBeat : (element as Rest).endBeat,
    );
    final duration = ends.reduce(math.max) - starts.reduce(math.min);
    return duration > 0 ? duration : measure.timeSignature.beatsPerMeasure;
  }

  static Iterable<double> _elementBeats(Measure measure) sync* {
    for (final element in measure.elements) {
      yield element is Note ? element.startBeat : (element as Rest).startBeat;
    }
  }
}
