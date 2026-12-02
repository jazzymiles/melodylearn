import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../geometry/staff_position.dart';
import '../geometry/staff_units.dart';
import '../layout/grand_staff_layout.dart';
import '../models/measure.dart';
import '../models/note.dart';
import '../rendering/barline_renderer.dart';
import '../rendering/accidental_state.dart';
import '../rendering/clef_renderer.dart';
import '../rendering/glyph_provider.dart';
import '../rendering/key_signature_renderer.dart';
import '../rendering/note_renderer.dart';
import '../rendering/stem_renderer.dart';
import '../rendering/time_signature_renderer.dart';
import 'notation_view.dart';

enum LoopBoundaryHandle { start, end }

class GrandStaffNotationView extends StatefulWidget {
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
    this.onBeatScrub,
    this.onLoopHandleDragStart,
    this.onLoopHandleDragUpdate,
    this.onLoopHandleDragEnd,
    this.fitExactWidth = false,
    this.visibleMeasuresInViewport,
    this.stickyClefHeader = false,
    this.surfaceColor,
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
  final ValueChanged<double>? onBeatScrub;
  final ValueChanged<LoopBoundaryHandle>? onLoopHandleDragStart;
  final void Function(
    LoopBoundaryHandle handle,
    int visualMeasureOffset,
    Offset globalPosition,
  )?
  onLoopHandleDragUpdate;
  final VoidCallback? onLoopHandleDragEnd;
  final bool fitExactWidth;
  final int? visibleMeasuresInViewport;
  final bool stickyClefHeader;
  final Color? surfaceColor;
  final NotationConfig config;

  /// Computes the visual measure index (or extrapolated offset) for [localDx].
  static int measureOffsetForLayout(GrandStaffLayout layout, double localDx) {
    if (layout.measures.isEmpty) return 0;
    for (var i = 0; i < layout.measures.length; i++) {
      final m = layout.measures[i];
      if (localDx >= m.startX && localDx <= m.endX) return i;
    }
    final avgWidth = math.max(
      40.0,
      (layout.measures.last.endX - layout.measures.first.startX) /
          layout.measures.length,
    );
    if (localDx < layout.measures.first.startX) {
      return -(((layout.measures.first.startX - localDx) / avgWidth).ceil());
    }
    for (var i = 0; i < layout.measures.length - 1; i++) {
      if (localDx < layout.measures[i + 1].startX) return i;
    }
    return (layout.measures.length - 1) +
        (((localDx - layout.measures.last.endX) / avgWidth).ceil());
  }

  @override
  State<GrandStaffNotationView> createState() => _GrandStaffNotationViewState();
}

class _GrandStaffNotationViewState extends State<GrandStaffNotationView> {
  final GlobalKey _surfaceKey = GlobalKey();
  final ValueNotifier<(double, double)?> _visibleXRange = ValueNotifier(null);
  LoopBoundaryHandle? _draggingHandle;
  LoopBoundaryHandle? _hoveredHandle;

  @override
  void dispose() {
    _visibleXRange.dispose();
    super.dispose();
  }

  void _updateHandleDrag(LoopBoundaryHandle handle, GrandStaffLayout layout, Offset globalPos) {
    final callback = widget.onLoopHandleDragUpdate;
    if (callback == null) return;
    final box = _surfaceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final local = box.globalToLocal(globalPos);
    final offset = GrandStaffNotationView.measureOffsetForLayout(
      layout,
      local.dx,
    );
    callback(handle, offset, globalPos);
  }

  void _endHandleDrag() {
    if (_draggingHandle == null) return;
    setState(() => _draggingHandle = null);
    widget.onLoopHandleDragEnd?.call();
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config;
    if (config.notationStyle != null) {
      GlyphProvider.setNotationStyle(config.notationStyle!);
    }
    final trebleMeasures = widget.trebleMeasures;
    final bassMeasures = widget.bassMeasures;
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
      exactContentWidth: widget.fitExactWidth ? configuredViewportWidth : null,
      visibleMeasuresInViewport: widget.visibleMeasuresInViewport,
      viewportWidth: widget.visibleMeasuresInViewport != null
          ? configuredViewportWidth
          : null,
    );
    final viewportWidth = math.max(
      1.0,
      (config.width ?? layout.contentWidth) - config.padding.horizontal,
    );
    final paintWidth = widget.fitExactWidth
        ? viewportWidth
        : math.max(viewportWidth, layout.contentWidth);
    final minPaintHeight = widget.fitExactWidth ? 104.0 : 180.0;
    final paintHeight = math.max(
      minPaintHeight,
      (config.height ?? 280) - config.padding.vertical,
    );
    final followX = widget.followBeat == null
        ? null
        : layout.measures
              .map((measure) => measure.xForBeat(widget.followBeat!))
              .whereType<double>()
              .firstOrNull;

    final staffHeight = config.staffSpaceSize * 4;
    final interStaffGap =
        config.staffSpaceSize * (paintHeight < 150 ? 5.5 : 7.0);
    final systemHeight = staffHeight * 2 + interStaffGap;
    final trebleTop = math.max(0.0, (paintHeight - systemHeight) / 2);
    final bassTop = trebleTop + staffHeight + interStaffGap;
    final loopTop = math.max(4.0, trebleTop - config.staffSpaceSize * 2.0);
    final loopBottom = math.min(
      paintHeight - 4.0,
      bassTop + staffHeight + config.staffSpaceSize * 1.8,
    );
    final badgeTop = math.max(0.0, loopTop - 7);

    double? loopLeft;
    double? loopRight;
    if (widget.loopMeasureRange != null && layout.measures.isNotEmpty) {
      final startIdx = widget.loopMeasureRange!.$1.clamp(
        0,
        layout.measures.length - 1,
      );
      final endIdx = widget.loopMeasureRange!.$2.clamp(
        0,
        layout.measures.length - 1,
      );
      loopLeft = layout.measures[startIdx].startX;
      loopRight = layout.measures[endIdx].endX;
    }

    final interactiveLoop = widget.onLoopHandleDragUpdate != null;
    final mountStartHandle =
        interactiveLoop &&
        ((widget.showLoopStartBadge && loopLeft != null) ||
            _draggingHandle == LoopBoundaryHandle.start);
    final mountEndHandle =
        interactiveLoop &&
        ((widget.showLoopEndBadge && loopRight != null) ||
            _draggingHandle == LoopBoundaryHandle.end);

    Widget buildLoopHandle({
      required LoopBoundaryHandle handle,
      required Key handleKey,
      required double left,
      required double width,
    }) {
      final top = math.max(0.0, badgeTop - 4);
      final height = math.max(24.0, loopBottom - top + 4);
      return Positioned(
        left: left,
        top: top,
        width: width,
        height: height,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          onEnter: (_) => setState(() => _hoveredHandle = handle),
          onExit: (_) {
            if (_hoveredHandle == handle) {
              setState(() => _hoveredHandle = null);
            }
          },
          child: GestureDetector(
            key: handleKey,
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) {},
            onHorizontalDragStart: (details) {
              setState(() => _draggingHandle = handle);
              widget.onLoopHandleDragStart?.call(handle);
              _updateHandleDrag(handle, layout, details.globalPosition);
            },
            onHorizontalDragUpdate: (details) {
              _updateHandleDrag(handle, layout, details.globalPosition);
            },
            onHorizontalDragEnd: (_) => _endHandleDrag(),
            onHorizontalDragCancel: _endHandleDrag,
            child: const SizedBox.expand(),
          ),
        ),
      );
    }

    final score = SizedBox(
      key: _surfaceKey,
      width: paintWidth,
      height: paintHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: widget.onBeatTap == null
                  ? null
                  : (details) {
                      final beat = layout.nearestBeatForX(
                        details.localPosition.dx,
                      );
                      if (beat != null) widget.onBeatTap!(beat);
                    },
              child: CustomPaint(
                painter: _GrandStaffPainter(
                  trebleMeasures: trebleMeasures,
                  bassMeasures: bassMeasures,
                  activeTrebleNotes: widget.activeTrebleNotes,
                  activeBassNotes: widget.activeBassNotes,
                  activeBassNoteColor: widget.activeBassNoteColor,
                  measureLabels: widget.measureLabels,
                  playheadX: widget.showPlayhead ? followX : null,
                  activeMeasureIndex: widget.activeMeasureIndex,
                  loopMeasureRange: widget.loopMeasureRange,
                  showLoopStartBadge: widget.showLoopStartBadge,
                  showLoopEndBadge: widget.showLoopEndBadge,
                  activeLoopHandle: _draggingHandle ?? _hoveredHandle,
                  loopColor: widget.loopColor,
                  config: config,
                  layout: layout,
                  visibleXRange: widget.visibleMeasuresInViewport != null
                      ? _visibleXRange
                      : null,
                ),
              ),
            ),
          ),
          if (mountStartHandle)
            buildLoopHandle(
              handle: LoopBoundaryHandle.start,
              handleKey: const ValueKey('score-loop-handle-a'),
              left: math.max(0.0, (loopLeft ?? 0.0) - 8),
              width: 26,
            ),
          if (mountEndHandle)
            buildLoopHandle(
              handle: LoopBoundaryHandle.end,
              handleKey: const ValueKey('score-loop-handle-b'),
              left: math.max(
                (loopLeft ?? 0.0) + 18,
                (loopRight ?? paintWidth) - 20,
              ),
              width: 28,
            ),
        ],
      ),
    );

    Widget? stickyOverlay;
    if (widget.stickyClefHeader && trebleMeasures.isNotEmpty) {
      final clefRenderer = ClefRenderer(staffSpaceSize: config.staffSpaceSize);
      final keyRenderer = KeySignatureRenderer(
        staffSpaceSize: config.staffSpaceSize,
      );
      final clefW = math.max(
        clefRenderer.getWidth(ClefType.treble),
        clefRenderer.getWidth(ClefType.bass),
      );
      final firstM = trebleMeasures.first;
      final keyW = firstM.keySignature.accidentals == 0
          ? 0.0
          : keyRenderer.getWidth(firstM.keySignature) +
                config.staffSpaceSize * 0.85;
      final overlayWidth =
          config.leftMargin + clefW + config.staffSpaceSize * 1.1 + keyW + 14;
      stickyOverlay = SizedBox(
        width: overlayWidth,
        height: paintHeight,
        child: CustomPaint(
          painter: _StickyClefOverlayPainter(
            firstMeasure: firstM,
            config: config,
            surfaceColor: widget.surfaceColor ?? const Color(0x00000000),
          ),
        ),
      );
    }

    return SizedBox(
      width: config.width,
      height: config.height,
      child: Padding(
        padding: config.padding,
        child: LayoutBuilder(
          builder: (context, constraints) => _ScoreHorizontalViewport(
            followX: followX,
            viewportWidth: constraints.constrainWidth(paintWidth),
            contentWidth: paintWidth,
            fitExactWidth: widget.fitExactWidth,
            continuousLookahead: widget.visibleMeasuresInViewport != null,
            layout: layout,
            onBeatScrub: widget.onBeatScrub,
            visibleXRange: widget.visibleMeasuresInViewport != null
                ? _visibleXRange
                : null,
            stickyClefOverlay: stickyOverlay,
            child: score,
          ),
        ),
      ),
    );
  }
}

class _ScoreHorizontalViewport extends StatefulWidget {
  const _ScoreHorizontalViewport({
    required this.child,
    required this.followX,
    required this.viewportWidth,
    required this.contentWidth,
    this.fitExactWidth = false,
    this.continuousLookahead = false,
    required this.layout,
    this.onBeatScrub,
    this.visibleXRange,
    this.stickyClefOverlay,
  });

  final Widget child;
  final double? followX;
  final double viewportWidth;
  final double contentWidth;
  final bool fitExactWidth;
  final bool continuousLookahead;
  final GrandStaffLayout layout;
  final ValueChanged<double>? onBeatScrub;
  final ValueNotifier<(double, double)?>? visibleXRange;
  final Widget? stickyClefOverlay;

  @override
  State<_ScoreHorizontalViewport> createState() =>
      _ScoreHorizontalViewportState();
}

class _ScoreHorizontalViewportState extends State<_ScoreHorizontalViewport>
    with SingleTickerProviderStateMixin {
  late final ScrollController _controller;
  late final AnimationController _glideController;
  double _glideFrom = 0.0;
  double _glideTo = 0.0;
  bool _draggingCanvas = false;
  double? _scrubFocusX;
  Timer? _wheelScrubCooldown;

  double _followOffset(double pixels) {
    final width = widget.viewportWidth;
    final maxExtent = math.max(0.0, widget.contentWidth - width);
    final offset = pixels.clamp(0.0, maxExtent);
    final x = widget.followX;
    if (x == null || maxExtent <= 0) return offset;
    if (widget.continuousLookahead) {
      final minVisible = offset + math.min(widget.layout.headerEndX + 12, width * 0.16);
      final maxVisible = offset + width * 0.34;
      if (offset <= 2.0 && x <= width * 0.34) {
        return 0.0;
      }
      if (x >= minVisible && x <= maxVisible) {
        return offset;
      }
      return (x - width * 0.24).clamp(0.0, maxExtent);
    }
    final inset = math.min(40.0, width / 4);
    if (x >= offset + inset && x <= offset + width - inset) {
      return offset;
    }
    return (x - width * 0.35).clamp(0.0, maxExtent);
  }

  void _syncVisibleRange([double? explicitOffset]) {
    final notifier = widget.visibleXRange;
    if (notifier == null) return;
    final offset = explicitOffset ??
        (_controller.hasClients ? _controller.offset : _followOffset(0));
    const step = 180.0;
    const pad = 420.0;
    final start = ((offset - pad) / step).floor() * step;
    final end = ((offset + widget.viewportWidth + pad) / step).ceil() * step;
    notifier.value = (start, end);
  }

  void _onGlideTick() {
    if (!_controller.hasClients) return;
    final t = Curves.easeOutCubic.transform(_glideController.value);
    final maxExtent = math.max(0.0, widget.contentWidth - widget.viewportWidth);
    final next = (_glideFrom + (_glideTo - _glideFrom) * t).clamp(
      0.0,
      maxExtent,
    );
    _controller.jumpTo(next);
  }

  @override
  void initState() {
    super.initState();
    final initial = _followOffset(0);
    _controller = ScrollController(
      initialScrollOffset: initial,
      keepScrollOffset: false,
    )..addListener(_syncVisibleRange);
    _glideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    )..addListener(_onGlideTick);
    _syncVisibleRange(initial);
  }

  @override
  void didUpdateWidget(_ScoreHorizontalViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncVisibleRange();
    if (_draggingCanvas || (_wheelScrubCooldown?.isActive ?? false)) return;
    if (!_controller.hasClients ||
        (widget.followX == oldWidget.followX &&
            widget.viewportWidth == oldWidget.viewportWidth &&
            widget.contentWidth == oldWidget.contentWidth)) {
      return;
    }
    final offset = _followOffset(_controller.offset);
    final delta = (offset - _controller.offset).abs();
    if (delta < 0.5) return;
    final x = widget.followX;
    final currentlyOnScreen =
        x != null &&
        x >= _controller.offset + 16.0 &&
        x <= _controller.offset + widget.viewportWidth - 20.0;
    if (widget.continuousLookahead &&
        currentlyOnScreen &&
        widget.viewportWidth == oldWidget.viewportWidth &&
        delta < widget.viewportWidth * 1.15) {
      _glideFrom = _controller.offset;
      _glideTo = offset;
      unawaited(_glideController.forward(from: 0.0));
    } else {
      _glideController.stop();
      _controller.jumpTo(offset);
    }
  }

  @override
  void dispose() {
    _wheelScrubCooldown?.cancel();
    _glideController
      ..removeListener(_onGlideTick)
      ..dispose();
    _controller.removeListener(_syncVisibleRange);
    _controller.dispose();
    super.dispose();
  }

  void _scrubByDelta(double dx, {required bool fromWheel}) {
    if (widget.onBeatScrub == null || widget.fitExactWidth) return;
    _glideController.stop();
    final width = widget.viewportWidth;
    final maxExtent = math.max(0.0, widget.contentWidth - width);
    final minBeatX = widget.layout.headerEndX;
    final maxBeatX = math.max(minBeatX, widget.layout.contentWidth - 8.0);
    final currentOffset = _controller.hasClients ? _controller.offset : 0.0;
    final nextOffset = (currentOffset + dx).clamp(0.0, maxExtent);
    if (_controller.hasClients && nextOffset != currentOffset) {
      _controller.jumpTo(nextOffset);
    }
    final baseFocus =
        _scrubFocusX ??
        widget.followX ??
        (currentOffset + width * 0.24).clamp(minBeatX, maxBeatX);
    final nextFocus = (baseFocus + dx).clamp(minBeatX, maxBeatX);
    _scrubFocusX = nextFocus;
    if (fromWheel) {
      _wheelScrubCooldown?.cancel();
      _wheelScrubCooldown = Timer(const Duration(milliseconds: 240), () {
        _scrubFocusX = null;
      });
    }
    final beat = widget.layout.nearestBeatForX(nextFocus);
    if (beat != null) {
      widget.onBeatScrub!(beat);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canScrubHorizontally =
        !widget.fitExactWidth && widget.onBeatScrub != null;
    Widget viewport = SingleChildScrollView(
      controller: _controller,
      physics: (widget.fitExactWidth || canScrubHorizontally)
          ? const NeverScrollableScrollPhysics()
          : null,
      scrollDirection: Axis.horizontal,
      child: widget.child,
    );

    if (widget.stickyClefOverlay != null) {
      viewport = Stack(
        children: [
          viewport,
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final show = _controller.hasClients && _controller.offset > 10.0;
              if (!show) return const SizedBox.shrink();
              return Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(child: child),
              );
            },
            child: widget.stickyClefOverlay,
          ),
        ],
      );
    }

    if (!canScrubHorizontally) return viewport;

    return Listener(
      onPointerSignal: (signal) {
        if (signal is PointerScrollEvent) {
          final delta = signal.scrollDelta.dx.abs() >= signal.scrollDelta.dy.abs()
              ? signal.scrollDelta.dx
              : signal.scrollDelta.dy;
          if (delta.abs() > 0.2) {
            _scrubByDelta(delta, fromWheel: true);
          }
        }
      },
      child: MouseRegion(
        cursor: _draggingCanvas
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.grab,
        child: GestureDetector(
          key: const ValueKey('score-horizontal-drag-surface'),
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) {
            _wheelScrubCooldown?.cancel();
            setState(() {
              _draggingCanvas = true;
              _scrubFocusX = widget.followX;
            });
          },
          onHorizontalDragUpdate: (details) {
            if (details.delta.dx == 0) return;
            _scrubByDelta(-details.delta.dx, fromWheel: false);
          },
          onHorizontalDragEnd: (_) {
            setState(() {
              _draggingCanvas = false;
              _scrubFocusX = null;
            });
          },
          onHorizontalDragCancel: () {
            setState(() {
              _draggingCanvas = false;
              _scrubFocusX = null;
            });
          },
          child: viewport,
        ),
      ),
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
    this.activeLoopHandle,
    this.loopColor,
    required this.config,
    required this.layout,
    this.visibleXRange,
  }) : super(repaint: visibleXRange);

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
  final LoopBoundaryHandle? activeLoopHandle;
  final Color? loopColor;
  final NotationConfig config;
  final GrandStaffLayout layout;
  final ValueNotifier<(double, double)?>? visibleXRange;

  @override
  void paint(Canvas canvas, Size size) {
    if (trebleMeasures.isEmpty) return;
    if (config.notationStyle != null) {
      GlyphProvider.setNotationStyle(config.notationStyle!);
    }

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
    final barlineColor =
        Color.lerp(config.staffLineColor, config.noteColor, 0.30) ??
        config.staffLineColor;
    final barlineRenderer = BarlineRenderer(
      staffSpaceSize: config.staffSpaceSize,
      color: barlineColor,
    );

    final staffHeight = noteRenderer.staffRenderer.height;
    final interStaffGap =
        config.staffSpaceSize * (size.height < 150 ? 5.5 : 7.0);
    final systemHeight = staffHeight * 2 + interStaffGap;
    final trebleTop = math.max(0.0, (size.height - systemHeight) / 2);
    final bassTop = trebleTop + staffHeight + interStaffGap;
    final trebleOrigin = Offset(config.leftMargin, trebleTop);
    final bassOrigin = Offset(config.leftMargin, bassTop);
    final staffWidth = layout.measures.isEmpty
        ? config.staffSpaceSize * 8
        : layout.measures.last.endX - config.leftMargin;

    // 1. A-B Loop Region Overlay (behind staves, spanning cleanly barline-to-barline)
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
        Paint()..color = loopColor!.withValues(alpha: 0.055),
      );
      _paintDashedRRect(
        canvas,
        loopRect,
        Paint()
          ..color = loopColor!.withValues(alpha: 0.34)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      if (showLoopStartBadge) {
        final active = activeLoopHandle == LoopBoundaryHandle.start;
        if (active) {
          canvas.drawLine(
            Offset(loopLeft, loopTop),
            Offset(loopLeft, loopBottom),
            Paint()
              ..color = loopColor!.withValues(alpha: 0.75)
              ..strokeWidth = 2.0,
          );
        }
        _paintLoopBadge(
          canvas,
          Offset(loopLeft, math.max(0.0, loopTop - 7)),
          'A',
          loopColor!,
          emphasized: active,
        );
      }
      if (showLoopEndBadge) {
        final active = activeLoopHandle == LoopBoundaryHandle.end;
        if (active) {
          canvas.drawLine(
            Offset(loopRight, loopTop),
            Offset(loopRight, loopBottom),
            Paint()
              ..color = loopColor!.withValues(alpha: 0.75)
              ..strokeWidth = 2.0,
          );
        }
        _paintLoopBadge(
          canvas,
          Offset(
            math.max(loopLeft + 20, loopRight - 18),
            math.max(0.0, loopTop - 7),
          ),
          'B',
          loopColor!,
          emphasized: active,
        );
      }
    }

    noteRenderer.staffRenderer.paint(canvas, trebleOrigin, staffWidth);
    noteRenderer.staffRenderer.paint(canvas, bassOrigin, staffWidth);

    final firstMeasure = trebleMeasures.first;
    final clefWidth = math.max(
      clefRenderer.getWidth(ClefType.treble),
      clefRenderer.getWidth(ClefType.bass),
    );
    var headerX = config.leftMargin + config.staffSpaceSize * 0.32;
    clefRenderer.paint(canvas, headerX, trebleTop, ClefType.treble);
    clefRenderer.paint(canvas, headerX, bassTop, ClefType.bass);
    headerX += clefWidth + config.staffSpaceSize * 0.78;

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
          config.staffSpaceSize * 0.85;
    }

    timeRenderer.paint(canvas, headerX, trebleTop, firstMeasure.timeSignature);
    timeRenderer.paint(canvas, headerX, bassTop, firstMeasure.timeSignature);

    final systemBarPaint = Paint()
      ..color = barlineColor
      ..strokeWidth = StaffUnits.barlineThickness.toPixels(
        config.staffSpaceSize,
      );
    canvas.drawLine(
      Offset(config.leftMargin, trebleTop),
      Offset(config.leftMargin, bassTop + staffHeight),
      systemBarPaint,
    );
    _paintGrandStaffBrace(
      canvas,
      leftX: config.leftMargin,
      topY: trebleTop,
      bottomY: bassTop + staffHeight,
      staffSpaceSize: config.staffSpaceSize,
      color: barlineColor,
    );

    // 2. Non-intrusive Playhead Indicator (marker above staff + inter-staff guide
    //    so noteheads, stems, and hollow whole/half notes are never skewered).
    if (playheadX != null) {
      final pTop = math.max(5.0, trebleTop - config.staffSpaceSize * 1.65);
      canvas.drawCircle(
        Offset(playheadX!, pTop),
        2.7,
        Paint()..color = config.activeNoteColor.withValues(alpha: 0.90),
      );
      final gapTop = trebleTop + staffHeight + config.staffSpaceSize * 0.85;
      final gapBottom = bassTop - config.staffSpaceSize * 0.85;
      if (gapBottom > gapTop + 4) {
        final guideRect = Rect.fromLTRB(
          playheadX! - 1,
          gapTop,
          playheadX! + 1,
          gapBottom,
        );
        canvas.drawLine(
          Offset(playheadX!, gapTop),
          Offset(playheadX!, gapBottom),
          Paint()
            ..strokeWidth = 1.25
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                config.activeNoteColor.withValues(alpha: 0.36),
                bassActiveColor.withValues(alpha: 0.36),
              ],
            ).createShader(guideRect),
        );
      }
    }

    final visRange = visibleXRange?.value;
    for (var index = 0; index < layout.measures.length; index++) {
      final measureLayout = layout.measures[index];
      if (visRange != null &&
          (measureLayout.endX < visRange.$1 ||
              measureLayout.startX > visRange.$2)) {
        continue;
      }
      if (index < measureLabels.length && measureLabels[index].isNotEmpty) {
        final labelFamily = GlyphProvider.currentStyle.labelFontFamily;
        final label = TextPainter(
          text: TextSpan(
            text: measureLabels[index],
            style: TextStyle(
              fontFamily: labelFamily ?? 'Arial',
              package: labelFamily != null ? GlyphProvider.packageName : null,
              fontSize: labelFamily != null ? 12.5 : 11,
              color: config.noteColor.withValues(alpha: 0.56),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final labelX = index == 0
            ? measureLayout.startX
            : measureLayout.startX + 6.0;
        if (labelX + label.width <= size.width - 2.0) {
          label.paint(
            canvas,
            Offset(
              labelX,
              math.max(0.0, trebleTop - config.staffSpaceSize * 3.1),
            ),
          );
        }
        label.dispose();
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

  static void _paintGrandStaffBrace(
    Canvas canvas, {
    required double leftX,
    required double topY,
    required double bottomY,
    required double staffSpaceSize,
    required Color color,
  }) {
    if (leftX < staffSpaceSize * 0.9) return;
    final midY = (topY + bottomY) / 2.0;
    final h = bottomY - topY;
    final w = math.min(leftX - 2.0, staffSpaceSize * 0.92);
    final xRight = leftX - 2.2;
    final xTip = xRight - w;
    final outer = Path()
      ..moveTo(xRight, topY)
      ..cubicTo(
        xRight - w * 0.95,
        topY + h * 0.08,
        xTip + w * 0.42,
        midY - h * 0.08,
        xTip,
        midY,
      )
      ..cubicTo(
        xTip + w * 0.42,
        midY + h * 0.08,
        xRight - w * 0.95,
        bottomY - h * 0.08,
        xRight,
        bottomY,
      )
      ..cubicTo(
        xRight - w * 0.62,
        bottomY - h * 0.10,
        xTip + w * 0.72,
        midY + h * 0.06,
        xTip + w * 0.24,
        midY,
      )
      ..cubicTo(
        xTip + w * 0.72,
        midY - h * 0.06,
        xRight - w * 0.62,
        topY + h * 0.10,
        xRight,
        topY,
      )
      ..close();
    canvas.drawPath(outer, Paint()..color = color);
  }

  void _paintLoopBadge(
    Canvas canvas,
    Offset topLeft,
    String text,
    Color color, {
    bool emphasized = false,
  }) {
    final inflate = emphasized ? 1.2 : 0.0;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        topLeft.dx - inflate,
        topLeft.dy - inflate,
        18 + inflate * 2,
        14 + inflate * 2,
      ),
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

    final beats = {...elementsByBeat.keys, ...measure.graceNotes.keys}.toList()..sort();
    for (final beat in beats) {
      final x = measureLayout.xForBeat(beat) ?? measureLayout.endX;
      final ornaments = measure.graceNotes[beat] ?? const [];
      for (var index = 0; index < ornaments.length; index++) {
        final spacing = GraceNoteGroup.spacingInStaffSpaces * config.staffSpaceSize;
        noteRenderer.paintGraceGroup(
          canvas,
          group: ornaments[index],
          staffOrigin: staffOrigin,
          x: x - (ornaments.length - index) * spacing,
          clef: clef,
          accidentals: accidentalState,
        );
      }
      final elements = elementsByBeat[beat] ?? const [];
      final notes = elements.whereType<Note>().toList();
      for (final rest in elements.whereType<Rest>()) {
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
    final stemLength = StaffUnits.stemLength.toPixels(config.staffSpaceSize);
    final stemRenderer = noteRenderer.stemRenderer;
    for (final event in group.events) {
      final x = measureLayout.xForBeat(event.beat);
      if (x == null) continue;
      final sorted = [...event.notes]
        ..sort((a, b) => a.pitch.midiNumber.compareTo(b.pitch.midiNumber));
      final tipAnchorNote = group.direction == StemDirection.up
          ? sorted.last
          : sorted.first;
      final startAnchorNote = group.direction == StemDirection.up
          ? sorted.first
          : sorted.last;
      final tipPos = StaffPosition.forPitch(tipAnchorNote.pitch, clef);
      final startPos = StaffPosition.forPitch(startAnchorNote.pitch, clef);
      final tipNoteY =
          staffOrigin.dy + noteRenderer.staffRenderer.positionToY(tipPos);
      final startNoteY =
          staffOrigin.dy + noteRenderer.staffRenderer.positionToY(startPos);
      final stemX = stemRenderer.stemXForNote(x, group.direction);
      final stemOriginY = stemRenderer.stemStartYForNote(
        startNoteY,
        group.direction,
      );
      final naturalEndY =
          tipNoteY +
          (group.direction == StemDirection.up ? -stemLength : stemLength);
      points.add(
        _BeamPoint(
          x: stemX,
          noteY: stemOriginY,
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

    final allActive = group.events.every(
      (event) => event.notes.any(activeNotes.contains),
    );
    final beamColor = allActive ? noteRenderer.activeColor : config.noteColor;
    final stemThickness = stemRenderer.effectiveThickness;
    for (final point in points) {
      final pointActive = point.event.notes.any(activeNotes.contains);
      final stemPaint = Paint()
        ..color = pointActive ? noteRenderer.activeColor : config.noteColor
        ..strokeWidth = stemThickness
        ..strokeCap = StrokeCap.butt
        ..style = PaintingStyle.stroke;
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
      beamColor,
      halfStemWidth: stemThickness / 2.0,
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
        color: beamColor,
        halfStemWidth: stemThickness / 2.0,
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
    required double halfStemWidth,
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
          halfStemWidth: halfStemWidth,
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
          halfStemWidth: halfStemWidth,
        );
        startIndex = null;
      }
    }
  }

  void _paintBeamSegment(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color, {
    double halfStemWidth = 0.0,
  }) {
    final halfBeam =
        StaffUnits.beamThickness.toPixels(config.staffSpaceSize) / 2.0;
    final left = start.dx <= end.dx ? start : end;
    final right = start.dx <= end.dx ? end : start;
    final x0 = left.dx - halfStemWidth;
    final x1 = right.dx + halfStemWidth;
    final dx = math.max(0.001, right.dx - left.dx);
    final slope = (right.dy - left.dy) / dx;
    final y0 = left.dy - slope * halfStemWidth;
    final y1 = right.dy + slope * halfStemWidth;
    final path = Path()
      ..moveTo(x0, y0 - halfBeam)
      ..lineTo(x1, y1 - halfBeam)
      ..lineTo(x1, y1 + halfBeam)
      ..lineTo(x0, y0 + halfBeam)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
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
            final visRange = visibleXRange?.value;
            if (visRange == null ||
                (endPoint.dx >= visRange.$1 && startPoint.dx <= visRange.$2)) {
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
        oldDelegate.activeLoopHandle != activeLoopHandle ||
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

class _StickyClefOverlayPainter extends CustomPainter {
  const _StickyClefOverlayPainter({
    required this.firstMeasure,
    required this.config,
    required this.surfaceColor,
  });

  final Measure firstMeasure;
  final NotationConfig config;
  final Color surfaceColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (config.notationStyle != null) {
      GlyphProvider.setNotationStyle(config.notationStyle!);
    }
    final noteRenderer = NoteRenderer(
      staffSpaceSize: config.staffSpaceSize,
      color: config.noteColor,
      activeColor: config.activeNoteColor,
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
    final fadeWidth = math.min(14.0, size.width * 0.2);
    final solidRight = math.max(0.0, size.width - fadeWidth);
    if (surfaceColor.a > 0) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, solidRight, size.height),
        Paint()..color = surfaceColor,
      );
      final fadeRect = Rect.fromLTWH(solidRight, 0, fadeWidth, size.height);
      canvas.drawRect(
        fadeRect,
        Paint()
          ..shader = LinearGradient(
            colors: [surfaceColor, surfaceColor.withValues(alpha: 0.0)],
          ).createShader(fadeRect),
      );
    }

    final staffHeight = noteRenderer.staffRenderer.height;
    final interStaffGap =
        config.staffSpaceSize * (size.height < 150 ? 5.5 : 7.0);
    final systemHeight = staffHeight * 2 + interStaffGap;
    final trebleTop = math.max(0.0, (size.height - systemHeight) / 2);
    final bassTop = trebleTop + staffHeight + interStaffGap;
    final staffWidth = math.max(0.0, solidRight - config.leftMargin);
    noteRenderer.staffRenderer.paint(
      canvas,
      Offset(config.leftMargin, trebleTop),
      staffWidth,
    );
    noteRenderer.staffRenderer.paint(
      canvas,
      Offset(config.leftMargin, bassTop),
      staffWidth,
    );

    final clefWidth = math.max(
      clefRenderer.getWidth(ClefType.treble),
      clefRenderer.getWidth(ClefType.bass),
    );
    var headerX = config.leftMargin + config.staffSpaceSize * 0.32;
    clefRenderer.paint(canvas, headerX, trebleTop, ClefType.treble);
    clefRenderer.paint(canvas, headerX, bassTop, ClefType.bass);
    headerX += clefWidth + config.staffSpaceSize * 0.78;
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
    }
    final barlineColor =
        Color.lerp(config.staffLineColor, config.noteColor, 0.30) ??
        config.staffLineColor;
    canvas.drawLine(
      Offset(config.leftMargin, trebleTop),
      Offset(config.leftMargin, bassTop + staffHeight),
      Paint()
        ..color = barlineColor
        ..strokeWidth = StaffUnits.barlineThickness.toPixels(
          config.staffSpaceSize,
        ),
    );
    _GrandStaffPainter._paintGrandStaffBrace(
      canvas,
      leftX: config.leftMargin,
      topY: trebleTop,
      bottomY: bassTop + staffHeight,
      staffSpaceSize: config.staffSpaceSize,
      color: barlineColor,
    );
  }

  @override
  bool shouldRepaint(covariant _StickyClefOverlayPainter oldDelegate) {
    return oldDelegate.firstMeasure != firstMeasure ||
        oldDelegate.config != config ||
        oldDelegate.surfaceColor != surfaceColor;
  }
}
