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
import '../piano/piano_roll_view.dart';
import '../piano/qwerty_keymap.dart';
import '../score/score_view.dart';
import '../settings/settings_dialog.dart';
import '../trainer/sight_reading_models.dart';
import '../trainer/sight_reading_settings_dialog.dart';
import '../trainer/sight_reading_view.dart';
import 'practice_controller.dart';
import 'practice_toolbar.dart';
import 'score_picker_dialog.dart';

part 'practice_header_chrome.dart';
part 'measure_heatmap_bar.dart';
part 'practice_status_widgets.dart';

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
  final ValueNotifier<PianoViewportMetrics> _pianoViewport = ValueNotifier(
    const PianoViewportMetrics(),
  );
  final ScrollController _pianoScrollController = ScrollController();
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    controller = widget.controller ?? (PracticeController()..initialize());
    _menuChannel.setMethodCallHandler(_handleNativeMenuCall);
    _menuChannel
        .invokeMethod<String>('consumePendingOpenFile')
        .then((path) {
          if (mounted && path != null && path.isNotEmpty) {
            unawaited(controller.openDroppedFile(path));
          }
        })
        .catchError((_) {});
  }

  @override
  void dispose() {
    _menuChannel.setMethodCallHandler(null);
    _heldQwertyNotes.clear();
    _pianoScrollController.dispose();
    _pianoViewport.dispose();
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
      await showStudioSettings(
        context,
        controller: controller,
        section: section,
      );
    } finally {
      _dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = StudioScope.of(context);
    if (controller.storage != null) {
      controller.attachPreferences(preferences);
    }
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
        ): () => preferences.setFocusMode(!preferences.focusMode),
        const SingleActivator(
          LogicalKeyboardKey.keyR,
          meta: true,
          includeRepeats: false,
        ): preferences.togglePianoRoll,
        const SingleActivator(
          LogicalKeyboardKey.keyL,
          meta: true,
          includeRepeats: false,
        ): preferences.toggleTwoLineScore,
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
            final isRealtimeRoll =
                (controller.mode == PracticeMode.play &&
                    !controller.playbackPaused &&
                    controller.countInBeat == null) ||
                (controller.isFlowActive && controller.countInBeat == null);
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
                    final maxBars = MusicNotationScoreView.maxMeasuresForWidth(
                      constraints.maxWidth - inset * 2,
                    );
                    if (!inTrainer &&
                        controller.visibleMeasureCount > maxBars) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted &&
                            controller.visibleMeasureCount > maxBars) {
                          controller.clampVisibleMeasures(maxBars);
                        }
                      });
                    }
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
                                    onOpenScore: _openScore,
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
                                        maxMeasures: maxBars,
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
                                                    child: preferences
                                                            .scoreVisible
                                                        ? MusicNotationScoreView(
                                                            piece: piece,
                                                            currentIndex:
                                                                controller
                                                                    .eventIndex,
                                                            playbackNotes:
                                                                controller
                                                                    .playbackKeys,
                                                            showTargets:
                                                                controller
                                                                    .showTargets,
                                                            visibleMeasureCount:
                                                                math.min(
                                                                  controller
                                                                      .visibleMeasureCount,
                                                                  maxBars,
                                                                ),
                                                            handSelection:
                                                                controller
                                                                    .handSelection,
                                                            loopStartMeasure:
                                                                controller
                                                                    .loopStartMeasure,
                                                            loopEndMeasure:
                                                                controller
                                                                    .loopEndMeasure,
                                                            onLoopRangeChanged:
                                                                controller
                                                                    .setLoopMeasures,
                                                            showFingering:
                                                                controller
                                                                    .showFingering,
                                                            sheetView:
                                                                preferences
                                                                    .sheetView,
                                                            onSeekToEvent:
                                                                controller
                                                                    .seekToEvent,
                                                            showHeader: false,
                                                          )
                                                        : preferences
                                                              .pianoRollVisible
                                                        ? PianoRollLookaheadView(
                                                            key: const ValueKey(
                                                              'piano-roll-fullscreen-view',
                                                            ),
                                                            piece: piece,
                                                            currentIndex:
                                                                controller
                                                                    .eventIndex,
                                                            handSelection:
                                                                controller
                                                                    .handSelection,
                                                            pressedNotes:
                                                                controller
                                                                    .pressedKeys,
                                                            viewportNotifier:
                                                                _pianoViewport,
                                                            pianoScrollController:
                                                                _pianoScrollController,
                                                            tempo: controller
                                                                .tempo,
                                                            isRealtimeAdvancing:
                                                                isRealtimeRoll,
                                                            loopStartMeasure:
                                                                controller
                                                                    .loopStartMeasure,
                                                            loopEndMeasure:
                                                                controller
                                                                    .loopEndMeasure,
                                                            onSeekToEvent:
                                                                controller
                                                                    .seekToEvent,
                                                            fullScreen: true,
                                                            compact: compact,
                                                          )
                                                        : const _QuietEmptyWorkspace(
                                                            key: ValueKey(
                                                              'empty-upper-workspace',
                                                            ),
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
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!inTrainer &&
                                  preferences.singleLineScore &&
                                  preferences.pianoRollVisible &&
                                  piece != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: PianoRollLookaheadView(
                                    key: const ValueKey('piano-roll-view'),
                                    piece: piece,
                                    currentIndex: controller.eventIndex,
                                    handSelection: controller.handSelection,
                                    pressedNotes: controller.pressedKeys,
                                    viewportNotifier: _pianoViewport,
                                    pianoScrollController:
                                        _pianoScrollController,
                                    tempo: controller.tempo,
                                    isRealtimeAdvancing: isRealtimeRoll,
                                    loopStartMeasure:
                                        controller.loopStartMeasure,
                                    loopEndMeasure: controller.loopEndMeasure,
                                    onSeekToEvent: controller.seekToEvent,
                                    compact: compact,
                                    onClose: () =>
                                        preferences.setPianoRollVisible(false),
                                  ),
                                ),
                              SizedBox(
                                height: preferences.keyboardVisible
                                    ? (compact ? 150 : 190)
                                    : 40,
                                child: PianoKeyboard(
                                  scrollController: _pianoScrollController,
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
                                  wrongPressedNotes:
                                      controller.wrongPressedKeys,
                                  lastWrongMidi: controller.lastWrongNote,
                                  wrongNoteSequence:
                                      controller.wrongNoteSequence,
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
                                  onToggleQwerty: () =>
                                      controller.setQwertyEnabled(
                                        !controller.qwertyEnabled,
                                      ),
                                  midiCommandOverlayActive:
                                      controller.midiCommandOverlayActive,
                                  midiCommandKeyNote:
                                      controller.effectiveMidiCommandKey,
                                  viewportNotifier: _pianoViewport,
                                  showHintsControl: false,
                                  expanded: preferences.keyboardVisible,
                                  onExpandedChanged:
                                      preferences.setKeyboardVisible,
                                  leading: _PracticeCue(controller: controller),
                                ),
                              ),
                            ],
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
