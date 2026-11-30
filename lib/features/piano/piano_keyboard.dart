import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import '../../app/accessible_icon_button.dart';
import '../../models/music_helpers.dart';
import '../../services/studio_storage.dart';
import 'piano_roll_view.dart';

enum KeyLabelVisibility { cOnly, all, none }

class PianoKeyboard extends StatefulWidget {
  const PianoKeyboard({
    super.key,
    required this.pressedNotes,
    required this.playbackNotes,
    required this.targetNotes,
    required this.showTargets,
    required this.onToggleTargets,
    required this.onNoteDown,
    required this.onNoteUp,
    this.leftHandTargetNotes = const {},
    this.rightHandTargetNotes = const {},
    this.targetNoteLabels = const {},
    this.wrongPressedNotes = const {},
    this.lastWrongMidi,
    this.wrongNoteSequence = 0,
    this.focusMidi,
    this.keyLabelVisibility,
    this.customKeyLabelBuilder,
    this.activeMidiRange,
    this.qwertyLabels = const {},
    this.qwertyEnabled = false,
    this.qwertyOctave = 4,
    this.onToggleQwerty,
    this.midiCommandOverlayActive = false,
    this.midiCommandKeyNote,
    this.viewportNotifier,
    this.scrollController,
    this.leading,
    this.showHintsControl = true,
    this.expanded = true,
    this.onExpandedChanged,
  });

  final Set<int> pressedNotes, playbackNotes, targetNotes;
  final Set<int> leftHandTargetNotes, rightHandTargetNotes, wrongPressedNotes;
  final Map<int, String> targetNoteLabels;
  final int? lastWrongMidi;
  final int wrongNoteSequence;
  final int? focusMidi;
  final KeyLabelVisibility? keyLabelVisibility;
  final String Function(int midi)? customKeyLabelBuilder;
  final (int, int)? activeMidiRange;
  final bool showTargets;
  final VoidCallback onToggleTargets;
  final void Function(int midi, {int velocity, bool sourceIsMidi}) onNoteDown;
  final void Function(int midi, {bool sourceIsMidi}) onNoteUp;
  final Map<int, String> qwertyLabels;
  final bool qwertyEnabled;
  final int qwertyOctave;
  final VoidCallback? onToggleQwerty;
  final bool midiCommandOverlayActive;
  final int? midiCommandKeyNote;
  final ValueNotifier<PianoViewportMetrics>? viewportNotifier;
  final ScrollController? scrollController;
  final Widget? leading;
  final bool showHintsControl;
  final bool expanded;
  final ValueChanged<bool>? onExpandedChanged;

  @override
  State<PianoKeyboard> createState() => _PianoKeyboardState();
}

class _PianoKeyboardState extends State<PianoKeyboard> {
  final GlobalKey _rootKey = GlobalKey();
  ScrollController? _internalScroll;
  ScrollController get _scroll =>
      widget.scrollController ?? (_internalScroll ??= ScrollController());
  double _keyWidth = 32;
  double _bodyHeight = 156;
  double _contentWidth = 52 * 32;
  bool _fit = false;
  final _whiteNotes = [
    for (var i = 21; i <= 108; i++)
      if (!isBlackKey(i)) i,
  ];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_publishViewport);
    _followTarget();
  }

  PianoViewportMetrics _currentMetrics([double? fallbackViewportWidth]) {
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final box = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    final hasGeometry = box != null && box.attached && box.hasSize;
    final globalLeft = hasGeometry ? box.localToGlobal(Offset.zero).dx : 0.0;
    final viewportWidth = hasGeometry
        ? box.size.width
        : (fallbackViewportWidth ?? 0.0);
    return PianoViewportMetrics(
      scrollOffset: offset,
      contentWidth: _contentWidth,
      globalLeft: globalLeft,
      viewportWidth: viewportWidth,
    );
  }

  void _publishViewport() {
    final notifier = widget.viewportNotifier;
    if (notifier == null) return;
    final next = _currentMetrics();
    if (notifier.value != next) notifier.value = next;
  }

  @override
  void didUpdateWidget(PianoKeyboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      (oldWidget.scrollController ?? _internalScroll)?.removeListener(
        _publishViewport,
      );
      _scroll.addListener(_publishViewport);
    }
    if (!setEquals(oldWidget.targetNotes, widget.targetNotes) ||
        oldWidget.focusMidi != widget.focusMidi ||
        (!oldWidget.expanded && widget.expanded)) {
      _followTarget();
    }
  }

  void _followTarget() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || !widget.expanded || _fit) {
        return;
      }
      final int? target = widget.targetNotes.isNotEmpty
          ? widget.targetNotes.reduce(math.min)
          : widget.focusMidi != null
          ? ((widget.focusMidi! ~/ 12) * 12).clamp(21, 108).toInt()
          : null;
      if (target == null) return;
      final whiteWidth = _contentWidth / 52;
      final x = _whiteNotes.where((note) => note < target).length * whiteWidth;
      final position = _scroll.position;
      if (x < position.pixels ||
          x + whiteWidth > position.pixels + position.viewportDimension) {
        final centered = x - position.viewportDimension / 2;
        final snapped = whiteWidth > 0
            ? (centered / whiteWidth).round() * whiteWidth
            : centered;
        _scroll.jumpTo(snapped.clamp(0.0, position.maxScrollExtent));
      }
    });
  }

  void _zoom(double delta) {
    setState(() {
      _fit = false;
      _keyWidth = (_keyWidth + delta).clamp(24, 48);
    });
    _followTarget();
  }

  @override
  void dispose() {
    _scroll.removeListener(_publishViewport);
    _internalScroll?.dispose();
    super.dispose();
  }

  Color _color(AppPalette palette, int midi) {
    final black = isBlackKey(midi);
    if (widget.pressedNotes.contains(midi)) {
      if (widget.wrongPressedNotes.contains(midi)) {
        return black ? palette.wrongBlackKey : palette.wrongFill;
      }
      return palette.pressed;
    }
    if (widget.playbackNotes.contains(midi)) return palette.primary;
    if (widget.showTargets && widget.targetNotes.contains(midi)) {
      final leftOnly =
          widget.leftHandTargetNotes.contains(midi) &&
          !widget.rightHandTargetNotes.contains(midi);
      if (leftOnly) {
        return black ? palette.leftHandBlackKey : palette.leftHandFill;
      }
      return black ? palette.targetBlackKey : palette.targetFill;
    }
    return black ? palette.blackKey : palette.whiteKey;
  }

  String _visibleRange(double viewportWidth, {double? offset}) {
    final currentOffset = offset ?? (_scroll.hasClients ? _scroll.offset : 0.0);
    final whiteWidth = _contentWidth / 52;
    final first = (currentOffset / whiteWidth).floor().clamp(0, 51);
    final last =
        ((currentOffset + viewportWidth) / whiteWidth).ceil().clamp(1, 52) - 1;
    return '${pianoNoteName(_whiteNotes[first])} — ${pianoNoteName(_whiteNotes[last])}';
  }

  Widget _toolbar(AppPalette palette, double width) {
    final showRange = width >= 420;
    return SizedBox(
      height: 34,
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: palette.textMuted,
            minimumSize: const Size(30, 30),
            maximumSize: const Size(30, 30),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child:
                  widget.leading ??
                  Row(
                    children: [
                      Icon(
                        Icons.piano_outlined,
                        size: 15,
                        color: palette.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          L10n.keys88,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.text,
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
            ),
            const SizedBox(width: 8),
            if (widget.showHintsControl) ...[
              if (width >= 650)
                TextButton.icon(
                  onPressed: widget.onToggleTargets,
                  icon: Icon(
                    widget.showTargets
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 15,
                  ),
                  label: Text(L10n.hints),
                  style: TextButton.styleFrom(
                    foregroundColor: widget.showTargets
                        ? palette.primary
                        : palette.textMuted,
                    textStyle: const TextStyle(
                      fontFamily: 'Arial',
                      fontSize: 11,
                    ),
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                )
              else
                AccessibleIconButton(
                  tooltip: L10n.hints,
                  onPressed: widget.onToggleTargets,
                  icon: Icon(
                    widget.showTargets
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 15,
                    color: widget.showTargets
                        ? palette.primary
                        : palette.textMuted,
                  ),
                ),
              const SizedBox(width: 4),
            ],
            if (showRange) ...[
              AnimatedBuilder(
                animation: _scroll,
                builder: (context, _) => Text(
                  _visibleRange(width),
                  style: TextStyle(fontSize: 10, color: palette.textMuted),
                ),
              ),
              const SizedBox(width: 10),
              Container(width: 1, height: 12, color: palette.border),
              const SizedBox(width: 6),
            ],
            if (widget.onToggleQwerty != null && width >= 520) ...[
              Semantics(
                label: L10n.macKeyboard,
                selected: widget.qwertyEnabled,
                button: true,
                child: Tooltip(
                  message: L10n.macKeyboardHint(widget.qwertyOctave),
                  child: TextButton.icon(
                    key: const ValueKey('qwerty-toggle'),
                    onPressed: widget.onToggleQwerty,
                    icon: const Icon(Icons.keyboard_alt_outlined, size: 14),
                    label: Text('C${widget.qwertyOctave}'),
                    style: TextButton.styleFrom(
                      foregroundColor: widget.qwertyEnabled
                          ? palette.primary
                          : palette.textMuted,
                      backgroundColor: widget.qwertyEnabled
                          ? palette.primaryTint
                          : Colors.transparent,
                      textStyle: const TextStyle(
                        fontFamily: 'Arial',
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                      minimumSize: const Size(0, 27),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Semantics(
              selected: _fit,
              child: Tooltip(
                message: L10n.fitAllKeys,
                child: TextButton(
                  onPressed: () {
                    setState(() => _fit = !_fit);
                    _followTarget();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: _fit ? palette.primary : palette.textMuted,
                    backgroundColor: _fit
                        ? palette.primaryTint
                        : Colors.transparent,
                    textStyle: const TextStyle(
                      fontFamily: 'Arial',
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                    minimumSize: const Size(0, 27),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  child: Text(L10n.fit88),
                ),
              ),
            ),
            AccessibleIconButton(
              tooltip: L10n.smallerKeys,
              onPressed: _keyWidth > 24 ? () => _zoom(-4) : null,
              icon: const Icon(Icons.remove, size: 15),
            ),
            AccessibleIconButton(
              tooltip: L10n.largerKeys,
              onPressed: _keyWidth < 48 ? () => _zoom(4) : null,
              icon: const Icon(Icons.add, size: 15),
            ),
            if (widget.onExpandedChanged != null)
              AccessibleIconButton(
                tooltip: widget.expanded
                    ? L10n.collapseKeyboard
                    : L10n.expandKeyboard,
                onPressed: () => widget.onExpandedChanged!(!widget.expanded),
                icon: Icon(
                  widget.expanded
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_up,
                  size: 18,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _key(AppPalette palette, int midi) {
    final isTarget = widget.showTargets && widget.targetNotes.contains(midi);
    final leftOnly =
        isTarget &&
        widget.leftHandTargetNotes.contains(midi) &&
        !widget.rightHandTargetNotes.contains(midi);
    final range = widget.activeMidiRange;
    final inRange = range == null || (midi >= range.$1 && midi <= range.$2);
    final cmdIcon =
        widget.midiCommandOverlayActive &&
            !isBlackKey(midi) &&
            midi != (widget.midiCommandKeyNote ?? 21)
        ? _commandIconForPitchClass(midi % 12)
        : null;
    final keyWidget = _PianoKey(
      key: ValueKey(midi),
      midi: midi,
      color: _color(palette, midi),
      active: widget.pressedNotes.contains(midi),
      wrong: widget.wrongPressedNotes.contains(midi),
      isLastWrong: widget.lastWrongMidi == midi,
      wrongShakeSeq: widget.wrongNoteSequence,
      sounding: widget.playbackNotes.contains(midi),
      target: isTarget,
      leftHandTarget: leftOnly,
      targetLabel: isTarget ? widget.targetNoteLabels[midi] : null,
      passiveLabel: widget.customKeyLabelBuilder?.call(midi),
      labelVisibility: widget.keyLabelVisibility,
      qwertyLabel: widget.qwertyEnabled ? widget.qwertyLabels[midi] : null,
      commandIcon: cmdIcon,
      onNoteDown: widget.onNoteDown,
      onNoteUp: widget.onNoteUp,
    );
    return inRange ? keyWidget : Opacity(opacity: 0.42, child: keyWidget);
  }

  static IconData? _commandIconForPitchClass(int pitchClass) =>
      switch (MidiTransportAction.fromPitchClass(pitchClass)) {
        MidiTransportAction.restart => Icons.skip_previous_rounded,
        MidiTransportAction.slower => Icons.remove_rounded,
        MidiTransportAction.faster => Icons.add_rounded,
        MidiTransportAction.toggleListen => Icons.headphones_outlined,
        MidiTransportAction.cycleHand => Icons.pan_tool_outlined,
        MidiTransportAction.toggleLoop => Icons.repeat_rounded,
        MidiTransportAction.toggleMetronome => Icons.av_timer_rounded,
        null => null,
      };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final palette = AppPalette.of(context);
      _contentWidth = _fit
          ? constraints.maxWidth
          : math.max(constraints.maxWidth, 52 * _keyWidth);
      if (widget.viewportNotifier != null) {
        final metrics = _currentMetrics(constraints.maxWidth);
        if (widget.viewportNotifier!.value != metrics) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _publishViewport();
          });
        }
      }
      final whiteWidth = _contentWidth / 52;
      if (widget.expanded) {
        _bodyHeight = math.max(0, constraints.maxHeight - 34);
      }
      final navigatorHeight = math.min(28.0, _bodyHeight);
      final height = math.max(0.0, _bodyHeight - navigatorHeight - 4);
      return Column(
        key: _rootKey,
        children: [
          _toolbar(palette, constraints.maxWidth),
          Visibility(
            visible: widget.expanded,
            maintainState: true,
            child: SizedBox(
              height: _bodyHeight,
              child: Column(
                children: [
                  const SizedBox(height: 4),
                  SizedBox(
                    height: height,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(
                              context,
                            ).copyWith(scrollbars: false),
                            child: SingleChildScrollView(
                              controller: _scroll,
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: _contentWidth,
                                height: height,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(5),
                                  child: Stack(
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          for (final midi in _whiteNotes)
                                            SizedBox(
                                              width: whiteWidth,
                                              child: _key(palette, midi),
                                            ),
                                        ],
                                      ),
                                      for (var midi = 21; midi <= 108; midi++)
                                        if (isBlackKey(midi))
                                          Positioned(
                                            left:
                                                _whiteNotes
                                                        .where(
                                                          (note) => note < midi,
                                                        )
                                                        .length *
                                                    whiteWidth -
                                                whiteWidth * .31,
                                            top: 0,
                                            width: whiteWidth * .62,
                                            height: height * .63,
                                            child: _key(palette, midi),
                                          ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (widget.midiCommandOverlayActive)
                          Positioned(
                            top: 6,
                            left: 8,
                            right: 8,
                            child: IgnorePointer(
                              child: Center(
                                child: _MidiCommandHudBanner(
                                  key: const ValueKey(
                                    'midi-command-overlay-banner',
                                  ),
                                  palette: palette,
                                  modifierNote: pianoNoteName(
                                    widget.midiCommandKeyNote ?? 21,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: navigatorHeight,
                    child: Row(
                      children: [
                        Text(
                          'A0',
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AnimatedBuilder(
                            animation: _scroll,
                            builder: (context, _) {
                              final maxOffset = math.max(
                                0.0,
                                _contentWidth - constraints.maxWidth,
                              );
                              return _KeyboardRangeNavigator(
                                viewportFraction:
                                    constraints.maxWidth / _contentWidth,
                                scrollFraction:
                                    maxOffset == 0 || !_scroll.hasClients
                                    ? 0
                                    : (_scroll.offset / maxOffset).clamp(0, 1),
                                rangeLabel: (value) => _visibleRange(
                                  constraints.maxWidth,
                                  offset: value * maxOffset,
                                ),
                                onChanged: maxOffset == 0
                                    ? null
                                    : (value) {
                                        if (_scroll.hasClients) {
                                          _scroll.jumpTo(value * maxOffset);
                                        }
                                      },
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'C8',
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _KeyboardRangeNavigator extends StatefulWidget {
  const _KeyboardRangeNavigator({
    required this.viewportFraction,
    required this.scrollFraction,
    required this.rangeLabel,
    required this.onChanged,
  });

  final double viewportFraction;
  final double scrollFraction;
  final String Function(double) rangeLabel;
  final ValueChanged<double>? onChanged;

  @override
  State<_KeyboardRangeNavigator> createState() =>
      _KeyboardRangeNavigatorState();
}

class _KeyboardRangeNavigatorState extends State<_KeyboardRangeNavigator> {
  final _focusNode = FocusNode();
  bool _focused = false;

  void _move(double value) => widget.onChanged?.call(value.clamp(0, 1));

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final enabled = widget.onChanged != null;
    return Semantics(
      label: L10n.keyboardRange,
      value: widget.rangeLabel(widget.scrollFraction),
      increasedValue: enabled && widget.scrollFraction < 1
          ? widget.rangeLabel((widget.scrollFraction + .1).clamp(0, 1))
          : null,
      decreasedValue: enabled && widget.scrollFraction > 0
          ? widget.rangeLabel((widget.scrollFraction - .1).clamp(0, 1))
          : null,
      slider: true,
      enabled: enabled,
      onIncrease: enabled && widget.scrollFraction < 1
          ? () => _move(widget.scrollFraction + .1)
          : null,
      onDecrease: enabled && widget.scrollFraction > 0
          ? () => _move(widget.scrollFraction - .1)
          : null,
      child: Focus(
        focusNode: _focusNode,
        canRequestFocus: enabled,
        onFocusChange: (value) => setState(() => _focused = value),
        onKeyEvent: (_, event) {
          if (!enabled || event is KeyUpEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
            _move(widget.scrollFraction - .05);
          } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
            _move(widget.scrollFraction + .05);
          } else if (event.logicalKey == LogicalKeyboardKey.home) {
            _move(0);
          } else if (event.logicalKey == LogicalKeyboardKey.end) {
            _move(1);
          } else {
            return KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            void navigate(Offset position) {
              final availableFraction = 1 - widget.viewportFraction;
              if (!enabled ||
                  constraints.maxWidth <= 0 ||
                  availableFraction <= 0) {
                return;
              }
              _focusNode.requestFocus();
              _move(
                (position.dx / constraints.maxWidth -
                        widget.viewportFraction / 2) /
                    availableFraction,
              );
            }

            return MouseRegion(
              cursor: enabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapDown: enabled
                    ? (event) => navigate(event.localPosition)
                    : null,
                onHorizontalDragStart: enabled
                    ? (event) => navigate(event.localPosition)
                    : null,
                onHorizontalDragUpdate: enabled
                    ? (event) => navigate(event.localPosition)
                    : null,
                child: CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: _KeyboardRangePainter(
                    palette: palette,
                    viewportFraction: widget.viewportFraction,
                    scrollFraction: widget.scrollFraction,
                    focused: _focused,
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

class _KeyboardRangePainter extends CustomPainter {
  const _KeyboardRangePainter({
    required this.palette,
    required this.viewportFraction,
    required this.scrollFraction,
    required this.focused,
  });

  final AppPalette palette;
  final double viewportFraction;
  final double scrollFraction;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    final top = (size.height - 14) / 2;
    final bottom = top + 14;
    final line = Paint()..color = palette.border;
    for (var index = 0; index <= 52; index++) {
      final x = index * size.width / 52;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), line);
    }
    final windowWidth = size.width * viewportFraction;
    final x = (size.width - windowWidth) * scrollFraction;
    final window = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, top - 2, windowWidth, 18),
      const Radius.circular(3),
    );
    canvas.drawRRect(
      window,
      Paint()..color = palette.primaryTint.withValues(alpha: .7),
    );
    canvas.drawRRect(
      window,
      Paint()
        ..color = palette.primary.withValues(alpha: focused ? 1 : .65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = focused ? 2 : 1,
    );
  }

  @override
  bool shouldRepaint(_KeyboardRangePainter oldDelegate) =>
      palette != oldDelegate.palette ||
      viewportFraction != oldDelegate.viewportFraction ||
      scrollFraction != oldDelegate.scrollFraction ||
      focused != oldDelegate.focused;
}

String pianoNoteName(int midi) => sharpNoteName(midi);

class _PianoKey extends StatefulWidget {
  const _PianoKey({
    super.key,
    required this.midi,
    required this.color,
    required this.active,
    required this.sounding,
    required this.target,
    required this.onNoteDown,
    required this.onNoteUp,
    this.wrong = false,
    this.isLastWrong = false,
    this.wrongShakeSeq = 0,
    this.leftHandTarget = false,
    this.targetLabel,
    this.passiveLabel,
    this.labelVisibility,
    this.qwertyLabel,
    this.commandIcon,
  });
  final int midi;
  final Color color;
  final bool active, sounding, target;
  final bool wrong, isLastWrong, leftHandTarget;
  final int wrongShakeSeq;
  final String? targetLabel;
  final String? passiveLabel;
  final KeyLabelVisibility? labelVisibility;
  final String? qwertyLabel;
  final IconData? commandIcon;
  final void Function(int midi, {int velocity, bool sourceIsMidi}) onNoteDown;
  final void Function(int midi, {bool sourceIsMidi}) onNoteUp;
  @override
  State<_PianoKey> createState() => _PianoKeyState();
}

class _PianoKeyState extends State<_PianoKey> {
  Timer? _release;
  bool _focused = false;
  bool _semanticHeld = false;
  bool _noteDown = false;
  final _keyboardKeys = <LogicalKeyboardKey>{};
  final _pointers = <int>{};

  void _syncNoteState() {
    final held =
        _semanticHeld || _keyboardKeys.isNotEmpty || _pointers.isNotEmpty;
    if (held == _noteDown) return;
    _noteDown = held;
    if (held) {
      widget.onNoteDown(widget.midi, velocity: 110);
    } else {
      widget.onNoteUp(widget.midi);
    }
  }

  void _tap() {
    _release?.cancel();
    _semanticHeld = true;
    _syncNoteState();
    _release = Timer(const Duration(milliseconds: 180), () {
      _semanticHeld = false;
      _syncNoteState();
    });
  }

  @override
  void dispose() {
    _release?.cancel();
    if (_noteDown) {
      final releaseNote = widget.onNoteUp;
      final midi = widget.midi;
      // The controller can still have listeners while Flutter unmounts keys.
      scheduleMicrotask(() => releaseNote(midi));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final black = isBlackKey(widget.midi);
    final highlighted = widget.active || widget.sounding || widget.target;
    final foreground = widget.active
        ? (widget.wrong
              ? (black ? const Color(0xfffff8f6) : palette.wrongForeground)
              : const Color(0xff173b24))
        : widget.sounding
        ? palette.primaryForeground
        : widget.target
        ? (black
              ? const Color(0xfffffdf7)
              : (widget.leftHandTarget
                    ? palette.leftHandForeground
                    : palette.targetForeground))
        : black
        ? const Color(0xffe9eee7)
        : const Color(0xff536256);
    final displayLabel = (widget.target && widget.targetLabel != null)
        ? widget.targetLabel!
        : (widget.passiveLabel ?? pianoNoteName(widget.midi));
    final visibility = widget.labelVisibility;
    final showNoteCaption = switch (visibility) {
      null =>
        highlighted ||
            (!black && (widget.midi % 12 == 0 || widget.midi == 21)),
      KeyLabelVisibility.all => highlighted || !black,
      KeyLabelVisibility.cOnly =>
        highlighted ||
            (!black && (widget.midi % 12 == 0 || widget.midi == 21)),
      KeyLabelVisibility.none => widget.target,
    };
    final sideBorderColor = black
        ? const Color(0xff1c2720)
        : const Color(0xffcdd3ca);
    final bottomLipColor = black
        ? const Color(0xff151d18)
        : const Color(0xffbcc3b9);
    return Semantics(
      label: pianoNoteName(widget.midi),
      sortKey: OrdinalSortKey(widget.midi.toDouble()),
      button: true,
      selected: widget.active,
      onTap: _tap,
      child: Focus(
        onFocusChange: (value) {
          setState(() => _focused = value);
          if (value) Scrollable.ensureVisible(context, alignment: .5);
          if (!value && _keyboardKeys.isNotEmpty) {
            _keyboardKeys.clear();
            _syncNoteState();
          }
        },
        onKeyEvent: (_, event) {
          if (event.logicalKey != LogicalKeyboardKey.space &&
              event.logicalKey != LogicalKeyboardKey.enter) {
            return KeyEventResult.ignored;
          }
          if (event is KeyDownEvent) {
            _keyboardKeys.add(event.logicalKey);
            _syncNoteState();
          }
          if (event is KeyUpEvent) {
            _keyboardKeys.remove(event.logicalKey);
            _syncNoteState();
          }
          return KeyEventResult.handled;
        },
        child: GestureDetector(
          // Keep the scroll gesture undecided until movement, so another
          // finger can reach a key while the first note is held.
          onTap: () {},
          excludeFromSemantics: true,
          child: Listener(
            onPointerDown: (e) {
              _pointers.add(e.pointer);
              _syncNoteState();
            },
            onPointerUp: (e) {
              _pointers.remove(e.pointer);
              _syncNoteState();
            },
            onPointerCancel: (e) {
              _pointers.remove(e.pointer);
              _syncNoteState();
            },
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: widget.color,
                border: Border.all(
                  color: _focused
                      ? (widget.sounding
                            ? palette.primaryForeground
                            : palette.primary)
                      : sideBorderColor,
                  width: _focused ? 2 : 0.7,
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(5),
                ),
                boxShadow: black
                    ? const [
                        BoxShadow(
                          color: Color(0x3D000000),
                          blurRadius: 4.0,
                          offset: Offset(0, 2.2),
                        ),
                      ]
                    : null,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!_focused)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: black ? 3.4 : 2.4,
                      child: ColoredBox(
                        color: bottomLipColor.withValues(
                          alpha: black ? 0.55 : 0.45,
                        ),
                      ),
                    ),
                  if (widget.qwertyLabel != null)
                    Positioned(
                      top: 5,
                      left: 2,
                      right: 2,
                      child: ExcludeSemantics(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.qwertyLabel!,
                            style: TextStyle(
                              fontSize: black ? 8 : 8.5,
                              fontWeight: FontWeight.w500,
                              color: foreground.withValues(
                                alpha: highlighted ? 0.85 : 0.48,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (widget.commandIcon != null)
                    Align(
                      alignment: const Alignment(0, 0.42),
                      child: ExcludeSemantics(
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: palette.primaryTint,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: palette.primary.withValues(alpha: 0.35),
                              width: 0.8,
                            ),
                          ),
                          child: Icon(
                            widget.commandIcon,
                            size: 11,
                            color: palette.primary,
                          ),
                        ),
                      ),
                    ),
                  if (showNoteCaption)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ExcludeSemantics(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (highlighted) ...[
                                Container(
                                  width: 4,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: foreground,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(height: 5),
                              ],
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  displayLabel,
                                  style: TextStyle(
                                    fontSize: black ? 9 : 10,
                                    fontWeight: widget.target
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: foreground,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MidiCommandHudBanner extends StatelessWidget {
  const _MidiCommandHudBanner({
    super.key,
    required this.palette,
    required this.modifierNote,
  });

  final AppPalette palette;
  final String modifierNote;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('C', L10n.cmdRestart),
      ('D/E', '−/+5 BPM'),
      ('F', L10n.cmdListenToggle),
      ('G', L10n.cmdHandCycle),
      ('A', L10n.cmdLoopToggle),
      ('B', L10n.cmdMetronomeToggle),
    ];
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: palette.surface.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: palette.primary.withValues(alpha: 0.4)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 12,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.piano_rounded, size: 13, color: palette.primary),
              const SizedBox(width: 6),
              Text(
                L10n.midiCommandOverlayBanner(modifierNote),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: palette.primary,
                ),
              ),
              for (final (keyName, actionText) in items) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: palette.primaryTint,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '$keyName $actionText',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: palette.text,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
