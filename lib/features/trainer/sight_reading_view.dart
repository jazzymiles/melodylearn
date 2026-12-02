import 'package:flutter/material.dart';
import '../../app/accessible_icon_button.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import '../../app/studio_preferences.dart';
import '../../models/music_helpers.dart';
import 'sight_reading_controller.dart';
import 'sight_reading_models.dart';
import 'sight_reading_staff_painter.dart';

class SightReadingStudioView extends StatelessWidget {
  const SightReadingStudioView({
    super.key,
    required this.trainer,
    required this.compact,
    required this.focus,
    required this.onOpenTrainerSettings,
    required this.onOpenAppSettings,
    required this.onExitFocus,
    this.onOpenScore,
  });

  final SightReadingController trainer;
  final bool compact;
  final bool focus;
  final VoidCallback onOpenTrainerSettings;
  final VoidCallback onOpenAppSettings;
  final VoidCallback onExitFocus;
  final VoidCallback? onOpenScore;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: trainer,
      builder: (context, _) {
        final note = trainer.currentNote;
        final activeClef = trainer.activeClef;
        final activeKey = trainer.activeKeySignature;
        final isError = trainer.lastAttemptCorrect == false;
        final isCorrect = trainer.lastAttemptCorrect == true;
        final targetHighlight = activeClef.isLowerRegister
            ? colors.leftHand
            : colors.target;
        final secondaryColor = isCorrect
            ? colors.primary
            : isError
            ? colors.wrong
            : colors.primary;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TrainerHeading(
              trainer: trainer,
              compact: compact,
              focus: focus,
              onOpenTrainerSettings: onOpenTrainerSettings,
              onOpenAppSettings: onOpenAppSettings,
              onExitFocus: onExitFocus,
              onOpenScore: onOpenScore,
            ),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppRadii.surface),
                  border: Border.all(color: colors.border),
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
                padding: EdgeInsets.fromLTRB(
                  compact ? 12 : 18,
                  compact ? 8 : 12,
                  compact ? 12 : 18,
                  compact ? 6 : 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _ClefQuickMenu(
                              trainer: trainer,
                              activeClef: activeClef,
                              onAllSettings: onOpenTrainerSettings,
                            ),
                            _KeyQuickMenu(
                              trainer: trainer,
                              activeKey: activeKey,
                              onAllSettings: onOpenTrainerSettings,
                            ),
                            _ExerciseModeQuickMenu(trainer: trainer),
                          ],
                        ),
                        _ValidationQuickMenu(trainer: trainer),
                      ],
                    ),
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Semantics(
                              label: L10n.sightReadingSubtitle,
                              image: true,
                              child: CustomPaint(
                                key: const ValueKey('trainer-staff'),
                                painter: SightReadingStaffPainter(
                                  clef: activeClef,
                                  grandStaff: trainer.settings.grandStaff,
                                  keySignature: activeKey,
                                  note: note,
                                  minStaffPosition:
                                      trainer.settings.minStaffPosition,
                                  maxStaffPosition:
                                      trainer.settings.maxStaffPosition,
                                  lineColor: colors.textMuted,
                                  noteColor: colors.text,
                                  targetHighlightColor:
                                      trainer.settings.grandStaff
                                      ? colors.target
                                      : targetHighlight,
                                  bassHighlightColor: colors.leftHand,
                                  highlightTarget: trainer.revealTarget,
                                  secondaryPitch: trainer.displayedPlayedPitch,
                                  secondaryNoteColor: secondaryColor,
                                  secondaryIsError: isError,
                                  notationStyle:
                                      StudioScope.maybeOf(context)?.notationStyle,
                                ),
                              ),
                            ),
                          ),
                          if (trainer.calibrationStep !=
                              TrainerCalibrationStep.idle)
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primaryTint,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.control,
                                  ),
                                  border: Border.all(
                                    color: colors.primary.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.straighten_rounded,
                                      size: 16,
                                      color: colors.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        trainer.feedbackText,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: colors.primary,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: trainer.cancelCalibration,
                                      child: Text(L10n.cancelAction),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else if (note == null)
                            Positioned.fill(
                              child: ColoredBox(
                                color: colors.surface,
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        L10n.trainerNoPlayableNotes,
                                        style: TextStyle(
                                          color: colors.textMuted,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      OutlinedButton(
                                        onPressed: () =>
                                            trainer.setValidationMode(
                                              TrainerValidationMode.anyOctave,
                                            ),
                                        child: Text(L10n.validationAnyOctave),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: compact ? 34 : 38,
              child: Semantics(
                liveRegion: true,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (trainer.lastAttemptCorrect != null) ...[
                      Icon(
                        isCorrect ? Icons.check_circle_rounded : Icons.cancel_outlined,
                        size: 15,
                        color: isCorrect ? colors.primary : colors.wrong,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        trainer.feedbackText,
                        key: const ValueKey('trainer-feedback'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: trainer.lastAttemptCorrect == null
                              ? FontWeight.w400
                              : FontWeight.w600,
                          color: isCorrect
                              ? colors.primary
                              : isError
                              ? colors.wrong
                              : colors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: colors.border),
            _TrainerToolbar(
              trainer: trainer,
              compact: compact,
              onOpenTrainerSettings: onOpenTrainerSettings,
            ),
          ],
        );
      },
    );
  }
}

class _TrainerHeading extends StatelessWidget {
  const _TrainerHeading({
    required this.trainer,
    required this.compact,
    required this.focus,
    required this.onOpenTrainerSettings,
    required this.onOpenAppSettings,
    required this.onExitFocus,
    this.onOpenScore,
  });

  final SightReadingController trainer;
  final bool compact;
  final bool focus;
  final VoidCallback onOpenTrainerSettings;
  final VoidCallback onOpenAppSettings;
  final VoidCallback onExitFocus;
  final VoidCallback? onOpenScore;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 6 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!focus) ...[
                  Text(
                    L10n.sightReadingSubtitle.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.4,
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
                      L10n.sightReadingWorkspace,
                      style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: focus ? 24 : (compact ? 26 : 34),
                        letterSpacing: -0.8,
                        height: 1.18,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryTint,
                        borderRadius: BorderRadius.circular(AppRadii.inner),
                      ),
                      child: Text(
                        L10n.trainerStreakStats(
                          trainer.streak,
                          trainer.accuracyPercent,
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: colors.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            key: const ValueKey('open-trainer-settings'),
            onPressed: onOpenTrainerSettings,
            icon: const Icon(Icons.tune_rounded, size: 15),
            label: Text(L10n.exerciseSettings),
            style: OutlinedButton.styleFrom(
              backgroundColor: colors.controlFill,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 11),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          if (focus) ...[
            const SizedBox(width: 6),
            if (onOpenScore != null) ...[
              AccessibleIconButton(
                tooltip: L10n.openScore,
                onPressed: onOpenScore,
                icon: const Icon(Icons.folder_open_outlined, size: 19),
              ),
              const SizedBox(width: 2),
            ],
            AccessibleIconButton(
              tooltip: L10n.settings,
              onPressed: onOpenAppSettings,
              icon: const Icon(Icons.tune, size: 19),
            ),
            const SizedBox(width: 4),
            Semantics(
              button: true,
              selected: true,
              child: Tooltip(
                message: L10n.exitFocus,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const ValueKey('exit-focus'),
                    borderRadius: BorderRadius.circular(AppRadii.control),
                    onTap: onExitFocus,
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primaryTint,
                        borderRadius: BorderRadius.circular(AppRadii.control),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        L10n.focus,
                        style: TextStyle(
                          fontFamily: 'Arial',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TrainerToolbar extends StatelessWidget {
  const _TrainerToolbar({
    required this.trainer,
    required this.compact,
    required this.onOpenTrainerSettings,
  });

  final SightReadingController trainer;
  final bool compact;
  final VoidCallback onOpenTrainerSettings;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final preset = trainer.settings.preset;
    final note = trainer.currentNote;

    final presetsBar = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.controlFill,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (item, label) in [
            (TrainerPreset.firstNotes, L10n.presetFirstNotes),
            (TrainerPreset.treble, L10n.clefTreble),
            (TrainerPreset.bass, L10n.clefBass),
            (TrainerPreset.grandStaff, L10n.presetGrandStaff),
          ])
            _CompactSegmentButton(
              buttonKey: ValueKey('quick-preset-${item.name}'),
              label: label,
              selected: preset == item,
              onPressed: () => trainer.applyPreset(item),
            ),
          if (preset == null)
            _CompactSegmentButton(
              buttonKey: const ValueKey('quick-preset-custom'),
              label: L10n.customExercise,
              selected: true,
              onPressed: onOpenTrainerSettings,
            ),
        ],
      ),
    );

    final notationMenu = PopupMenuButton<TrainerNotation>(
      key: const ValueKey('trainer-notation-menu'),
      tooltip: L10n.noteNamingSystem,
      initialValue: trainer.settings.notation,
      onSelected: (value) => trainer.applySettings(
        trainer.settings.copyWith(notation: value),
        regenerate: false,
      ),
      itemBuilder: (context) => [
        for (final n in TrainerNotation.values)
          PopupMenuItem(value: n, child: Text(n.localizedLabel)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: colors.controlFill,
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              trainer.settings.notation.shortBadge,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: colors.text,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 15,
              color: colors.textMuted,
            ),
          ],
        ),
      ),
    );

    final keyLabelsGroup = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.controlFill,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (mode, label) in [
            (TrainerKeyLabelMode.all, L10n.keyLabelsAll),
            (TrainerKeyLabelMode.cOnly, L10n.keyLabelsCOnly),
            (TrainerKeyLabelMode.none, L10n.keyLabelsHide),
          ])
            _CompactSegmentButton(
              buttonKey: ValueKey('trainer-keylabels-${mode.name}'),
              label: label,
              selected: trainer.keyLabelMode == mode,
              onPressed: () => trainer.setKeyLabelMode(mode),
            ),
        ],
      ),
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          key: const ValueKey('trainer-reveal'),
          onPressed: note == null ? null : trainer.toggleReveal,
          icon: Icon(
            trainer.revealTarget
                ? Icons.visibility_off_outlined
                : Icons.lightbulb_outline_rounded,
            size: 17,
          ),
          label: Text(
            trainer.revealTarget && note != null
                ? note.displaySummary(trainer.settings.notation)
                : L10n.revealAnswer,
          ),
          style: TextButton.styleFrom(
            foregroundColor: trainer.revealTarget
                ? colors.primary
                : colors.textMuted,
            backgroundColor: trainer.revealTarget
                ? colors.primaryTint
                : Colors.transparent,
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          key: const ValueKey('trainer-next'),
          onPressed: note == null ? null : trainer.nextNote,
          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
          iconAlignment: IconAlignment.end,
          label: Text(L10n.nextNote),
          style: FilledButton.styleFrom(
            minimumSize: Size(0, compact ? 34 : 38),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 8 : 13),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [presetsBar, notationMenu, keyLabelsGroup],
          ),
          actions,
        ],
      ),
    );
  }
}

class _CompactSegmentButton extends StatelessWidget {
  const _CompactSegmentButton({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final Key buttonKey;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? colors.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.inner),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: colors.text.withValues(alpha: 0.06),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: TextButton(
        key: buttonKey,
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: selected ? colors.primary : colors.textMuted,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          minimumSize: const Size(0, 29),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: TextStyle(
            fontFamily: 'Arial',
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

class _ClefQuickMenu extends StatelessWidget {
  const _ClefQuickMenu({
    required this.trainer,
    required this.activeClef,
    required this.onAllSettings,
  });

  final SightReadingController trainer;
  final TrainerClef activeClef;
  final VoidCallback onAllSettings;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final extra = trainer.settings.clefs.length - 1;
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.surface),
          ),
        ),
      ),
      menuChildren: [
        MenuItemButton(
          key: const ValueKey('quick-clef-grandStaff'),
          closeOnActivate: false,
          onPressed: () => trainer.setGrandStaff(!trainer.settings.grandStaff),
          leadingIcon: Icon(
            trainer.settings.grandStaff
                ? Icons.check_box_rounded
                : Icons.check_box_outline_blank_rounded,
            size: 16,
            color: trainer.settings.grandStaff
                ? colors.primary
                : colors.textMuted,
          ),
          child: Text(L10n.clefGrandStaff),
        ),
        Divider(color: colors.border, height: 8),
        for (final clef in TrainerClef.values)
          MenuItemButton(
            key: ValueKey('quick-clef-${clef.name}'),
            closeOnActivate: false,
            onPressed: () => trainer.toggleClef(clef),
            leadingIcon: Icon(
              !trainer.settings.grandStaff &&
                      trainer.settings.clefs.contains(clef)
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 16,
              color:
                  !trainer.settings.grandStaff &&
                      trainer.settings.clefs.contains(clef)
                  ? colors.primary
                  : colors.textMuted,
            ),
            child: Text(clef.localizedLabel),
          ),
        Divider(color: colors.border, height: 8),
        MenuItemButton(
          onPressed: onAllSettings,
          child: Text(L10n.exerciseSettings),
        ),
      ],
      builder: (context, menu, _) => _QuickDropdownPill(
        pillKey: const ValueKey('trainer-clef-menu'),
        label: trainer.settings.grandStaff
            ? L10n.clefGrandStaff
            : '${L10n.clefLabel}: ${activeClef.localizedLabel}',
        extraCount: trainer.settings.grandStaff ? 0 : extra,
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _ExerciseModeQuickMenu extends StatelessWidget {
  const _ExerciseModeQuickMenu({required this.trainer});
  final SightReadingController trainer;

  String _modeLabel(TrainerExerciseMode mode) => switch (mode) {
    TrainerExerciseMode.singleNotes => L10n.trainerModeNotes,
    TrainerExerciseMode.intervals => L10n.trainerModeIntervals,
    TrainerExerciseMode.chords => L10n.trainerModeChords,
  };

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final current = trainer.settings.exerciseMode;
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.surface),
          ),
        ),
      ),
      menuChildren: [
        for (final mode in TrainerExerciseMode.values)
          MenuItemButton(
            key: ValueKey('quick-mode-${mode.name}'),
            onPressed: () => trainer.setExerciseMode(mode),
            leadingIcon: Icon(
              current == mode
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 16,
              color: current == mode ? colors.primary : colors.textMuted,
            ),
            child: Text(_modeLabel(mode)),
          ),
      ],
      builder: (context, menu, _) => _QuickDropdownPill(
        pillKey: const ValueKey('trainer-mode-menu'),
        label: _modeLabel(current),
        extraCount: 0,
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _KeyQuickMenu extends StatelessWidget {
  const _KeyQuickMenu({
    required this.trainer,
    required this.activeKey,
    required this.onAllSettings,
  });

  final SightReadingController trainer;
  final int activeKey;
  final VoidCallback onAllSettings;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final lang = L10n.languageCode;
    final activeDef = trainerKeySignatureOf(activeKey);
    final extra = trainer.settings.keySignatures.length - 1;
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.surface),
          ),
        ),
      ),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
          child: SizedBox(
            width: 268,
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final def in trainerKeySignatures)
                  SizedBox(
                    width: 49,
                    child: InkWell(
                      key: ValueKey('quick-key-${def.accidentals}'),
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => trainer.toggleKeySignature(def.accidentals),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: trainer.settings.keySignatures.contains(
                                def.accidentals,
                              )
                              ? colors.primaryTint
                              : colors.controlFill,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: trainer.settings.keySignatures.contains(
                                  def.accidentals,
                                )
                                ? colors.primary
                                : colors.border,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              localizedTrainerTonic(def.majorTonic, lang),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: trainer.settings.keySignatures.contains(
                                      def.accidentals,
                                    )
                                    ? colors.primary
                                    : colors.text,
                              ),
                            ),
                            Text(
                              def.signBadge,
                              style: TextStyle(
                                fontSize: 9.5,
                                color: colors.textMuted,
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
        Divider(color: colors.border, height: 8),
        MenuItemButton(
          onPressed: onAllSettings,
          child: Text(L10n.exerciseSettings),
        ),
      ],
      builder: (context, menu, _) => _QuickDropdownPill(
        pillKey: const ValueKey('trainer-key-menu'),
        label:
            '${localizedTrainerTonic(activeDef.majorTonic, lang)} (${activeDef.signBadge})',
        extraCount: extra,
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

class _ValidationQuickMenu extends StatelessWidget {
  const _ValidationQuickMenu({required this.trainer});
  final SightReadingController trainer;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final label = switch (trainer.validationMode) {
      TrainerValidationMode.anyOctave => L10n.validationAnyOctave,
      TrainerValidationMode.exact => L10n.validationExact,
      TrainerValidationMode.calibratedRange => trainer.hasCalibratedRange
          ? '${sharpNoteName(trainer.calibratedMinMidi!)}–${sharpNoteName(trainer.calibratedMaxMidi!)}'
          : L10n.validationCalibrated,
    };
    return PopupMenuButton<String>(
      key: const ValueKey('trainer-validation-menu'),
      onSelected: (action) {
        switch (action) {
          case 'any':
            trainer.setValidationMode(TrainerValidationMode.anyOctave);
          case 'exact':
            trainer.setValidationMode(TrainerValidationMode.exact);
          case 'range':
            trainer.setValidationMode(TrainerValidationMode.calibratedRange);
          case 'calibrate':
            trainer.startCalibration();
          case 'clear':
            trainer.clearCalibration();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: 'any', child: Text(L10n.validationAnyOctave)),
        PopupMenuItem(value: 'exact', child: Text(L10n.validationExact)),
        if (trainer.hasCalibratedRange)
          PopupMenuItem(
            value: 'range',
            child: Text(
              '${L10n.validationCalibrated}: ${sharpNoteName(trainer.calibratedMinMidi!)}–${sharpNoteName(trainer.calibratedMaxMidi!)}',
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'calibrate', child: Text(L10n.calibrateRange)),
        if (trainer.hasCalibratedRange)
          PopupMenuItem(
            value: 'clear',
            child: Text(L10n.clearCalibratedRange),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: colors.controlFill,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.crop_free_rounded, size: 13, color: colors.textMuted),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontSize: 11.5, color: colors.text),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickDropdownPill extends StatelessWidget {
  const _QuickDropdownPill({
    required this.pillKey,
    required this.label,
    required this.extraCount,
    required this.onTap,
  });

  final Key pillKey;
  final String label;
  final int extraCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return OutlinedButton(
      key: pillKey,
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: colors.controlFill,
        minimumSize: const Size(0, 31),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5)),
          if (extraCount > 0) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: colors.primaryTint,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '+$extraCount',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: colors.primary,
                ),
              ),
            ),
          ],
          const SizedBox(width: 5),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 15,
            color: colors.textMuted,
          ),
        ],
      ),
    );
  }
}
