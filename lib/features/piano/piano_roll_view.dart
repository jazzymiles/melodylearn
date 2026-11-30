import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../app/accessible_icon_button.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import '../../models/music_helpers.dart';
import '../../models/piece.dart';
import '../../services/score_timeline.dart';

class PianoViewportMetrics {
  const PianoViewportMetrics({
    this.scrollOffset = 0,
    this.contentWidth = 52 * 32.0,
    this.globalLeft = 0,
    this.viewportWidth = 0,
  });

  final double scrollOffset;
  final double contentWidth;
  final double globalLeft;
  final double viewportWidth;

  @override
  bool operator ==(Object other) =>
      other is PianoViewportMetrics &&
      (other.scrollOffset - scrollOffset).abs() < 0.25 &&
      (other.contentWidth - contentWidth).abs() < 0.25 &&
      (other.globalLeft - globalLeft).abs() < 0.25 &&
      (other.viewportWidth - viewportWidth).abs() < 0.25;

  @override
  int get hashCode => Object.hash(
    scrollOffset.round(),
    contentWidth.round(),
    globalLeft.round(),
    viewportWidth.round(),
  );
}

class _ExpandedMeasureBar {
  const _ExpandedMeasureBar({
    required this.startTick,
    required this.endTick,
    required this.measureIndex,
    required this.label,
  });

  final int startTick;
  final int endTick;
  final int measureIndex;
  final String label;
}

class PianoRollLookaheadView extends StatefulWidget {
  const PianoRollLookaheadView({
    super.key,
    required this.piece,
    required this.currentIndex,
    required this.handSelection,
    required this.pressedNotes,
    required this.viewportNotifier,
    this.pianoScrollController,
    this.tempo = 72,
    this.isRealtimeAdvancing = false,
    this.loopStartMeasure,
    this.loopEndMeasure,
    this.onSeekToEvent,
    this.onClose,
    this.fullScreen = false,
    this.compact = false,
  });

  final Piece piece;
  final int currentIndex;
  final HandSelection handSelection;
  final Set<int> pressedNotes;
  final ValueNotifier<PianoViewportMetrics> viewportNotifier;
  final ScrollController? pianoScrollController;
  final double tempo;
  final bool isRealtimeAdvancing;
  final int? loopStartMeasure;
  final int? loopEndMeasure;
  final ValueChanged<int>? onSeekToEvent;
  final VoidCallback? onClose;
  final bool fullScreen;
  final bool compact;

  @override
  State<PianoRollLookaheadView> createState() => _PianoRollLookaheadViewState();
}

class _PianoRollLookaheadViewState extends State<PianoRollLookaheadView>
    with SingleTickerProviderStateMixin {
  final GlobalKey _paintKey = GlobalKey();
  late final Ticker _ticker;

  double _displayedTick = 0;
  Duration _lastElapsed = Duration.zero;
  bool _userDragging = false;

  // Real-time continuous playback / Flow interpolation state
  double _realtimeStartTick = 0;
  double _realtimeCeilingTick = 0;
  Duration? _realtimeOrigin;

  // Step-by-step short glide state (120ms easeOut, stops immediately when done)
  bool _glidingStep = false;
  double _glideFromTick = 0;
  double _glideToTick = 0;
  Duration? _glideOrigin;

  Piece? _cachedPiece;
  List<_ExpandedMeasureBar> _cachedBars = const [];

  List<_ExpandedMeasureBar> _expandedBarsFor(Piece piece) {
    if (identical(piece, _cachedPiece)) return _cachedBars;
    _cachedPiece = piece;
    if (piece.scoreMeasures.isEmpty) {
      _cachedBars = const [];
      return _cachedBars;
    }
    List<int> order;
    try {
      order = ScoreTimeline.measureOrder(piece.scoreMeasures);
    } catch (_) {
      order = List<int>.generate(piece.scoreMeasures.length, (i) => i);
    }
    final bars = <_ExpandedMeasureBar>[];
    var cursor = 0;
    for (final mIdx in order) {
      final m = piece.scoreMeasures[mIdx];
      final span = math.max(1, m.endTick - m.startTick);
      bars.add(
        _ExpandedMeasureBar(
          startTick: cursor,
          endTick: cursor + span,
          measureIndex: mIdx,
          label: m.number == '0' ? '' : m.number,
        ),
      );
      cursor += span;
    }
    _cachedBars = bars;
    return bars;
  }

  int _targetTickForIndex(Piece piece, int index) {
    if (piece.events.isEmpty) return 0;
    final clamped = index.clamp(0, piece.events.length - 1).toInt();
    return piece.events[clamped].tick;
  }

  double _maxPieceTick(Piece piece) {
    if (piece.events.isEmpty) return 0.0;
    return math
        .max(piece.totalTicks, piece.events.last.tick)
        .toDouble();
  }

  int _stepCeilingTick(Piece piece, int index) {
    if (piece.events.isEmpty) return 0;
    final clamped = index.clamp(0, piece.events.length - 1).toInt();
    final ev = piece.events[clamped];
    if (clamped + 1 < piece.events.length) {
      final next = piece.events[clamped + 1];
      if (widget.loopEndMeasure == null ||
          next.measureIndex <= widget.loopEndMeasure!) {
        return next.tick;
      }
    }
    if (widget.loopEndMeasure != null && piece.scoreMeasures.isNotEmpty) {
      final bars = _expandedBarsFor(piece);
      for (final b in bars) {
        if (b.endTick > ev.tick && b.measureIndex == widget.loopEndMeasure) {
          return b.endTick;
        }
      }
    }
    return math.max(
      piece.totalTicks,
      ev.tick +
          ev.noteDetails.fold<int>(
            ev.durationDivisions,
            (mx, d) => math.max(mx, d.durationDivisions),
          ),
    );
  }

  static double _advanceTickBySeconds(
    Piece piece,
    double fromTick,
    double elapsedSec,
    double tempoScale,
  ) {
    if (elapsedSec <= 0 || tempoScale <= 0) return fromTick;
    var cursor = fromTick;
    var remainingSec = elapsedSec;
    var bpm = (piece.tempo ?? 72).toDouble();
    for (final change in piece.tempoChanges) {
      if (change.tick <= cursor) {
        bpm = change.bpm.toDouble();
        continue;
      }
      final ticksPerSec = (bpm * tempoScale / 60.0) * piece.divisions;
      if (ticksPerSec <= 0) break;
      final segTicks = change.tick - cursor;
      final segSec = segTicks / ticksPerSec;
      if (remainingSec <= segSec) {
        return cursor + remainingSec * ticksPerSec;
      }
      remainingSec -= segSec;
      cursor = change.tick.toDouble();
      bpm = change.bpm.toDouble();
    }
    final ticksPerSec = (bpm * tempoScale / 60.0) * piece.divisions;
    return cursor + remainingSec * math.max(0.0, ticksPerSec);
  }

  @override
  void initState() {
    super.initState();
    _displayedTick = _targetTickForIndex(
      widget.piece,
      widget.currentIndex,
    ).toDouble();
    _ticker = createTicker(_onTick);
    if (widget.isRealtimeAdvancing) {
      _startRealtimeAnchor();
    }
  }

  void _startRealtimeAnchor() {
    final target = _targetTickForIndex(
      widget.piece,
      widget.currentIndex,
    ).toDouble();
    _glidingStep = false;
    _glideOrigin = null;
    _displayedTick = target;
    _realtimeStartTick = target;
    _realtimeCeilingTick = _stepCeilingTick(
      widget.piece,
      widget.currentIndex,
    ).toDouble();
    _realtimeOrigin = null;
    if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void _stopMotionAt(double tick) {
    _glidingStep = false;
    _glideOrigin = null;
    _realtimeOrigin = null;
    _displayedTick = tick;
    if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    _lastElapsed = elapsed;
    if (_userDragging) {
      _ticker.stop();
      return;
    }
    if (widget.isRealtimeAdvancing) {
      _realtimeOrigin ??= elapsed;
      final dtSec = (elapsed - _realtimeOrigin!).inMicroseconds / 1000000.0;
      final tempoScale = widget.tempo / (widget.piece.tempo ?? 72);
      final next = _advanceTickBySeconds(
        widget.piece,
        _realtimeStartTick,
        dtSec,
        tempoScale,
      ).clamp(_realtimeStartTick, _realtimeCeilingTick);
      if ((next - _displayedTick).abs() >= 0.02) {
        setState(() => _displayedTick = next);
      }
      return;
    }

    if (_glidingStep) {
      _glideOrigin ??= elapsed;
      const glideUs = 120000;
      final progress =
          ((elapsed - _glideOrigin!).inMicroseconds / glideUs).clamp(0.0, 1.0);
      final eased = Curves.easeOutCubic.transform(progress);
      final next = _glideFromTick + (_glideToTick - _glideFromTick) * eased;
      if (progress >= 1.0) {
        setState(() => _stopMotionAt(_glideToTick));
      } else {
        setState(() => _displayedTick = next);
      }
      return;
    }

    _ticker.stop();
  }

  @override
  void didUpdateWidget(covariant PianoRollLookaheadView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_userDragging && identical(oldWidget.piece, widget.piece)) {
      return;
    }
    final pieceChanged = !identical(oldWidget.piece, widget.piece);
    final target = _targetTickForIndex(
      widget.piece,
      widget.currentIndex,
    ).toDouble();

    if (pieceChanged) {
      _userDragging = false;
      if (widget.isRealtimeAdvancing) {
        _startRealtimeAnchor();
      } else {
        _stopMotionAt(target);
      }
      return;
    }

    if (widget.isRealtimeAdvancing) {
      if (!oldWidget.isRealtimeAdvancing ||
          oldWidget.currentIndex != widget.currentIndex ||
          (oldWidget.tempo - widget.tempo).abs() > 0.05) {
        _realtimeStartTick = oldWidget.isRealtimeAdvancing &&
                oldWidget.currentIndex == widget.currentIndex
            ? _displayedTick
            : target;
        _displayedTick = _realtimeStartTick;
        _realtimeCeilingTick = _stepCeilingTick(
          widget.piece,
          widget.currentIndex,
        ).toDouble();
        _realtimeOrigin = _ticker.isActive ? _lastElapsed : null;
        _glidingStep = false;
        if (!_ticker.isActive) {
          _ticker.start();
        }
      }
      return;
    }

    if (oldWidget.isRealtimeAdvancing) {
      _stopMotionAt(target);
      return;
    }

    if (oldWidget.currentIndex != widget.currentIndex) {
      final delta = target - _displayedTick;
      if (delta > 0 && delta <= widget.piece.divisions * 8) {
        _glideFromTick = _displayedTick;
        _glideToTick = target;
        _glideOrigin = _ticker.isActive ? _lastElapsed : null;
        _glidingStep = true;
        if (!_ticker.isActive) {
          _ticker.start();
        }
      } else {
        _stopMotionAt(target);
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  static double _horizonTicksForHeight(
    Piece piece,
    double height,
    bool fullScreen,
  ) {
    final quarters = fullScreen
        ? (height / 22.0).clamp(8.0, 24.0)
        : (height / 13.0).clamp(6.0, 10.0);
    return math.max(1.0, piece.divisions * quarters);
  }

  int _nearestEventIndexForTick(double tick) {
    final events = widget.piece.events;
    if (events.isEmpty) return 0;
    var bestIdx = 0;
    var bestDist = (events.first.tick - tick).abs();
    for (var i = 1; i < events.length; i++) {
      final dist = (events[i].tick - tick).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  void _applyCanvasDelta(Offset delta, Size paintSize) {
    final scroll = widget.pianoScrollController;
    if (scroll != null && scroll.hasClients && delta.dx != 0) {
      final nextX = (scroll.offset - delta.dx).clamp(
        0.0,
        scroll.position.maxScrollExtent,
      );
      if (nextX != scroll.offset) {
        scroll.jumpTo(nextX);
      }
    }

    if (delta.dy != 0 && paintSize.height > 0 && widget.piece.events.isNotEmpty) {
      final horizon = _horizonTicksForHeight(
        widget.piece,
        paintSize.height,
        widget.fullScreen,
      );
      // Dragging canvas downwards pulls future notes down toward the keys
      // (advancing forward in time); dragging upwards rewinds.
      final tickDelta = (delta.dy / paintSize.height) * horizon;
      final nextTick = (_displayedTick + tickDelta).clamp(
        0.0,
        _maxPieceTick(widget.piece),
      );
      setState(() => _displayedTick = nextTick);
      final seek = widget.onSeekToEvent;
      if (seek != null) {
        final targetIdx = _nearestEventIndexForTick(nextTick);
        if (targetIdx != widget.currentIndex) {
          seek(targetIdx);
        }
      }
    }
  }

  void _handlePointerSignal(PointerSignalEvent event, Size paintSize) {
    if (event is! PointerScrollEvent) return;
    _applyCanvasDelta(
      Offset(-event.scrollDelta.dx, event.scrollDelta.dy),
      paintSize,
    );
  }

  void _handleTapSeek(Offset localPos, Size paintSize) {
    final seek = widget.onSeekToEvent;
    final events = widget.piece.events;
    if (seek == null || events.isEmpty || paintSize.height <= 0) return;
    final horizon = _horizonTicksForHeight(
      widget.piece,
      paintSize.height,
      widget.fullScreen,
    );
    final rel = (1.0 - (localPos.dy / paintSize.height)).clamp(0.0, 1.0);
    final tappedTick = _displayedTick + rel * horizon;
    seek(_nearestEventIndexForTick(tappedTick));
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bars = _expandedBarsFor(widget.piece);

    Widget buildRollSurface(Size availableSize) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder<PianoViewportMetrics>(
            valueListenable: widget.viewportNotifier,
            builder: (context, viewport, _) {
              final paintBox =
                  _paintKey.currentContext?.findRenderObject() as RenderBox?;
              final paintGlobalLeft =
                  (paintBox != null && paintBox.attached && paintBox.hasSize)
                  ? paintBox.localToGlobal(Offset.zero).dx
                  : 0.0;
              final keyOriginX =
                  (viewport.globalLeft != 0 || paintGlobalLeft != 0)
                  ? (viewport.globalLeft - paintGlobalLeft)
                  : 0.0;
              return Listener(
                onPointerSignal: (e) => _handlePointerSignal(e, availableSize),
                child: MouseRegion(
                  cursor: _userDragging
                      ? SystemMouseCursors.grabbing
                      : SystemMouseCursors.grab,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: widget.onSeekToEvent != null
                        ? (d) => _handleTapSeek(d.localPosition, availableSize)
                        : null,
                    onPanStart: (_) {
                      _ticker.stop();
                      setState(() => _userDragging = true);
                    },
                    onPanUpdate: (d) => _applyCanvasDelta(d.delta, availableSize),
                    onPanEnd: (_) {
                      final snapped = _targetTickForIndex(
                        widget.piece,
                        widget.currentIndex,
                      ).toDouble();
                      setState(() {
                        _userDragging = false;
                        _displayedTick = snapped;
                      });
                      if (widget.isRealtimeAdvancing) {
                        _startRealtimeAnchor();
                      }
                    },
                    onPanCancel: () {
                      setState(() => _userDragging = false);
                      if (widget.isRealtimeAdvancing) {
                        _startRealtimeAnchor();
                      }
                    },
                    child: CustomPaint(
                      key: _paintKey,
                      painter: _PianoRollPainter(
                        piece: widget.piece,
                        bars: bars,
                        currentIndex: widget.currentIndex,
                        nowTick: _displayedTick,
                        fullScreen: widget.fullScreen,
                        handSelection: widget.handSelection,
                        loopStartMeasure: widget.loopStartMeasure,
                        loopEndMeasure: widget.loopEndMeasure,
                        pressedNotes: Set<int>.of(widget.pressedNotes),
                        viewport: viewport,
                        keyOriginX: keyOriginX,
                        palette: palette,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (!widget.fullScreen)
            Positioned(
              top: 4,
              left: 10,
              child: IgnorePointer(
                child: Text(
                  L10n.pianoRollView,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: palette.textMuted.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ),
          if (widget.onClose != null && !widget.fullScreen)
            Positioned(
              top: 2,
              right: 4,
              child: SizedBox(
                width: 24,
                height: 24,
                child: AccessibleIconButton(
                  key: const ValueKey('close-piano-roll'),
                  tooltip: L10n.close,
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close_rounded, size: 14),
                ),
              ),
            ),
        ],
      );
    }

    if (widget.fullScreen) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(
            constraints.maxWidth,
            constraints.hasBoundedHeight ? constraints.maxHeight : 320,
          );
          return Container(
            decoration: BoxDecoration(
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
            ),
            clipBehavior: Clip.antiAlias,
            child: buildRollSurface(size),
          );
        },
      );
    }

    final stripHeight = widget.compact ? 82.0 : 108.0;
    return LayoutBuilder(
      builder: (context, constraints) => Container(
        height: stripHeight,
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadii.control),
          ),
          border: Border.all(color: palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: buildRollSurface(Size(constraints.maxWidth, stripHeight)),
      ),
    );
  }
}

class _PianoRollPainter extends CustomPainter {
  _PianoRollPainter({
    required this.piece,
    required this.bars,
    required this.currentIndex,
    required this.nowTick,
    required this.fullScreen,
    required this.handSelection,
    required this.loopStartMeasure,
    required this.loopEndMeasure,
    required this.pressedNotes,
    required this.viewport,
    required this.keyOriginX,
    required this.palette,
  });

  final Piece piece;
  final List<_ExpandedMeasureBar> bars;
  final int currentIndex;
  final double nowTick;
  final bool fullScreen;
  final HandSelection handSelection;
  final int? loopStartMeasure;
  final int? loopEndMeasure;
  final Set<int> pressedNotes;
  final PianoViewportMetrics viewport;
  final double keyOriginX;
  final AppPalette palette;

  /// Exact non-overlapping horizontal center (in white-key width units from A0)
  /// for each of the 88 piano keys (MIDI 21..108). Every column shares the exact
  /// same width (`0.48 * whiteWidth`) and sits directly above its physical key.
  static double _laneCenterInWhiteUnits(int midi) {
    if (midi <= 21) return 0.36; // A0
    if (midi == 22) return 1.00; // A#0
    if (midi == 23) return 1.64; // B0
    if (midi >= 108) return 51.50; // C8
    final octaveIdx = (midi - 24) ~/ 12;
    final pc = (midi - 24) % 12;
    const pcOffsets = <double>[
      0.36, // C
      1.00, // C#
      1.50, // D
      2.00, // D#
      2.64, // E
      3.35, // F
      3.95, // F#
      4.47, // G
      5.00, // G#
      5.53, // A
      6.05, // A#
      6.65, // B
    ];
    return 2.0 + octaveIdx * 7.0 + pcOffsets[pc];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final whiteWidth = math.max(8.0, viewport.contentWidth / 52.0);
    final barWidth = (whiteWidth * 0.48).clamp(3.0, 28.0);
    final scrollX = viewport.scrollOffset;
    final hasLoop = loopStartMeasure != null && loopEndMeasure != null;

    // Octave (C) and sub-octave (F) vertical guides aligned 1:1 with the keyboard.
    final octaveGuidePaint = Paint()
      ..color = palette.border.withValues(alpha: 0.52)
      ..strokeWidth = 0.85;
    final subGuidePaint = Paint()
      ..color = palette.border.withValues(alpha: 0.25)
      ..strokeWidth = 0.7;
    for (var oct = 0; oct <= 7; oct++) {
      final cWhite = 2.0 + oct * 7.0;
      final cx = keyOriginX + cWhite * whiteWidth - scrollX;
      if (cx >= -2 && cx <= size.width + 2) {
        canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), octaveGuidePaint);
      }
      if (oct < 7) {
        final fx = keyOriginX + (cWhite + 3.0) * whiteWidth - scrollX;
        if (fx >= -2 && fx <= size.width + 2) {
          canvas.drawLine(Offset(fx, 0), Offset(fx, size.height), subGuidePaint);
        }
      }
    }

    if (piece.events.isEmpty) return;
    final clampedIdx = currentIndex.clamp(0, piece.events.length - 1).toInt();
    final horizonTicks = _PianoRollLookaheadViewState._horizonTicksForHeight(
      piece,
      size.height,
      fullScreen,
    );
    final endTick = nowTick + horizonTicks;

    double yForTick(num tick) {
      final rel = (tick - nowTick) / horizonTicks;
      return size.height * (1.0 - rel);
    }

    // Horizontal measure grid lines using expanded playback barlines (repeat-safe).
    final barPaint = Paint()
      ..color = palette.border.withValues(alpha: 0.65)
      ..strokeWidth = 0.9;
    int? loopBoundaryTick;
    for (final bar in bars) {
      if (hasLoop &&
          loopBoundaryTick == null &&
          bar.endTick >= nowTick &&
          bar.measureIndex == loopEndMeasure) {
        loopBoundaryTick = bar.endTick;
      }
      if (bar.startTick <= nowTick) continue;
      if (bar.startTick > endTick) break;
      final y = yForTick(bar.startTick);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), barPaint);
      if (fullScreen &&
          bar.label.isNotEmpty &&
          y >= 14 &&
          y <= size.height - 6) {
        final tp = TextPainter(
          text: TextSpan(
            text: bar.label,
            style: TextStyle(
              fontFamily: 'Arial',
              fontSize: 10,
              color: palette.textMuted.withValues(alpha: 0.75),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(8, y - tp.height - 2));
        tp.dispose();
      }
    }

    // Render all note columns with uniform width and crisp non-overlapping lanes.
    for (var i = 0; i < piece.events.length; i++) {
      final ev = piece.events[i];
      if (ev.tick > endTick) break;
      final evMaxEnd = ev.noteDetails.fold<int>(
        ev.tick + ev.durationDivisions,
        (mx, d) => math.max(mx, ev.tick + d.durationDivisions),
      );
      if (evMaxEnd <= nowTick) continue;

      final outsideLoop =
          hasLoop &&
          (ev.measureIndex < loopStartMeasure! ||
              ev.measureIndex > loopEndMeasure! ||
              (loopBoundaryTick != null && ev.tick >= loopBoundaryTick));

      for (final detail in ev.noteDetails) {
        final midi = detail.midi;
        if (midi < 21 || midi > 108) continue;

        final noteStart = ev.tick.toDouble();
        final noteEnd =
            (ev.tick + math.max(1, detail.durationDivisions)).toDouble();
        if (noteEnd <= nowTick || noteStart > endTick) continue;

        final centerUnits = _laneCenterInWhiteUnits(midi);
        final x = keyOriginX + centerUnits * whiteWidth - barWidth / 2.0 - scrollX;
        if (x + barWidth < 0 || x > size.width) continue;

        final bottomY = yForTick(math.max(nowTick, noteStart)).clamp(
          0.0,
          size.height,
        );
        final rawTopY = yForTick(math.min(endTick, noteEnd)).clamp(
          0.0,
          size.height,
        );
        final barHeight = math.max(5.0, bottomY - rawTopY - 1.5);
        final topY = (bottomY - barHeight).clamp(0.0, size.height);

        final isRight = detail.staff == 1;
        final activeForHand = switch (handSelection) {
          HandSelection.both => true,
          HandSelection.right => isRight,
          HandSelection.left => !isRight,
        };
        final isCurrentStep =
            !outsideLoop &&
            activeForHand &&
            (i == clampedIdx ||
                (noteStart <= nowTick + 0.05 && noteEnd > nowTick));
        final isHeld = isCurrentStep && pressedNotes.contains(midi);

        final black = isBlackKey(midi);
        final baseColor = isRight ? palette.target : palette.leftHand;
        var alpha = !activeForHand
            ? 0.24
            : (isCurrentStep ? 0.96 : (black ? 0.84 : 0.72));
        if (outsideLoop) alpha *= 0.22;

        final fill = isHeld && !outsideLoop
            ? palette.primary
            : baseColor.withValues(alpha: alpha);

        final rrect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, topY, barWidth, barHeight),
          const Radius.circular(3.5),
        );
        canvas.drawRRect(rrect, Paint()..color = fill);
        if (isCurrentStep) {
          canvas.drawRRect(
            rrect,
            Paint()
              ..color = isHeld ? palette.primary : baseColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
        }
      }
    }

    // Draw A-B loop end horizon marker if visible.
    if (loopBoundaryTick != null &&
        loopBoundaryTick > nowTick &&
        loopBoundaryTick <= endTick) {
      final y = yForTick(loopBoundaryTick);
      final dashPaint = Paint()
        ..color = palette.primary.withValues(alpha: 0.65)
        ..strokeWidth = 1.2;
      for (var dx = 0.0; dx < size.width; dx += 8.0) {
        canvas.drawLine(
          Offset(dx, y),
          Offset(math.min(size.width, dx + 4.5), y),
          dashPaint,
        );
      }
    }

    // Bottom strike line.
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      Paint()
        ..color = palette.primary.withValues(alpha: 0.45)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _PianoRollPainter oldDelegate) =>
      oldDelegate.piece != piece ||
      oldDelegate.currentIndex != currentIndex ||
      (oldDelegate.nowTick - nowTick).abs() >= 0.01 ||
      oldDelegate.fullScreen != fullScreen ||
      oldDelegate.handSelection != handSelection ||
      oldDelegate.loopStartMeasure != loopStartMeasure ||
      oldDelegate.loopEndMeasure != loopEndMeasure ||
      oldDelegate.viewport != viewport ||
      (oldDelegate.keyOriginX - keyOriginX).abs() >= 0.2 ||
      oldDelegate.palette != palette ||
      oldDelegate.pressedNotes.length != pressedNotes.length ||
      !oldDelegate.pressedNotes.containsAll(pressedNotes);
}
