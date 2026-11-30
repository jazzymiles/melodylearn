part of 'practice_screen.dart';

enum _HeatmapLoopHandle { start, end }

/// Shared bucket & loop-endpoint geometry used by both [_MeasureHeatmapBar]
/// hit-testing and [_MeasureHeatmapPainter] rendering.
@immutable
class _HeatmapBarLayout {
  factory _HeatmapBarLayout({
    required double width,
    required int totalMeasures,
  }) {
    final buckets = math.min(math.max(1, totalMeasures), 48);
    final gap = buckets > 28 ? 2.0 : 3.0;
    final totalGap = gap * math.max(0, buckets - 1);
    final segWidth = math.max(2.0, (width - totalGap) / buckets);
    return _HeatmapBarLayout._(
      width: width,
      totalMeasures: totalMeasures,
      buckets: buckets,
      gap: gap,
      segWidth: segWidth,
    );
  }

  const _HeatmapBarLayout._({
    required this.width,
    required this.totalMeasures,
    required this.buckets,
    required this.gap,
    required this.segWidth,
  });

  final double width;
  final int totalMeasures;
  final int buckets;
  final double gap;
  final double segWidth;

  double bucketLeft(int bucket) => bucket * (segWidth + gap);

  (double, double)? loopEndpoints(int? loopStart, int? loopEnd) {
    if (loopStart == null ||
        loopEnd == null ||
        totalMeasures <= 0 ||
        width <= 0) {
      return null;
    }
    final startBucket = ((loopStart * buckets) ~/ totalMeasures).clamp(
      0,
      buckets - 1,
    );
    final endBucket = (((loopEnd + 1) * buckets - 1) ~/ totalMeasures).clamp(
      startBucket,
      buckets - 1,
    );
    final leftX = bucketLeft(startBucket);
    final rightX = bucketLeft(endBucket) + segWidth;
    return (leftX, rightX);
  }
}

class _PositionStrip extends StatelessWidget {
  const _PositionStrip({required this.controller, this.compact = false});
  final PracticeController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final piece = controller.piece;
    final count = piece?.events.length ?? 0;
    final totalMeasures = piece?.scoreMeasures.length ?? 0;
    final currentMeasure = count == 0
        ? 0
        : piece!
              .measureIndexForEvent(controller.eventIndex)
              .clamp(0, math.max(0, totalMeasures - 1))
              .toInt();
    final hardest = controller.hardestMeasureRange;
    final showHardButton =
        hardest != null &&
        !controller.hasLoop &&
        MediaQuery.sizeOf(context).width >= 680;
    final hardLabel = hardest == null
        ? ''
        : (hardest.$1 == hardest.$2
              ? '${hardest.$1 + 1}'
              : '${hardest.$1 + 1}–${hardest.$2 + 1}');
    final textStyle = TextStyle(
      color: colors.textMuted,
      fontSize: 11,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return SizedBox(
      height: compact ? 34 : 38,
      child: Row(
        children: [
          Text(
            count == 0
                ? '—'
                : L10n.measurePosition(currentMeasure + 1, totalMeasures),
            style: textStyle,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _MeasureHeatmapBar(
              key: const ValueKey('piece-position'),
              controller: controller,
            ),
          ),
          if (showHardButton) ...[
            const SizedBox(width: 8),
            InkWell(
              key: const ValueKey('loop-hardest-button'),
              borderRadius: BorderRadius.circular(AppRadii.inner),
              onTap: controller.drillHardestMeasures,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.targetTint,
                  borderRadius: BorderRadius.circular(AppRadii.inner),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.repeat_rounded,
                      size: 12,
                      color: colors.targetForeground,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      L10n.loopHardSection(hardLabel),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: colors.targetForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(width: 10),
          Text(
            '${count == 0 ? 0 : controller.eventIndex + 1} / $count',
            style: textStyle,
          ),
        ],
      ),
    );
  }
}

class _MeasureHeatmapBar extends StatefulWidget {
  const _MeasureHeatmapBar({super.key, required this.controller});
  final PracticeController controller;

  @override
  State<_MeasureHeatmapBar> createState() => _MeasureHeatmapBarState();
}

class _MeasureHeatmapBarState extends State<_MeasureHeatmapBar> {
  int? _pointerDownMeasure;
  int? _loopDragAnchor;
  bool _hoveringLoopHandle = false;

  PracticeController get controller => widget.controller;

  _HeatmapLoopHandle? _hitLoopHandle(
    Offset local,
    double width,
    int totalMeasures,
  ) {
    final endpoints = _HeatmapBarLayout(
      width: width,
      totalMeasures: totalMeasures,
    ).loopEndpoints(controller.loopStartMeasure, controller.loopEndMeasure);
    if (endpoints == null) return null;
    final (leftX, rightX) = endpoints;
    const radius = 10.0;
    final dStart = (local.dx - leftX).abs();
    final dEnd = (local.dx - rightX).abs();
    if (dStart <= radius && dEnd <= radius) {
      return local.dx <= (leftX + rightX) / 2
          ? _HeatmapLoopHandle.start
          : _HeatmapLoopHandle.end;
    }
    if (dStart <= radius) return _HeatmapLoopHandle.start;
    if (dEnd <= radius) return _HeatmapLoopHandle.end;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final piece = controller.piece;
    final totalMeasures = piece?.scoreMeasures.length ?? 0;
    final eventCount = piece?.events.length ?? 0;
    final enabled = totalMeasures > 0 && eventCount > 1;
    final currentMeasure = !enabled
        ? 0
        : piece!
              .measureIndexForEvent(controller.eventIndex)
              .clamp(0, totalMeasures - 1);
    final currentMistakes = controller.measureMistakes[currentMeasure] ?? 0;
    final tooltipText = totalMeasures == 0
        ? ''
        : (currentMistakes > 0
              ? L10n.measureMistakesCount(currentMeasure + 1, currentMistakes)
              : (controller.playedMeasures.contains(currentMeasure) ||
                        controller.completed
                    ? L10n.measureClean(currentMeasure + 1)
                    : L10n.measurePosition(currentMeasure + 1, totalMeasures)));

    return Semantics(
      label: L10n.visibleMeasures,
      value: totalMeasures == 0
          ? '—'
          : L10n.measurePosition(currentMeasure + 1, totalMeasures),
      increasedValue: enabled && currentMeasure < totalMeasures - 1
          ? L10n.measurePosition(currentMeasure + 2, totalMeasures)
          : null,
      decreasedValue: enabled && currentMeasure > 0
          ? L10n.measurePosition(currentMeasure, totalMeasures)
          : null,
      slider: true,
      enabled: enabled,
      onIncrease: enabled && currentMeasure < totalMeasures - 1
          ? () => controller.seekToMeasure(currentMeasure + 1)
          : null,
      onDecrease: enabled && currentMeasure > 0
          ? () => controller.seekToMeasure(currentMeasure - 1)
          : null,
      child: Tooltip(
        message: tooltipText,
        child: LayoutBuilder(
          builder: (context, constraints) {
            int measureAt(Offset local) {
              final fraction = (local.dx / constraints.maxWidth).clamp(
                0.0,
                0.9999,
              );
              return (fraction * totalMeasures).floor().clamp(
                0,
                totalMeasures - 1,
              );
            }

            void handlePrimaryDown(Offset local) {
              if (!enabled || constraints.maxWidth <= 0) return;
              final target = measureAt(local);
              _pointerDownMeasure = target;
              final hitHandle = _hitLoopHandle(
                local,
                constraints.maxWidth,
                totalMeasures,
              );
              if (hitHandle != null) {
                _loopDragAnchor = hitHandle == _HeatmapLoopHandle.start
                    ? controller.loopEndMeasure
                    : controller.loopStartMeasure;
              } else if (HardwareKeyboard.instance.isShiftPressed) {
                final anchor = controller.loopStartMeasure ?? currentMeasure;
                _loopDragAnchor = target;
                controller.setLoopMeasures(anchor, target);
              } else {
                _loopDragAnchor = null;
                controller.seekToMeasure(target);
              }
            }

            void handlePrimaryDragStart(Offset local) {
              if (!enabled || constraints.maxWidth <= 0) return;
              final target = measureAt(local);
              if (_loopDragAnchor != null) {
                controller.setLoopMeasures(_loopDragAnchor!, target);
              } else if (HardwareKeyboard.instance.isShiftPressed) {
                final anchor = _pointerDownMeasure ?? target;
                _loopDragAnchor = anchor;
                controller.setLoopMeasures(anchor, target);
              } else {
                _loopDragAnchor = null;
                controller.seekToMeasure(target);
              }
            }

            void handlePrimaryDragUpdate(Offset local) {
              if (!enabled || constraints.maxWidth <= 0) return;
              final target = measureAt(local);
              if (_loopDragAnchor != null ||
                  HardwareKeyboard.instance.isShiftPressed) {
                final anchor =
                    _loopDragAnchor ?? _pointerDownMeasure ?? target;
                _loopDragAnchor = anchor;
                controller.setLoopMeasures(anchor, target);
              } else {
                controller.seekToMeasure(target);
              }
            }

            return MouseRegion(
              cursor: !enabled
                  ? SystemMouseCursors.basic
                  : (_hoveringLoopHandle || _loopDragAnchor != null
                        ? SystemMouseCursors.resizeLeftRight
                        : SystemMouseCursors.click),
              onHover: enabled
                  ? (event) {
                      final over =
                          _hitLoopHandle(
                            event.localPosition,
                            constraints.maxWidth,
                            totalMeasures,
                          ) !=
                          null;
                      if (over != _hoveringLoopHandle) {
                        setState(() => _hoveringLoopHandle = over);
                      }
                    }
                  : null,
              onExit: (_) {
                if (_hoveringLoopHandle) {
                  setState(() => _hoveringLoopHandle = false);
                }
              },
              child: Listener(
                onPointerDown: enabled
                    ? (e) {
                        _pointerDownMeasure = measureAt(e.localPosition);
                        final hit = _hitLoopHandle(
                          e.localPosition,
                          constraints.maxWidth,
                          totalMeasures,
                        );
                        if (hit != null) {
                          _loopDragAnchor = hit == _HeatmapLoopHandle.start
                              ? controller.loopEndMeasure
                              : controller.loopStartMeasure;
                        } else if (!HardwareKeyboard.instance.isShiftPressed) {
                          _loopDragAnchor = null;
                        }
                      }
                    : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTapDown: enabled
                      ? (d) => handlePrimaryDown(d.localPosition)
                      : null,
                  onHorizontalDragStart: enabled
                      ? (d) => handlePrimaryDragStart(d.localPosition)
                      : null,
                  onHorizontalDragUpdate: enabled
                      ? (d) => handlePrimaryDragUpdate(d.localPosition)
                      : null,
                  onHorizontalDragEnd: enabled
                      ? (_) {
                          setState(() {
                            _loopDragAnchor = null;
                            _pointerDownMeasure = null;
                          });
                        }
                      : null,
                  onSecondaryTapDown: enabled
                      ? (d) {
                          final target = measureAt(d.localPosition);
                          _loopDragAnchor = target;
                          controller.setLoopMeasures(target, target);
                        }
                      : null,
                  child: SizedBox(
                    height: 24,
                    width: constraints.maxWidth,
                    child: CustomPaint(
                      painter: _MeasureHeatmapPainter(
                        palette: palette,
                        totalMeasures: totalMeasures,
                        currentMeasure: currentMeasure,
                        completed: controller.completed,
                        playedMeasures: Set<int>.of(controller.playedMeasures),
                        measureMistakes: Map<int, int>.of(
                          controller.measureMistakes,
                        ),
                        loopStart: controller.loopStartMeasure,
                        loopEnd: controller.loopEndMeasure,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _MeasureHeatmapPainter extends CustomPainter {
  const _MeasureHeatmapPainter({
    required this.palette,
    required this.totalMeasures,
    required this.currentMeasure,
    required this.completed,
    required this.playedMeasures,
    required this.measureMistakes,
    required this.loopStart,
    required this.loopEnd,
  });

  final AppPalette palette;
  final int totalMeasures;
  final int currentMeasure;
  final bool completed;
  final Set<int> playedMeasures;
  final Map<int, int> measureMistakes;
  final int? loopStart;
  final int? loopEnd;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    if (totalMeasures <= 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width / 2, cy),
            width: size.width,
            height: 4,
          ),
          const Radius.circular(2),
        ),
        Paint()..color = palette.border,
      );
      return;
    }

    final geom = _HeatmapBarLayout(
      width: size.width,
      totalMeasures: totalMeasures,
    );

    for (var b = 0; b < geom.buckets; b++) {
      final startM = (b * totalMeasures) ~/ geom.buckets;
      final endM = math.max(
        startM,
        ((b + 1) * totalMeasures) ~/ geom.buckets - 1,
      );
      var mistakes = 0;
      var played = completed;
      for (var m = startM; m <= endM; m++) {
        mistakes += measureMistakes[m] ?? 0;
        if (playedMeasures.contains(m)) played = true;
      }
      final isCurrent = currentMeasure >= startM && currentMeasure <= endM;
      final inLoop =
          loopStart != null &&
          loopEnd != null &&
          endM >= loopStart! &&
          startM <= loopEnd!;

      final Color fill;
      if (mistakes >= 2) {
        fill = palette.wrongFill;
      } else if (mistakes == 1) {
        fill = palette.warn;
      } else if (played) {
        fill = palette.clean;
      } else if (isCurrent) {
        fill = palette.primary.withValues(alpha: 0.55);
      } else {
        fill = palette.border;
      }

      final x = geom.bucketLeft(b);
      final segHeight = isCurrent ? 9.5 : 6.0;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, cy - segHeight / 2, geom.segWidth, segHeight),
        const Radius.circular(2.5),
      );
      canvas.drawRRect(rect, Paint()..color = fill);
      if (isCurrent) {
        canvas.drawRRect(
          rect,
          Paint()
            ..color = palette.primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
      if (inLoop) {
        canvas.drawLine(
          Offset(x, cy + 7.5),
          Offset(x + geom.segWidth, cy + 7.5),
          Paint()
            ..color = palette.primary
            ..strokeWidth = 2.0
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    final endpoints = geom.loopEndpoints(loopStart, loopEnd);
    if (endpoints != null) {
      final (leftX, rightX) = endpoints;
      final handlePaint = Paint()..color = palette.primary;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(leftX - 1.2, cy - 6.0, 2.8, 14.5),
          const Radius.circular(1.4),
        ),
        handlePaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rightX - 1.6, cy - 6.0, 2.8, 14.5),
          const Radius.circular(1.4),
        ),
        handlePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MeasureHeatmapPainter oldDelegate) {
    return oldDelegate.palette != palette ||
        oldDelegate.totalMeasures != totalMeasures ||
        oldDelegate.currentMeasure != currentMeasure ||
        oldDelegate.completed != completed ||
        oldDelegate.loopStart != loopStart ||
        oldDelegate.loopEnd != loopEnd ||
        oldDelegate.playedMeasures.length != playedMeasures.length ||
        oldDelegate.measureMistakes.length != measureMistakes.length ||
        !_sameMap(oldDelegate.measureMistakes, measureMistakes);
  }

  static bool _sameMap(Map<int, int> a, Map<int, int> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }
}
