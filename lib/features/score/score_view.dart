import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart' as notation;
import '../../models/piece.dart';
import '../../models/music_helpers.dart';
import '../../app/design_tokens.dart';
import '../../app/studio_preferences.dart';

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
    this.onLoopRangeChanged,
    this.showFingering = true,
    this.sheetView = false,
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
  final void Function(int startMeasure, int endMeasure)? onLoopRangeChanged;
  final bool showFingering;
  final bool sheetView;
  final bool elevatedCard;
  final bool showHeader;

  /// Maximum comfortable number of measures per line for [availableWidth].
  static int maxMeasuresForWidth(double availableWidth) {
    if (!availableWidth.isFinite || availableWidth <= 0) return 4;
    return ((availableWidth - 130.0) / 140.0).floor().clamp(1, 12);
  }

  @override
  State<MusicNotationScoreView> createState() => _MusicNotationScoreViewState();
}

class _MusicNotationScoreViewState extends State<MusicNotationScoreView>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();
  late final AnimationController _verticalGlideController;
  double _verticalGlideFrom = 0.0;
  double _verticalGlideTo = 0.0;
  final List<GlobalKey> _rowKeys = [];
  final Map<(int, int), _StaticScoreSlice> _sliceCache = {};
  Piece? _cachedPiece;
  bool? _cachedShowFingering;
  int? _loopDragAnchorMeasure;
  bool _draggingVerticalCanvas = false;
  double? _verticalScrubPixel;
  Timer? _wheelVerticalCooldown;
  double _lastRowStride = 180.0;
  int _lastActiveRow = 0;
  bool _wasSheetView = false;

  @override
  void initState() {
    super.initState();
    _verticalGlideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 175),
    )..addListener(_onVerticalGlideTick);
  }

  void _onVerticalGlideTick() {
    if (!_scrollController.hasClients) return;
    final t = Curves.easeOutCubic.transform(_verticalGlideController.value);
    final maxExtent = _scrollController.position.maxScrollExtent;
    final next =
        (_verticalGlideFrom + (_verticalGlideTo - _verticalGlideFrom) * t)
            .clamp(0.0, maxExtent);
    _scrollController.jumpTo(next);
  }

  @override
  void dispose() {
    _wheelVerticalCooldown?.cancel();
    _verticalGlideController
      ..removeListener(_onVerticalGlideTick)
      ..dispose();
    _scrollController.dispose();
    super.dispose();
  }

  _StaticScoreSlice _getSlice(Piece piece, int startMeasure, int endMeasure) {
    if (!identical(_cachedPiece, piece) ||
        _cachedShowFingering != widget.showFingering) {
      _sliceCache.clear();
      _cachedPiece = piece;
      _cachedShowFingering = widget.showFingering;
    }
    return _sliceCache.putIfAbsent(
      (startMeasure, endMeasure),
      () => _StaticScoreSlice.build(
        piece: piece,
        showFingering: widget.showFingering,
        startMeasure: startMeasure,
        endMeasure: endMeasure,
      ),
    );
  }

  void _syncVerticalAutoFollow({
    required int activeRow,
    required double rowStride,
    required bool immediate,
  }) {
    if (!widget.sheetView) return;
    if (_draggingVerticalCanvas || (_wheelVerticalCooldown?.isActive ?? false)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients || !widget.sheetView) {
        return;
      }
      if (_draggingVerticalCanvas ||
          (_wheelVerticalCooldown?.isActive ?? false)) {
        return;
      }
      final maxExtent = _scrollController.position.maxScrollExtent;
      final target = (activeRow * rowStride).clamp(0.0, maxExtent);
      final delta = (target - _scrollController.offset).abs();
      if (delta < 0.5) return;
      if (!immediate && delta <= rowStride * 2.2) {
        _verticalGlideFrom = _scrollController.offset;
        _verticalGlideTo = target;
        unawaited(_verticalGlideController.forward(from: 0.0));
      } else {
        _verticalGlideController.stop();
        _scrollController.jumpTo(target);
      }
    });
  }

  void _scrubVerticalByDelta(
    double dy,
    List<_ScoreNotationModel> rowModels,
    double rowStride, {
    required bool fromWheel,
  }) {
    if (!widget.sheetView || rowModels.isEmpty) return;
    _verticalGlideController.stop();
    final totalVirtualMax = math.max(0.0, (rowModels.length - 1) * rowStride);
    final currentOffset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    final maxExtent = _scrollController.hasClients
        ? _scrollController.position.maxScrollExtent
        : 0.0;
    final nextOffset = (currentOffset + dy).clamp(0.0, maxExtent);
    if (_scrollController.hasClients && nextOffset != currentOffset) {
      _scrollController.jumpTo(nextOffset);
    }
    final baseVirtual =
        _verticalScrubPixel ??
        (_lastActiveRow * rowStride).clamp(0.0, totalVirtualMax);
    final nextVirtual = (baseVirtual + dy).clamp(0.0, totalVirtualMax);
    _verticalScrubPixel = nextVirtual;
    if (fromWheel) {
      _wheelVerticalCooldown?.cancel();
      _wheelVerticalCooldown = Timer(const Duration(milliseconds: 240), () {
        _verticalScrubPixel = null;
      });
    }
    final targetRow = rowStride <= 0
        ? 0
        : (nextVirtual / rowStride).round().clamp(0, rowModels.length - 1);
    final rowModel = rowModels[targetRow];
    final targetEvent = rowModel.firstEventIndex;
    if (targetEvent != null &&
        !rowModel.containsCurrentEvent &&
        targetEvent != widget.currentIndex) {
      widget.onSeekToEvent(targetEvent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final piece = widget.piece;
    final currentIndex = widget.currentIndex;
    final showTargets = widget.showTargets;
    final playbackNotes = widget.playbackNotes;
    final palette = AppPalette.of(context);
    final notationStyle = StudioScope.maybeOf(context)?.notationStyle;
    return LayoutBuilder(
      builder: (context, constraints) {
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
        final maxBars = MusicNotationScoreView.maxMeasuresForWidth(
          constraints.maxWidth,
        );
        final effectiveMeasures = math
            .min(widget.visibleMeasureCount, maxBars)
            .clamp(1, 12);

        final viewportHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : 300.0;
        final contentHeight = math.max(
          0.0,
          viewportHeight - cardPadding.vertical - (widget.elevatedCard ? 2 : 0),
        );
        final availableBodyHeight = math.max(
          0.0,
          contentHeight - (widget.showHeader ? 36 : 0),
        );
        final currentMeasure = piece.scoreMeasures.isEmpty
            ? 0
            : piece
                  .measureIndexForEvent(currentIndex)
                  .clamp(0, piece.scoreMeasures.length - 1)
                  .toInt();

        final List<_ScoreNotationModel> rowModels;
        var activeRow = 0;
        if (piece.scoreMeasures.isEmpty) {
          rowModels = [
            _ScoreNotationModel.empty(piece),
          ];
        } else if (!widget.sheetView) {
          // 1-line mode: continuous horizontal ribbon across all measures.
          final slice = _getSlice(piece, 0, piece.scoreMeasures.length);
          rowModels = [slice.bind(piece: piece, currentIndex: currentIndex)];
        } else {
          // 2-line mode: continuous vertical rows, each fitted to exact width.
          final rowMeasures = math.max(1, effectiveMeasures);
          final totalMeasures = piece.scoreMeasures.length;
          final models = <_ScoreNotationModel>[];
          for (var rStart = 0; rStart < totalMeasures; rStart += rowMeasures) {
            final rEnd = math.min(totalMeasures, rStart + rowMeasures);
            final slice = _getSlice(piece, rStart, rEnd);
            models.add(slice.bind(piece: piece, currentIndex: currentIndex));
          }
          rowModels = models;
          activeRow = (currentMeasure ~/ rowMeasures)
              .clamp(0, math.max(0, rowModels.length - 1))
              .toInt();
        }

        final rowCount = rowModels.length;
        while (_rowKeys.length < rowCount) {
          _rowKeys.add(GlobalKey());
        }
        if (_rowKeys.length > rowCount) {
          _rowKeys.removeRange(rowCount, _rowKeys.length);
        }

        const rowGap = 6.0;
        final double rowHeight;
        final double staffSpace;
        if (!widget.sheetView) {
          rowHeight = availableBodyHeight.clamp(156.0, 350.0);
          staffSpace = (rowHeight / 20.8).clamp(7.5, 13.4);
        } else {
          rowHeight = ((availableBodyHeight - rowGap) / 2.0).clamp(
            112.0,
            248.0,
          );
          staffSpace = (rowHeight / 18.4).clamp(6.6, 11.0);
        }
        final rowStride = rowHeight + rowGap;

        if (widget.sheetView) {
          final switchedMode = !_wasSheetView;
          if (switchedMode ||
              activeRow != _lastActiveRow ||
              (rowStride - _lastRowStride).abs() > 0.5) {
            _lastActiveRow = activeRow;
            _lastRowStride = rowStride;
            _syncVerticalAutoFollow(
              activeRow: activeRow,
              rowStride: rowStride,
              immediate: switchedMode,
            );
          }
        }
        _wasSheetView = widget.sheetView;

        final configBase = notation.NotationConfig(
          width: math.max(
            1,
            constraints.maxWidth -
                cardPadding.horizontal -
                (widget.elevatedCard ? 2 : 0),
          ),
          height: rowHeight,
          padding: const EdgeInsets.fromLTRB(4, 4, 18, 4),
          staffSpaceSize: staffSpace,
          leftMargin: 18,
          noteWidth: 54,
          measureSpacing: 18,
          noteColor: palette.text,
          staffLineColor: palette.textMuted.withValues(alpha: 0.62),
          activeNoteColor: playbackNotes.isEmpty
              ? palette.target
              : palette.primary,
          notationStyle: notationStyle,
        );

        Widget buildSystemRow(_ScoreNotationModel model, int rowIndex) {
          final showRowTargets = showTargets && model.containsCurrentEvent;
          final activeTreble = model.activeNotes(
            model.trebleNotes,
            showTargets:
                showRowTargets && widget.handSelection != HandSelection.left,
            playbackNotes: model.containsCurrentEvent
                ? playbackNotes
                : const {},
          );
          final activeBass = model.activeNotes(
            model.bassNotes,
            showTargets:
                showRowTargets && widget.handSelection != HandSelection.right,
            playbackNotes: model.containsCurrentEvent
                ? playbackNotes
                : const {},
          );
          final pageStart = model.firstMeasureIndex;
          final pageEnd = pageStart + model.trebleMeasures.length - 1;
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

          return KeyedSubtree(
            key: _rowKeys[rowIndex],
            child: notation.GrandStaffNotationView(
              key: widget.sheetView
                  ? ValueKey(('sheet-row', rowIndex, model.firstMeasureIndex))
                  : ValueKey(('ribbon-score', piece)),
              trebleMeasures: model.trebleMeasures,
              bassMeasures: model.bassMeasures,
              activeTrebleNotes: activeTreble,
              activeBassNotes: activeBass,
              activeBassNoteColor: playbackNotes.isEmpty
                  ? palette.leftHand
                  : palette.primary,
              measureLabels: model.measureLabels,
              followBeat: model.currentBeat,
              showPlayhead: model.containsCurrentEvent,
              activeMeasureIndex: activeVisualMeasure,
              loopMeasureRange: visibleLoopRange,
              showLoopStartBadge: showLoopA,
              showLoopEndBadge: showLoopB,
              loopColor: palette.primary,
              fitExactWidth: widget.sheetView,
              visibleMeasuresInViewport: widget.sheetView
                  ? null
                  : effectiveMeasures,
              stickyClefHeader: !widget.sheetView,
              surfaceColor: (widget.elevatedCard || widget.showHeader)
                  ? palette.surface
                  : null,
              config: configBase,
              onLoopHandleDragStart: widget.onLoopRangeChanged == null
                  ? null
                  : (handle) {
                      final lStart = widget.loopStartMeasure;
                      final lEnd = widget.loopEndMeasure;
                      if (lStart == null || lEnd == null) return;
                      _loopDragAnchorMeasure =
                          handle == notation.LoopBoundaryHandle.start
                          ? lEnd
                          : lStart;
                    },
              onLoopHandleDragUpdate: widget.onLoopRangeChanged == null
                  ? null
                  : (_, visualMeasureOffset, globalPosition) {
                      final anchor = _loopDragAnchorMeasure;
                      if (anchor == null || piece.scoreMeasures.isEmpty) return;
                      var targetMeasure =
                          model.firstMeasureIndex + visualMeasureOffset;
                      if (widget.sheetView && rowModels.length > 1) {
                        final rowViewportW = math.max(
                          1.0,
                          (configBase.width ?? 0) -
                              configBase.padding.horizontal,
                        );
                        for (var r = 0; r < rowModels.length; r++) {
                          final rBox =
                              _rowKeys[r].currentContext?.findRenderObject()
                                  as RenderBox?;
                          if (rBox == null || !rBox.hasSize) continue;
                          final rLocal = rBox.globalToLocal(globalPosition);
                          if (rLocal.dy >= -8 &&
                              rLocal.dy <= rBox.size.height + 8) {
                            final rLayout =
                                notation.GrandStaffLayoutEngine.calculate(
                                  trebleMeasures: rowModels[r].trebleMeasures,
                                  bassMeasures: rowModels[r].bassMeasures,
                                  staffSpaceSize: configBase.staffSpaceSize,
                                  leftMargin: configBase.leftMargin,
                                  pixelsPerBeat: configBase.noteWidth,
                                  measureSpacing: configBase.measureSpacing,
                                  minimumContentWidth: rowViewportW,
                                  exactContentWidth: rowViewportW,
                                );
                            final dxInSurface =
                                rLocal.dx - configBase.padding.left;
                            final rOffset =
                                notation.GrandStaffNotationView
                                    .measureOffsetForLayout(
                                      rLayout,
                                      dxInSurface,
                                    )
                                    .clamp(
                                      0,
                                      math.max(
                                        0,
                                        rowModels[r].trebleMeasures.length - 1,
                                      ),
                                    )
                                    .toInt();
                            targetMeasure =
                                rowModels[r].firstMeasureIndex + rOffset;
                            break;
                          }
                        }
                      }
                      final clamped = targetMeasure.clamp(
                        0,
                        piece.scoreMeasures.length - 1,
                      );
                      widget.onLoopRangeChanged!(anchor, clamped);
                    },
              onLoopHandleDragEnd: widget.onLoopRangeChanged == null
                  ? null
                  : () {
                      _loopDragAnchorMeasure = null;
                    },
              onBeatScrub: widget.sheetView
                  ? null
                  : (beat) {
                      final index = model.nearestEventIndexForBeat(beat);
                      if (index != null && index != widget.currentIndex) {
                        widget.onSeekToEvent(index);
                      }
                    },
              onBeatTap: (beat) {
                final index = model.nearestEventIndexForBeat(beat);
                if (index != null) widget.onSeekToEvent(index);
              },
            ),
          );
        }

        Widget scrollBody = Scrollbar(
          controller: _scrollController,
          child: SingleChildScrollView(
            key: const ValueKey('score-vertical-scroll'),
            controller: _scrollController,
            physics: widget.sheetView
                ? const NeverScrollableScrollPhysics()
                : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: contentHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: widget.sheetView
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  if (widget.showHeader) ...[
                    Text(
                      [
                        piece.title,
                        ?piece.printedTimeSignature,
                        keyName(piece.fifths),
                      ].join('   '),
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
                  for (var r = 0; r < rowModels.length; r++) ...[
                    if (r > 0) const SizedBox(height: rowGap),
                    buildSystemRow(rowModels[r], r),
                  ],
                ],
              ),
            ),
          ),
        );

        if (widget.sheetView && piece.scoreMeasures.isNotEmpty) {
          scrollBody = Listener(
            onPointerSignal: (signal) {
              if (signal is PointerScrollEvent &&
                  signal.scrollDelta.dy.abs() > 0.2) {
                _scrubVerticalByDelta(
                  signal.scrollDelta.dy,
                  rowModels,
                  rowStride,
                  fromWheel: true,
                );
              }
            },
            child: MouseRegion(
              cursor: _draggingVerticalCanvas
                  ? SystemMouseCursors.grabbing
                  : SystemMouseCursors.grab,
              child: GestureDetector(
                key: const ValueKey('score-vertical-drag-surface'),
                behavior: HitTestBehavior.translucent,
                onVerticalDragStart: (_) {
                  _wheelVerticalCooldown?.cancel();
                  setState(() {
                    _draggingVerticalCanvas = true;
                    _verticalScrubPixel = _scrollController.hasClients
                        ? _scrollController.offset
                        : (activeRow * rowStride);
                  });
                },
                onVerticalDragUpdate: (details) {
                  if (details.delta.dy == 0) return;
                  _scrubVerticalByDelta(
                    -details.delta.dy,
                    rowModels,
                    rowStride,
                    fromWheel: false,
                  );
                },
                onVerticalDragEnd: (_) {
                  setState(() {
                    _draggingVerticalCanvas = false;
                    _verticalScrubPixel = null;
                  });
                },
                onVerticalDragCancel: () {
                  setState(() {
                    _draggingVerticalCanvas = false;
                    _verticalScrubPixel = null;
                  });
                },
                child: scrollBody,
              ),
            ),
          );
        }

        return Container(
          decoration: widget.elevatedCard
              ? BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(AppRadii.surface),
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
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.inner),
            child: scrollBody,
          ),
        );
      },
    );
  }
}

class _StaticScoreSlice {
  const _StaticScoreSlice({
    required this.trebleMeasures,
    required this.bassMeasures,
    required this.trebleNotes,
    required this.bassNotes,
    required this.eventBeats,
    required this.measureLabels,
    required this.firstMeasureIndex,
    required this.endMeasureIndex,
  });

  final List<notation.Measure> trebleMeasures;
  final List<notation.Measure> bassMeasures;
  final List<notation.Note> trebleNotes;
  final List<notation.Note> bassNotes;
  final List<(int eventIndex, double beat)> eventBeats;
  final List<String> measureLabels;
  final int firstMeasureIndex;
  final int endMeasureIndex;

  _ScoreNotationModel bind({
    required Piece piece,
    required int currentIndex,
  }) {
    final sourceMeasures = piece.scoreMeasures;
    final currentMeasure = sourceMeasures.isEmpty
        ? 0
        : piece
              .measureIndexForEvent(currentIndex)
              .clamp(0, sourceMeasures.length - 1)
              .toInt();
    var currentBeat = 0.0;
    var containsCurrent =
        piece.events.isEmpty &&
        currentMeasure >= firstMeasureIndex &&
        currentMeasure < endMeasureIndex;

    final byBeat = <double, int>{};
    for (final (evIdx, beat) in eventBeats) {
      final existing = byBeat[beat];
      if (existing == null ||
          (evIdx - currentIndex).abs() < (existing - currentIndex).abs()) {
        byBeat[beat] = evIdx;
      }
      if (evIdx == currentIndex) {
        currentBeat = beat;
        containsCurrent = true;
      }
    }
    final tapTargets =
        byBeat.entries
            .map((e) => _ScoreTapTarget(eventIndex: e.value, beat: e.key))
            .toList(growable: false)
          ..sort((a, b) => a.beat.compareTo(b.beat));

    return _ScoreNotationModel(
      trebleMeasures: trebleMeasures,
      bassMeasures: bassMeasures,
      trebleNotes: trebleNotes,
      bassNotes: bassNotes,
      currentBeat: currentBeat,
      containsCurrentEvent: containsCurrent,
      tapTargets: tapTargets,
      measureLabels: measureLabels,
      firstMeasureIndex: firstMeasureIndex,
      firstEventIndex: eventBeats.isEmpty ? null : eventBeats.first.$1,
    );
  }

  static _StaticScoreSlice build({
    required Piece piece,
    required bool showFingering,
    required int startMeasure,
    required int endMeasure,
  }) {
    final sourceMeasures = piece.scoreMeasures;
    final clampedStart = startMeasure.clamp(0, sourceMeasures.length - 1);
    final clampedEnd = endMeasure.clamp(clampedStart + 1, sourceMeasures.length);
    final visibleMeasures = sourceMeasures.sublist(clampedStart, clampedEnd);
    final trebleMeasures = <notation.Measure>[];
    final bassMeasures = <notation.Measure>[];
    final trebleNotes = <notation.Note>[];
    final bassNotes = <notation.Note>[];
    final measureBeatOffsets = List<double>.filled(visibleMeasures.length, 0.0);
    var beatOffset = 0.0;

    for (
      var visualIndex = 0;
      visualIndex < visibleMeasures.length;
      visualIndex++
    ) {
      measureBeatOffsets[visualIndex] = beatOffset;
      final measure = visibleMeasures[visualIndex];
      final trebleMeasureNotes = <notation.Note>[];
      final bassMeasureNotes = <notation.Note>[];
      final trebleGraceNotes = <double, List<notation.GraceNoteGroup>>{};
      final bassGraceNotes = <double, List<notation.GraceNoteGroup>>{};
      final trebleMeasureRests = <notation.Rest>[];
      final bassMeasureRests = <notation.Rest>[];
      final measureBeatLength = _ScoreNotationModel._measureBeatLength(measure);

      for (final element in measure.elements) {
        final localBeat =
            ((element.tick - measure.startTick) / measure.divisions)
                .clamp(0.0, double.infinity)
                .toDouble();
        final globalBeat = beatOffset + localBeat;
        if (element.isGrace) {
          if (element.notes.isEmpty) continue;
          final graceNotes = element.staff == 2
              ? bassGraceNotes
              : trebleGraceNotes;
          graceNotes
              .putIfAbsent(globalBeat, () => [])
              .add(
                notation.GraceNoteGroup(
                  element.notes
                      .map(
                        (detail) => _ScoreNotationModel._toNotationNote(
                          detail,
                          measure.fifths,
                          measure.divisions,
                          globalBeat,
                          showFingering: showFingering,
                        ),
                      )
                      .toList(growable: false),
                  slash: element.graceSlash,
                ),
              );
          continue;
        }
        if (element.isRest) {
          final rest = _ScoreNotationModel._restFromElement(
            element,
            measure.divisions,
            globalBeat,
          );
          if (element.staff == 2) {
            bassMeasureRests.add(rest);
          } else {
            trebleMeasureRests.add(rest);
          }
          continue;
        }

        for (final detail in element.notes) {
          final note = _ScoreNotationModel._toNotationNote(
            detail,
            measure.fifths,
            measure.divisions,
            globalBeat,
            showFingering: showFingering,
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
          clampedStart + visualIndex == sourceMeasures.length - 1;
      final timeChangedAtSliceStart =
          clampedStart == 0 ||
          sourceMeasures[clampedStart].timeSignature !=
              sourceMeasures[clampedStart - 1].timeSignature;
      final showRowTimeSignature =
          measure.showTimeSignature &&
          (visualIndex > 0 || timeChangedAtSliceStart);
      final endBarline = !measure.showEndBarline
          ? notation.BarlineType.none
          : measure.repeatTimes > 0
          ? notation.BarlineType.repeatEnd
          : isFinalMeasure
          ? notation.BarlineType.final_
          : notation.BarlineType.single;
      trebleMeasures.add(
        _ScoreNotationModel._measureFor(
          fifths: measure.fifths,
          timeSignature: measure.timeSignature,
          number: mappedNumber,
          notes: trebleMeasureNotes,
          graceNotes: trebleGraceNotes,
          rests: trebleMeasureRests,
          showTimeSignature: showRowTimeSignature,
          endBarline: endBarline,
        ),
      );
      bassMeasures.add(
        _ScoreNotationModel._measureFor(
          fifths: measure.fifths,
          timeSignature: measure.timeSignature,
          number: mappedNumber,
          notes: bassMeasureNotes,
          graceNotes: bassGraceNotes,
          rests: bassMeasureRests,
          showTimeSignature: showRowTimeSignature,
          endBarline: endBarline,
        ),
      );
      beatOffset += measureBeatLength;
    }

    final eventBeats = <(int, double)>[];
    for (var eventIndex = 0; eventIndex < piece.events.length; eventIndex++) {
      final event = piece.events[eventIndex];
      if (event.measureIndex < clampedStart ||
          event.measureIndex >= clampedEnd) {
        continue;
      }
      final measure = sourceMeasures[event.measureIndex];
      final precedingBeats = measureBeatOffsets[event.measureIndex - clampedStart];
      final beat =
          precedingBeats +
          (event.sourceTick - measure.startTick) /
              math.max(1, measure.divisions);
      eventBeats.add((eventIndex, beat));
    }

    return _StaticScoreSlice(
      trebleMeasures: List.unmodifiable(trebleMeasures),
      bassMeasures: List.unmodifiable(bassMeasures),
      trebleNotes: List.unmodifiable(trebleNotes),
      bassNotes: List.unmodifiable(bassNotes),
      eventBeats: List.unmodifiable(eventBeats),
      measureLabels: List.unmodifiable(
        visibleMeasures.map((m) => m.number == '0' ? '' : m.number),
      ),
      firstMeasureIndex: clampedStart,
      endMeasureIndex: clampedEnd,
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
    required this.containsCurrentEvent,
    required this.tapTargets,
    required this.measureLabels,
    required this.firstMeasureIndex,
    this.firstEventIndex,
  });

  final List<notation.Measure> trebleMeasures;
  final List<notation.Measure> bassMeasures;
  final List<notation.Note> trebleNotes;
  final List<notation.Note> bassNotes;
  final double currentBeat;
  final bool containsCurrentEvent;
  final List<_ScoreTapTarget> tapTargets;
  final List<String> measureLabels;
  final int firstMeasureIndex;
  final int? firstEventIndex;

  static _ScoreNotationModel empty(Piece piece) {
    final emptyMeasure = _emptyMeasure(piece, 0);
    return _ScoreNotationModel(
      trebleMeasures: [emptyMeasure],
      bassMeasures: [emptyMeasure],
      trebleNotes: const [],
      bassNotes: const [],
      currentBeat: 0,
      containsCurrentEvent: true,
      tapTargets: const [],
      measureLabels: const [],
      firstMeasureIndex: 0,
    );
  }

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

  static notation.Measure _emptyMeasure(Piece piece, int number) {
    return _measureFor(
      fifths: piece.fifths,
      timeSignature: piece.timeSignature,
      number: number,
      notes: const [],
      rests: const [],
      endBarline: notation.BarlineType.final_,
    );
  }

  static notation.Measure _measureFor({
    required int fifths,
    required String timeSignature,
    required int number,
    required List<notation.Note> notes,
    Map<double, List<notation.GraceNoteGroup>> graceNotes = const {},
    required List<notation.Rest> rests,
    bool showTimeSignature = true,
    required notation.BarlineType endBarline,
  }) {
    final time = _timeSignature(timeSignature);
    return notation.Measure(
      number: number,
      timeSignature: notation.TimeSignature(
        beats: time.$1,
        beatUnit: time.$2,
        visible: showTimeSignature,
      ),
      keySignature: notation.KeySignature(accidentals: fifths.clamp(-7, 7)),
      notes: notes,
      graceNotes: graceNotes,
      rests: rests,
      endBarline: endBarline,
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
    double startBeat, {
    bool showFingering = true,
  }) {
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
      fingering: showFingering ? detail.fingering : null,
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
