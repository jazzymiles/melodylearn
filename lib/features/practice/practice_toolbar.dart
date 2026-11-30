import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import '../../app/accessible_icon_button.dart';
import '../../models/piece.dart';
import 'practice_controller.dart';

/// Controls used during a session. Instrument setup lives in Settings.
class PracticeToolbar extends StatelessWidget {
  const PracticeToolbar({
    super.key,
    required this.controller,
    this.compactHeight = false,
  });

  final PracticeController controller;
  final bool compactHeight;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final enabled = controller.piece?.events.isNotEmpty == true;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compactHeight ? 8 : 15),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dense = constraints.maxWidth < 860;
          final modes = Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: colors.controlFill,
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ModeButton(
                  label: L10n.practice,
                  icon: Icons.pan_tool_outlined,
                  selected: controller.mode == PracticeMode.wait,
                  dense: dense,
                  onPressed: () => controller.setMode(PracticeMode.wait),
                ),
                _ModeButton(
                  label: L10n.listen,
                  icon: Icons.headphones_outlined,
                  selected: controller.mode == PracticeMode.play,
                  dense: dense,
                  onPressed: enabled
                      ? () {
                          if (controller.mode != PracticeMode.play) {
                            controller.setMode(PracticeMode.play);
                          }
                        }
                      : null,
                ),
              ],
            ),
          );
          final hands = _HandSelector(controller: controller, dense: dense);
          final accompanimentToggle =
              controller.handSelection != HandSelection.both
              ? Semantics(
                  selected: controller.accompanimentEnabled,
                  child: AccessibleIconButton(
                    key: const ValueKey('accompaniment-sound-toggle'),
                    tooltip: controller.accompanimentEnabled
                        ? L10n.accompanimentSound
                        : L10n.accompanimentMuted,
                    onPressed: () => controller.setAccompanimentEnabled(
                      !controller.accompanimentEnabled,
                    ),
                    icon: Icon(
                      controller.accompanimentEnabled
                          ? Icons.volume_up_outlined
                          : Icons.volume_off_outlined,
                      size: 18,
                      color: controller.accompanimentEnabled
                          ? colors.text
                          : colors.textMuted.withValues(alpha: 0.55),
                    ),
                  ),
                )
              : null;
          final leftControls = Wrap(
            spacing: dense ? 6 : 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              modes,
              hands,
              ?accompanimentToggle,
            ],
          );
          final metronomeActive =
              controller.metronomeEnabled || controller.countInBeat != null;
          final playback = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AccessibleIconButton(
                tooltip: L10n.backToBeginning,
                onPressed: enabled ? () => controller.seekToEvent(0) : null,
                icon: const Icon(Icons.skip_previous_outlined, size: 20),
              ),
              SizedBox(width: dense ? 6 : 10),
              SizedBox(
                width: compactHeight ? 40 : 44,
                height: compactHeight ? 40 : 44,
                child: AccessibleIconButton(
                  tooltip: controller.playbackPaused ? L10n.play : L10n.pause,
                  filled: true,
                  onPressed: enabled ? controller.togglePlayback : null,
                  icon: Icon(
                    controller.playbackPaused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    size: 23,
                  ),
                ),
              ),
              SizedBox(width: dense ? 8 : 12),
              _TempoMenu(controller: controller),
              const SizedBox(width: 2),
              Semantics(
                selected: controller.metronomeEnabled,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: metronomeActive
                        ? colors.primaryTint
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                  child: AccessibleIconButton(
                    key: const ValueKey('metronome-toggle'),
                    tooltip: L10n.metronome,
                    onPressed: () => controller.setMetronomeEnabled(
                      !controller.metronomeEnabled,
                    ),
                    icon: Icon(
                      Icons.av_timer_rounded,
                      size: 19,
                      color: metronomeActive
                          ? colors.primary
                          : colors.textMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Semantics(
                selected: controller.hasLoop,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: controller.hasLoop
                        ? colors.primaryTint
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                  child: AccessibleIconButton(
                    key: const ValueKey('loop-toggle'),
                    tooltip: controller.hasLoop ? L10n.clearLoop : L10n.loopAb,
                    onPressed: enabled ? controller.toggleLoop : null,
                    icon: Icon(
                      Icons.repeat_rounded,
                      size: 19,
                      color: controller.hasLoop
                          ? colors.primary
                          : colors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          );
          final hints = TextButton.icon(
            key: const ValueKey('practice-hints'),
            onPressed: () => controller.update(
              () => controller.showTargets = !controller.showTargets,
            ),
            icon: Icon(
              controller.showTargets
                  ? Icons.lightbulb_outline_rounded
                  : Icons.lightbulb_outlined,
              size: 18,
            ),
            label: Text(L10n.hints),
            style: TextButton.styleFrom(
              foregroundColor: controller.showTargets
                  ? colors.primary
                  : colors.textMuted,
              padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 12),
              textStyle: const TextStyle(fontFamily: 'Arial', fontSize: 12),
            ),
          );
          return SizedBox(
            width: constraints.maxWidth,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [leftControls, playback, hints],
            ),
          );
        },
      ),
    );
  }
}

class _HandSelector extends StatelessWidget {
  const _HandSelector({required this.controller, required this.dense});

  final PracticeController controller;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final items = [
      (HandSelection.both, L10n.bothHandsShort, L10n.bothHands, colors.primary),
      (HandSelection.right, L10n.rightHandShort, L10n.rightHand, colors.target),
      (HandSelection.left, L10n.leftHandShort, L10n.leftHand, colors.leftHand),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.controlFill,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (hand, shortLabel, fullTooltip, accent) in items)
            _HandButton(
              key: ValueKey('hand-${hand.name}'),
              label: shortLabel,
              tooltip: fullTooltip,
              accentColor: accent,
              selected: controller.handSelection == hand,
              dense: dense,
              onPressed: () => controller.setHandSelection(hand),
            ),
        ],
      ),
    );
  }
}

class _HandButton extends StatelessWidget {
  const _HandButton({
    super.key,
    required this.label,
    required this.tooltip,
    required this.accentColor,
    required this.selected,
    required this.dense,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final Color accentColor;
  final bool selected;
  final bool dense;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return Semantics(
      label: tooltip,
      selected: selected,
      button: true,
      child: Tooltip(
        message: tooltip,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? colors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.inner),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: colors.text.withValues(alpha: .06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              foregroundColor: selected ? accentColor : colors.textMuted,
              padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: TextStyle(
                fontFamily: 'Arial',
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
    this.dense = false,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final bool dense;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return Semantics(
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? colors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.inner),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: colors.text.withValues(alpha: .06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: TextButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 15),
          label: Text(label),
          style: TextButton.styleFrom(
            foregroundColor: colors.text,
            padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 11),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: const TextStyle(fontFamily: 'Arial', fontSize: 12),
          ),
        ),
      ),
    );
  }
}

class _TempoMenu extends StatelessWidget {
  const _TempoMenu({required this.controller});
  final PracticeController controller;

  static String _tempoText(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.surface),
          ),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: 288,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final original = (controller.piece?.tempo ?? 72).toDouble();
                final minimum = math.min(
                  math.min(32.0, original * .5),
                  controller.tempo,
                );
                final maximum = math.max(
                  math.max(180.0, original),
                  controller.tempo,
                );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(L10n.tempo),
                        Text(
                          '${(controller.tempo / original * 100).round()}%',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Slider(
                      key: const ValueKey('tempo-slider'),
                      value: controller.tempo.clamp(minimum, maximum),
                      min: minimum,
                      max: maximum,
                      divisions: math.max(1, (maximum - minimum).round()),
                      label: '${_tempoText(controller.tempo)} BPM',
                      semanticFormatterCallback: (value) =>
                          '${_tempoText(value)} BPM',
                      onChanged: (value) =>
                          controller.update(() => controller.tempo = value),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final factor in [.5, .75, 1.0])
                          Expanded(
                            child: TextButton(
                              onPressed: () => controller.update(
                                () => controller.tempo = original * factor,
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: colors.primary,
                                backgroundColor:
                                    (controller.tempo - original * factor)
                                            .abs() <
                                        .1
                                    ? colors.primaryTint
                                    : null,
                              ),
                              child: Text('${(factor * 100).round()}%'),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Divider(height: 1, color: colors.border),
                    const SizedBox(height: 10),
                    _CompactMenuSwitch(
                      switchKey: const ValueKey('tempo-metronome-switch'),
                      label: L10n.metronome,
                      value: controller.metronomeEnabled,
                      onChanged: controller.setMetronomeEnabled,
                    ),
                    const SizedBox(height: 6),
                    _CompactMenuSwitch(
                      switchKey: const ValueKey('tempo-count-in-switch'),
                      label: L10n.countIn,
                      value: controller.countInEnabled,
                      onChanged: controller.setCountInEnabled,
                    ),
                    const SizedBox(height: 6),
                    _CompactMenuSwitch(
                      switchKey: const ValueKey('tempo-flow-switch'),
                      label: L10n.flowPractice,
                      value: controller.flowModeEnabled,
                      onChanged: controller.setFlowModeEnabled,
                    ),
                    if (controller.hasLoop) ...[
                      const SizedBox(height: 6),
                      _CompactMenuSwitch(
                        switchKey: const ValueKey('tempo-ladder-switch'),
                        label: L10n.tempoLadder,
                        value: controller.tempoLadderEnabled,
                        onChanged: controller.setTempoLadderEnabled,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => TextButton(
        key: const ValueKey('tempo-menu'),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        style: TextButton.styleFrom(
          foregroundColor: colors.text,
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _tempoText(controller.tempo),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
            ),
            const SizedBox(width: 5),
            Text(
              'BPM',
              style: TextStyle(fontSize: 10, color: colors.textMuted),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
          ],
        ),
      ),
    );
  }
}

class _CompactMenuSwitch extends StatelessWidget {
  const _CompactMenuSwitch({
    required this.switchKey,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final Key switchKey;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 28,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Switch(
              key: switchKey,
              value: value,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
