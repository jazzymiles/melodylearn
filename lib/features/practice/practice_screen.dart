import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import '../../app/accessible_icon_button.dart';
import '../../app/studio_preferences.dart';
import '../../models/music_helpers.dart';
import '../../models/piece.dart';
import '../piano/piano_keyboard.dart';
import '../piano/qwerty_keymap.dart';
import '../score/score_view.dart';
import '../settings/settings_dialog.dart';
import '../trainer/sight_reading_models.dart';
import '../trainer/sight_reading_settings_dialog.dart';
import '../trainer/sight_reading_view.dart';
import 'practice_controller.dart';
import 'practice_toolbar.dart';
import 'score_picker_dialog.dart';

class MelodyLearnHome extends StatefulWidget {
  const MelodyLearnHome({super.key, this.controller});
  final PracticeController? controller;

  @override
  State<MelodyLearnHome> createState() => _MelodyLearnHomeState();
}

class _MelodyLearnHomeState extends State<MelodyLearnHome> {
  static const _menuChannel = MethodChannel('melodylearn/menu');
  late final PracticeController controller;
  final Map<PhysicalKeyboardKey, int> _heldQwertyNotes = {};
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    controller = widget.controller ?? (PracticeController()..initialize());
    _menuChannel.setMethodCallHandler(_handleNativeMenuCall);
  }

  @override
  void dispose() {
    _menuChannel.setMethodCallHandler(null);
    _heldQwertyNotes.clear();
    if (widget.controller == null) controller.dispose();
    super.dispose();
  }

  void _releaseAllQwertyKeys() {
    _heldQwertyNotes.clear();
    controller.releaseAllComputerKeys();
  }

  KeyEventResult _handleQwertyKeyEvent(FocusNode _, KeyEvent event) {
    final calibratingInDialog =
        _dialogOpen &&
        controller.workspace == StudioWorkspace.trainer &&
        controller.trainer.calibrationStep != TrainerCalibrationStep.idle;
    if (!controller.qwertyEnabled || (_dialogOpen && !calibratingInDialog)) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final octaveDelta = qwertyOctaveDeltaForKeyEvent(event);
    if (octaveDelta != null) {
      if (event is KeyDownEvent) {
        _heldQwertyNotes.clear();
        controller.shiftQwertyOctave(octaveDelta);
      }
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) {
      final heldMidi =
          _heldQwertyNotes.remove(event.physicalKey) ??
          qwertyMidiForKeyEvent(event, controller.qwertyOctave);
      if (heldMidi != null) {
        controller.releaseComputerKey(heldMidi);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final midi = qwertyMidiForKeyEvent(event, controller.qwertyOctave);
    if (midi == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      _heldQwertyNotes[event.physicalKey] = midi;
      controller.pressComputerKey(midi);
    }
    return KeyEventResult.handled;
  }

  Future<void> _handleNativeMenuCall(MethodCall call) async {
    if (!mounted) return;
    switch (call.method) {
      case 'openSettings':
        unawaited(_settings());
      case 'openScore':
        unawaited(_openScore());
      case 'openFile':
        final path = call.arguments;
        if (path is String && path.isNotEmpty) {
          unawaited(controller.openDroppedFile(path));
        }
    }
  }

  Future<void> _openScore() async {
    if (_dialogOpen || !mounted) return;
    _releaseAllQwertyKeys();
    final beforePiece = controller.piece;
    _dialogOpen = true;
    try {
      await showScorePicker(context, controller);
    } finally {
      _dialogOpen = false;
    }
    if (mounted &&
        controller.workspace == StudioWorkspace.trainer &&
        controller.piece != null &&
        controller.piece != beforePiece) {
      controller.setWorkspace(StudioWorkspace.scores);
    }
  }

  Future<void> _openTrainerSettings() async {
    if (_dialogOpen || !mounted) return;
    _releaseAllQwertyKeys();
    _dialogOpen = true;
    try {
      await showSightReadingSettings(context, trainer: controller.trainer);
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _settings([
    StudioSettingsSection section = StudioSettingsSection.sound,
  ]) async {
    if (_dialogOpen || !mounted) return;
    _releaseAllQwertyKeys();
    _dialogOpen = true;
    try {
      await showStudioSettings(context, controller: controller, section: section);
    } finally {
      _dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = StudioScope.of(context);
    final colors = AppPalette.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(
          LogicalKeyboardKey.space,
          includeRepeats: false,
        ): () {
          if (controller.workspace == StudioWorkspace.trainer) {
            controller.trainer.nextNote();
          } else {
            controller.togglePlayback();
          }
        },
        const SingleActivator(
          LogicalKeyboardKey.digit1,
          meta: true,
          includeRepeats: false,
        ): () => controller.setWorkspace(StudioWorkspace.scores),
        const SingleActivator(
          LogicalKeyboardKey.digit2,
          meta: true,
          includeRepeats: false,
        ): () => controller.setWorkspace(StudioWorkspace.trainer),
        const SingleActivator(
          LogicalKeyboardKey.keyO,
          meta: true,
          includeRepeats: false,
        ): _openScore,
        const SingleActivator(
          LogicalKeyboardKey.comma,
          meta: true,
          includeRepeats: false,
        ): _settings,
        const SingleActivator(
          LogicalKeyboardKey.keyF,
          meta: true,
          shift: true,
          includeRepeats: false,
        ): () =>
            preferences.setFocusMode(!preferences.focusMode),
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleQwertyKeyEvent,
        onFocusChange: (focused) {
          if (!focused) _releaseAllQwertyKeys();
        },
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final piece = controller.piece;
            final inTrainer = controller.workspace == StudioWorkspace.trainer;
            final trainer = controller.trainer;
            final trainerLabelVis = switch (trainer.keyLabelMode) {
              TrainerKeyLabelMode.all => KeyLabelVisibility.all,
              TrainerKeyLabelMode.cOnly => KeyLabelVisibility.cOnly,
              TrainerKeyLabelMode.none => KeyLabelVisibility.none,
            };
            return Scaffold(
              backgroundColor: colors.background,
              body: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxHeight < 700;
                    final narrow = constraints.maxWidth < 860;
                    final inset = narrow ? 22.0 : 38.0;
                    return Column(
                      children: [
                        if (!preferences.focusMode)
                          _StudioChrome(
                            title: piece?.title,
                            workspace: controller.workspace,
                            onWorkspaceChanged: controller.setWorkspace,
                            compact: compact,
                            onOpen: _openScore,
                            onSettings: _settings,
                            onFocus: () => preferences.setFocusMode(true),
                          ),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              inset,
                              compact ? 10 : 24,
                              inset,
                              0,
                            ),
                            child: inTrainer
                                ? SightReadingStudioView(
                                    trainer: trainer,
                                    compact: compact,
                                    focus: preferences.focusMode,
                                    onOpenTrainerSettings: _openTrainerSettings,
                                    onOpenAppSettings: _settings,
                                    onExitFocus: () =>
                                        preferences.setFocusMode(false),
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _PieceHeading(
                                        controller: controller,
                                        compact: compact,
                                        focus: preferences.focusMode,
                                        onExitFocus: () =>
                                            preferences.setFocusMode(false),
                                        onOpen: _openScore,
                                        onSettings: _settings,
                                      ),
                                      if (controller.pieceLoading)
                                        const LinearProgressIndicator(
                                          minHeight: 2,
                                        ),
                                      if (controller.documentError != null)
                                        _DocumentError(
                                          message: controller.documentError!,
                                          onDismiss: () => controller.update(
                                            () => controller.documentError =
                                                null,
                                          ),
                                          onOpen: _openScore,
                                        ),
                                      Expanded(
                                        child: piece == null
                                            ? _EmptyScore(onOpen: _openScore)
                                            : Stack(
                                                children: [
                                                  Positioned.fill(
                                                    child: MusicNotationScoreView(
                                                      piece: piece,
                                                      currentIndex:
                                                          controller.eventIndex,
                                                      playbackNotes: controller
                                                          .playbackKeys,
                                                      showTargets: controller
                                                          .showTargets,
                                                      visibleMeasureCount:
                                                          controller
                                                              .visibleMeasureCount,
                                                      handSelection: controller
                                                          .handSelection,
                                                      loopStartMeasure:
                                                          controller
                                                              .loopStartMeasure,
                                                      loopEndMeasure: controller
                                                          .loopEndMeasure,
                                                      onSeekToEvent:
                                                          controller.seekToEvent,
                                                      showHeader: false,
                                                    ),
                                                  ),
                                                  if (controller.completed)
                                                    Positioned(
                                                      left: 12,
                                                      right: 12,
                                                      bottom: 10,
                                                      child:
                                                          _CompletionSummaryCard(
                                                            key: const ValueKey(
                                                              'completion-card',
                                                            ),
                                                            controller:
                                                                controller,
                                                            compact: compact,
                                                          ),
                                                    ),
                                                ],
                                              ),
                                      ),
                                      _PositionStrip(
                                        controller: controller,
                                        compact: compact,
                                      ),
                                      Divider(height: 1, color: colors.border),
                                      PracticeToolbar(
                                        controller: controller,
                                        compactHeight: compact,
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: colors.controlFill,
                            border: Border(
                              top: BorderSide(color: colors.border),
                            ),
                          ),
                          padding: EdgeInsets.fromLTRB(
                            narrow ? 14 : 22,
                            compact ? 8 : 12,
                            narrow ? 14 : 22,
                            0,
                          ),
                          child: SizedBox(
                            height: preferences.keyboardVisible
                                ? (compact ? 150 : 190)
                                : 40,
                            child: PianoKeyboard(
                              pressedNotes: controller.pressedKeys,
                              playbackNotes: inTrainer
                                  ? const {}
                                  : controller.playbackKeys,
                              targetNotes: inTrainer
                                  ? trainer.highlightedTargetNotes
                                  : controller.currentTargetNotes,
                              leftHandTargetNotes: inTrainer
                                  ? trainer.leftHandTargetNotes
                                  : controller.currentLeftHandTargetNotes,
                              rightHandTargetNotes: inTrainer
                                  ? trainer.rightHandTargetNotes
                                  : controller.currentRightHandTargetNotes,
                              targetNoteLabels: inTrainer
                                  ? trainer.targetNoteLabels
                                  : controller.currentTargetNoteLabels,
                              wrongPressedNotes: controller.wrongPressedKeys,
                              lastWrongMidi: controller.lastWrongNote,
                              wrongNoteSequence: controller.wrongNoteSequence,
                              focusMidi: inTrainer
                                  ? trainer.currentNote?.pitch.midiNumber
                                  : null,
                              keyLabelVisibility: inTrainer
                                  ? trainerLabelVis
                                  : null,
                              customKeyLabelBuilder: inTrainer
                                  ? trainer.keyLabelForMidi
                                  : null,
                              activeMidiRange: inTrainer
                                  ? trainer.activeCalibratedRange
                                  : null,
                              showTargets: inTrainer
                                  ? trainer.revealTarget
                                  : controller.showTargets,
                              onToggleTargets: inTrainer
                                  ? trainer.toggleReveal
                                  : () => controller.update(
                                      () => controller.showTargets =
                                          !controller.showTargets,
                                    ),
                              onNoteDown: controller.pressNote,
                              onNoteUp: controller.releaseNote,
                              qwertyLabels: qwertyLabelsForOctave(
                                controller.qwertyOctave,
                              ),
                              qwertyEnabled: controller.qwertyEnabled,
                              qwertyOctave: controller.qwertyOctave,
                              onToggleQwerty: () => controller.setQwertyEnabled(
                                !controller.qwertyEnabled,
                              ),
                              showHintsControl: false,
                              expanded: preferences.keyboardVisible,
                              onExpandedChanged: preferences.setKeyboardVisible,
                              leading: _PracticeCue(controller: controller),
                            ),
                          ),
                        ),
                        _StudioStatus(
                          controller: controller,
                          onSound: () => _settings(StudioSettingsSection.sound),
                          onMidi: () => _settings(StudioSettingsSection.midi),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StudioChrome extends StatelessWidget {
  const _StudioChrome({
    required this.title,
    required this.workspace,
    required this.onWorkspaceChanged,
    required this.compact,
    required this.onOpen,
    required this.onSettings,
    required this.onFocus,
  });
  final String? title;
  final StudioWorkspace workspace;
  final ValueChanged<StudioWorkspace> onWorkspaceChanged;
  final bool compact;
  final VoidCallback onOpen, onSettings, onFocus;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    return Container(
      height: compact ? 49 : 59,
      padding: EdgeInsets.symmetric(horizontal: screenWidth < 700 ? 14 : 22),
      decoration: BoxDecoration(
        color: colors.controlFill,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.graphic_eq, size: 22, color: colors.primary),
          if (screenWidth >= 560) ...[
            const SizedBox(width: 8),
            const Text(
              'MelodyLearn',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ],
          const SizedBox(width: 14),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: colors.background,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: colors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _WorkspaceTabButton(
                            tabKey: const ValueKey('workspace-scores'),
                            icon: Icons.library_music_outlined,
                            label: L10n.scoresWorkspace,
                            selected: workspace == StudioWorkspace.scores,
                            onTap: () =>
                                onWorkspaceChanged(StudioWorkspace.scores),
                          ),
                          const SizedBox(width: 2),
                          _WorkspaceTabButton(
                            tabKey: const ValueKey('workspace-trainer'),
                            icon: Icons.music_note_outlined,
                            label: L10n.sightReadingWorkspace,
                            selected: workspace == StudioWorkspace.trainer,
                            onTap: () =>
                                onWorkspaceChanged(StudioWorkspace.trainer),
                          ),
                        ],
                      ),
                    ),
                    if (workspace == StudioWorkspace.scores &&
                        title != null &&
                        screenWidth > 940) ...[
                      const SizedBox(width: 12),
                      TextButton(
                        onPressed: onOpen,
                        style: TextButton.styleFrom(
                          foregroundColor: colors.textMuted,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: Text(
                                title!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 7),
                            const Icon(Icons.keyboard_arrow_down, size: 17),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          AccessibleIconButton(
            tooltip: L10n.openScore,
            onPressed: onOpen,
            icon: const Icon(Icons.folder_open_outlined, size: 19),
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            key: const ValueKey('enter-focus'),
            onPressed: onFocus,
            icon: const Icon(Icons.fullscreen, size: 21),
            label: Text(L10n.focus),
            style: TextButton.styleFrom(
              foregroundColor: colors.textMuted,
              textStyle: const TextStyle(fontFamily: 'Arial', fontSize: 12),
            ),
          ),
          const SizedBox(width: 4),
          AccessibleIconButton(
            tooltip: L10n.settings,
            onPressed: onSettings,
            icon: const Icon(Icons.tune, size: 19),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceTabButton extends StatelessWidget {
  const _WorkspaceTabButton({
    required this.tabKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key tabKey;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(6.5),
        child: InkWell(
          key: tabKey,
          borderRadius: BorderRadius.circular(6.5),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14.5,
                  color: selected ? colors.primary : colors.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? colors.text : colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PieceHeading extends StatelessWidget {
  const _PieceHeading({
    required this.controller,
    required this.compact,
    required this.focus,
    required this.onExitFocus,
    required this.onOpen,
    required this.onSettings,
  });
  final PracticeController controller;
  final bool compact, focus;
  final VoidCallback onExitFocus, onOpen, onSettings;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final piece = controller.piece;
    final hasLoop = controller.hasLoop && piece != null;
    final loopText = hasLoop
        ? (controller.loopStartMeasure == controller.loopEndMeasure
              ? L10n.loopSingleMeasure(controller.loopStartMeasure! + 1)
              : L10n.loopRange(
                  controller.loopStartMeasure! + 1,
                  controller.loopEndMeasure! + 1,
                ))
        : null;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 6 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!focus && piece?.composer?.isNotEmpty == true) ...[
                  Text(
                    piece!.composer!.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.6,
                      color: colors.textMuted,
                    ),
                  ),
                  SizedBox(height: compact ? 3 : 6),
                ],
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      piece?.title ?? L10n.timeForMusic,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: focus ? 24 : (compact ? 26 : 34),
                        letterSpacing: -.8,
                        height: 1.18,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    if (!focus && piece != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primaryTint,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${keyName(piece.fifths)} · ${piece.timeSignature}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: colors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (loopText != null)
            Padding(
              padding: const EdgeInsets.only(top: 3, right: 4),
              child: Tooltip(
                message: L10n.clearLoop,
                child: InkWell(
                  key: const ValueKey('active-loop-pill'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: controller.clearLoop,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryTint,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.repeat_rounded,
                          size: 13,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 5),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            loopText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.close_rounded,
                          size: 13,
                          color: colors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (piece != null) _MeasureMenu(controller: controller),
          if (focus) ...[
            AccessibleIconButton(
              tooltip: L10n.openScore,
              onPressed: onOpen,
              icon: const Icon(Icons.folder_open_outlined, size: 18),
            ),
            AccessibleIconButton(
              tooltip: L10n.settings,
              onPressed: onSettings,
              icon: const Icon(Icons.tune, size: 18),
            ),
            AccessibleIconButton(
              tooltip: L10n.exitFocus,
              onPressed: onExitFocus,
              icon: const Icon(Icons.fullscreen_exit, size: 22),
            ),
          ],
        ],
      ),
    );
  }
}

class _MeasureMenu extends StatelessWidget {
  const _MeasureMenu({required this.controller});
  final PracticeController controller;

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: L10n.visibleMeasures,
    initialValue: controller.visibleMeasureCount,
    onSelected: (value) {
      if (value == -1) {
        controller.changeVisibleMeasures(1);
      } else {
        controller.update(() => controller.visibleMeasureCount = value);
      }
    },
    itemBuilder: (context) => [
      for (final count in {
        1,
        2,
        3,
        4,
        6,
        8,
        12,
        controller.visibleMeasureCount,
      }.toList()..sort())
        PopupMenuItem(value: count, child: Text(L10n.measuresCount(count))),
      PopupMenuItem(value: -1, child: Text(L10n.oneMoreMeasure)),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            L10n.measuresCount(controller.visibleMeasureCount),
            style: TextStyle(
              fontSize: 12,
              color: AppPalette.of(context).textMuted,
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            Icons.keyboard_arrow_down,
            size: 17,
            color: AppPalette.of(context).textMuted,
          ),
        ],
      ),
    ),
  );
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
              borderRadius: BorderRadius.circular(6),
              onTap: controller.drillHardestMeasures,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.targetTint,
                  borderRadius: BorderRadius.circular(6),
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

class _MeasureHeatmapBar extends StatelessWidget {
  const _MeasureHeatmapBar({super.key, required this.controller});
  final PracticeController controller;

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
            void seekAt(Offset local) {
              if (!enabled || constraints.maxWidth <= 0) return;
              final fraction = (local.dx / constraints.maxWidth).clamp(
                0.0,
                0.9999,
              );
              final targetMeasure = (fraction * totalMeasures).floor().clamp(
                0,
                totalMeasures - 1,
              );
              controller.seekToMeasure(targetMeasure);
            }

            return MouseRegion(
              cursor: enabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapDown: enabled ? (d) => seekAt(d.localPosition) : null,
                onHorizontalDragStart: enabled
                    ? (d) => seekAt(d.localPosition)
                    : null,
                onHorizontalDragUpdate: enabled
                    ? (d) => seekAt(d.localPosition)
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
          const Radius.circular(99),
        ),
        Paint()..color = palette.border,
      );
      return;
    }

    final buckets = math.min(totalMeasures, 48);
    final gap = buckets > 28 ? 2.0 : 3.0;
    final totalGap = gap * math.max(0, buckets - 1);
    final segWidth = math.max(2.0, (size.width - totalGap) / buckets);

    for (var b = 0; b < buckets; b++) {
      final startM = (b * totalMeasures) ~/ buckets;
      final endM = math.max(startM, ((b + 1) * totalMeasures) ~/ buckets - 1);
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

      final x = b * (segWidth + gap);
      final segHeight = isCurrent ? 9.5 : 6.0;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, cy - segHeight / 2, segWidth, segHeight),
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
          Offset(x + segWidth, cy + 7.5),
          Paint()
            ..color = palette.primary
            ..strokeWidth = 2.0
            ..strokeCap = StrokeCap.round,
        );
      }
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

class _CompletionSummaryCard extends StatelessWidget {
  const _CompletionSummaryCard({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final PracticeController controller;
  final bool compact;

  String _handName(HandSelection hand) => switch (hand) {
    HandSelection.both => L10n.bothHands,
    HandSelection.right => L10n.rightHand,
    HandSelection.left => L10n.leftHand,
  };

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final piece = controller.piece;
    if (piece == null) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accuracy = controller.accuracyPercent;
    final hardest = controller.hardestMeasureRange;
    final currentBpm = controller.tempo.round();
    final nextBpm = math
        .max(currentBpm + 1, (controller.tempo * 1.10).round())
        .clamp(20, 300);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 18,
        vertical: compact ? 10 : 13,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.primary.withValues(alpha: 0.32)),
        boxShadow: isDark
            ? const [
                BoxShadow(
                  color: Color(0x52000000),
                  blurRadius: 20,
                  offset: Offset(0, 6),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x18263E30),
                  blurRadius: 20,
                  offset: Offset(0, 6),
                ),
              ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: compact ? 38 : 46,
                height: compact ? 38 : 46,
                child: CustomPaint(
                  painter: _AccuracyRingPainter(
                    fraction: accuracy / 100.0,
                    trackColor: colors.primaryTint,
                    arcColor: accuracy >= 85 ? colors.primary : colors.target,
                  ),
                  child: Center(
                    child: Text(
                      '$accuracy%',
                      style: TextStyle(
                        fontSize: compact ? 10 : 11,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      L10n.pieceCompleted.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w600,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${piece.title} · ${_handName(controller.handSelection)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: compact ? 14.5 : 16.5,
                        color: colors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      L10n.completionSummary(
                        currentBpm,
                        controller.cleanMeasureCount,
                        piece.scoreMeasures.length,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (hardest != null)
                OutlinedButton.icon(
                  key: const ValueKey('completion-drill-button'),
                  onPressed: controller.drillHardestMeasures,
                  icon: const Icon(Icons.gps_fixed_rounded, size: 15),
                  label: Text(L10n.drillMeasure(hardest.$1 + 1)),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.controlFill,
                    minimumSize: Size(0, compact ? 32 : 36),
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                )
              else
                OutlinedButton.icon(
                  key: const ValueKey('completion-replay-button'),
                  onPressed: controller.replayPiece,
                  icon: const Icon(Icons.replay_rounded, size: 15),
                  label: Text(L10n.playAgain),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.controlFill,
                    minimumSize: Size(0, compact ? 32 : 36),
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              FilledButton.icon(
                key: const ValueKey('completion-step-up-button'),
                onPressed: controller.stepUpTempoAndRestart,
                icon: const Icon(Icons.bolt_rounded, size: 16),
                label: Text(L10n.playFasterBpm(nextBpm)),
                style: FilledButton.styleFrom(
                  minimumSize: Size(0, compact ? 32 : 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccuracyRingPainter extends CustomPainter {
  const _AccuracyRingPainter({
    required this.fraction,
    required this.trackColor,
    required this.arcColor,
  });

  final double fraction;
  final Color trackColor;
  final Color arcColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 5) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4;
    canvas.drawCircle(center, radius, trackPaint);

    final sweep = 2 * math.pi * fraction.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    final arcPaint = Paint()
      ..color = arcColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _AccuracyRingPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.arcColor != arcColor;
}

class _PracticeCue extends StatelessWidget {
  const _PracticeCue({required this.controller});
  final PracticeController controller;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    if (controller.workspace == StudioWorkspace.trainer) {
      final trainer = controller.trainer;
      final dotColor = trainer.lastAttemptCorrect == true
          ? colors.primary
          : trainer.lastAttemptCorrect == false
          ? colors.wrong
          : (trainer.activeClef.isLowerRegister
                ? colors.leftHand
                : colors.target);
      final cueText = trainer.revealTarget && trainer.currentNote != null
          ? '${L10n.playNotes} ${trainer.currentNote!.pitch.displayName(trainer.settings.notation)}'
          : trainer.feedbackText;
      return Semantics(
        liveRegion: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 6,
              width: 6,
              decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                cueText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: colors.text),
              ),
            ),
          ],
        ),
      );
    }
    final wrongBadge =
        controller.lastWrongNote != null &&
            controller.mode == PracticeMode.wait &&
            !controller.completed
        ? Container(
            key: const ValueKey('wrong-note-pill'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: colors.wrongTint,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              L10n.missedNote(pianoNoteName(controller.lastWrongNote!)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.wrongForeground,
              ),
            ),
          )
        : null;

    final details = controller.currentTargetNoteDetails;
    final lhDetails = details.where((n) => n.staff != 1).toList();
    final rhDetails = details.where((n) => n.staff == 1).toList();
    final showSplitHands =
        controller.countInBeat == null &&
        !controller.completed &&
        controller.currentEvent != null &&
        controller.mode == PracticeMode.wait &&
        controller.hasNotesForSelectedHand &&
        controller.showTargets &&
        lhDetails.isNotEmpty &&
        rhDetails.isNotEmpty;

    if (showSplitHands) {
      final lhNames = lhDetails.map(writtenNoteName).toSet().join(' · ');
      final rhNames = rhDetails.map(writtenNoteName).toSet().join(' · ');
      return Semantics(
        liveRegion: true,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _HandCuePill(
                key: const ValueKey('cue-lh-pill'),
                dotColor: colors.leftHand,
                backgroundColor: colors.leftHandTint,
                foregroundColor: colors.leftHandForeground,
                label: '${L10n.leftHandShort}: $lhNames',
              ),
              const SizedBox(width: 6),
              _HandCuePill(
                key: const ValueKey('cue-rh-pill'),
                dotColor: colors.target,
                backgroundColor: colors.targetTint,
                foregroundColor: colors.targetForeground,
                label: '${L10n.rightHandShort}: $rhNames',
              ),
              if (wrongBadge != null) ...[
                const SizedBox(width: 8),
                wrongBadge,
              ],
            ],
          ),
        ),
      );
    }

    final String label;
    Color dotColor = colors.target;
    if (controller.countInBeat != null) {
      label = L10n.countInBeat(
        controller.countInBeat!,
        controller.countInTotalBeats,
      );
      dotColor = colors.primary;
    } else if (controller.completed) {
      label = L10n.pieceCompleted;
      dotColor = colors.primary;
    } else if (controller.currentEvent == null) {
      label = L10n.keyboardReady;
    } else if (controller.mode == PracticeMode.wait &&
        !controller.hasNotesForSelectedHand) {
      label = L10n.noNotesForHand;
    } else if (controller.mode == PracticeMode.play) {
      label = controller.playbackPaused ? L10n.paused : L10n.listening;
      dotColor = colors.primary;
    } else if (!controller.showTargets) {
      label = L10n.playAtYourOwnPace;
    } else {
      dotColor = lhDetails.isNotEmpty ? colors.leftHand : colors.target;
      label =
          '${L10n.playNotes} '
          '${details.map(writtenNoteName).toSet().join(' · ')}';
    }
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 6,
            width: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: colors.text),
            ),
          ),
          if (wrongBadge != null) ...[
            const SizedBox(width: 8),
            Flexible(child: wrongBadge),
          ],
        ],
      ),
    );
  }
}

class _HandCuePill extends StatelessWidget {
  const _HandCuePill({
    super.key,
    required this.dotColor,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.label,
  });

  final Color dotColor;
  final Color backgroundColor;
  final Color foregroundColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: foregroundColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _StudioStatus extends StatelessWidget {
  const _StudioStatus({
    required this.controller,
    required this.onSound,
    required this.onMidi,
  });
  final PracticeController controller;
  final VoidCallback onSound, onMidi;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final soundError = controller.soundfont.errorMessage;
    final soundLabel = soundError != null
        ? L10n.soundError
        : controller.soundfontEnabled
        ? (controller.soundfontReady ? L10n.soundOn : L10n.loadingSound)
        : L10n.soundOff;
    return Container(
      height: 31,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: colors.controlFill,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Flexible(
            child: _StatusButton(
              label: controller.connectedDevice?.name ?? L10n.onScreenKeyboard,
              tooltip: controller.midiError ?? L10n.midiSettings,
              icon: controller.midiError == null
                  ? Icons.piano_outlined
                  : Icons.error_outline,
              onPressed: onMidi,
            ),
          ),
          const SizedBox(width: 14),
          _StatusButton(
            label: soundLabel,
            tooltip: soundError ?? L10n.soundSettings,
            icon: soundError != null
                ? Icons.error_outline
                : controller.soundfontEnabled
                ? Icons.volume_up_outlined
                : Icons.volume_off_outlined,
            onPressed: onSound,
          ),
          if (MediaQuery.sizeOf(context).width > 780) ...[
            const Spacer(),
            Text(
              L10n.spaceShortcut,
              style: TextStyle(fontSize: 10, color: colors.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusButton extends StatelessWidget {
  const _StatusButton({
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String label, tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 14),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: TextButton.styleFrom(
        foregroundColor: AppPalette.of(context).textMuted,
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, 28),
        textStyle: const TextStyle(fontFamily: 'Arial', fontSize: 10),
      ),
    ),
  );
}

class _EmptyScore extends StatelessWidget {
  const _EmptyScore({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.queue_music_outlined, size: 34, color: colors.textMuted),
            const SizedBox(height: 14),
            Text(L10n.openScoreToStart),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.folder_open_outlined, size: 18),
              label: Text(L10n.openScore),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentError extends StatelessWidget {
  const _DocumentError({
    required this.message,
    required this.onDismiss,
    required this.onOpen,
  });
  final String message;
  final VoidCallback onDismiss, onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        const Icon(Icons.error_outline, size: 17),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Tooltip(
              message: message,
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ),
        TextButton(onPressed: onOpen, child: Text(L10n.open)),
        AccessibleIconButton(
          tooltip: L10n.dismissMessage,
          onPressed: onDismiss,
          icon: const Icon(Icons.close, size: 16),
        ),
      ],
    ),
  );
}
