import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../app/accessible_icon_button.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import '../../models/music_helpers.dart';
import 'sight_reading_controller.dart';
import 'sight_reading_models.dart';
import 'sight_reading_staff_painter.dart';

Future<void> showSightReadingSettings(
  BuildContext context, {
  required SightReadingController trainer,
}) async {
  await showDialog<void>(
    context: context,
    builder: (context) => _SightReadingSettingsDialog(trainer: trainer),
  );
}

class _SightReadingSettingsDialog extends StatefulWidget {
  const _SightReadingSettingsDialog({required this.trainer});
  final SightReadingController trainer;

  @override
  State<_SightReadingSettingsDialog> createState() =>
      _SightReadingSettingsDialogState();
}

class _SightReadingSettingsDialogState
    extends State<_SightReadingSettingsDialog> {
  int? _previewKey;
  TrainerClef? _previewClef;

  SightReadingController get trainer => widget.trainer;
  TrainerSettings get settings => trainer.settings;

  TrainerClef get activePreviewClef =>
      settings.clefs.contains(_previewClef) ? _previewClef! : settings.clef;

  int get activePreviewKey => settings.keySignatures.contains(_previewKey)
      ? _previewKey!
      : settings.keySignature;

  String _rangeBoundaryName(int staffPos, {required bool lowest}) {
    final pitches = [
      for (final clef in settings.clefs)
        for (final key in settings.keySignatures)
          pitchForStaffPosition(clef, key, staffPos),
    ]..sort((a, b) => a.midiNumber.compareTo(b.midiNumber));
    return (lowest ? pitches.first : pitches.last).displayName(
      settings.notation,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final viewport = MediaQuery.sizeOf(context);
    final inset = viewport.width < 580 ? 12.0 : 24.0;
    final lang = L10n.languageCode;

    return Dialog(
      key: const ValueKey('trainer-settings-dialog'),
      insetPadding: EdgeInsets.all(inset),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 760,
        height: math.min(580, math.max(0, viewport.height - inset * 2)),
        child: ListenableBuilder(
          listenable: trainer,
          builder: (context, _) {
            final lowLabel = _rangeBoundaryName(
              settings.minStaffPosition,
              lowest: true,
            );
            final highLabel = _rangeBoundaryName(
              settings.maxStaffPosition,
              lowest: false,
            );
            final previewNote = TrainerQuizNote(
              pitch: pitchForStaffPosition(
                activePreviewClef,
                activePreviewKey,
                4,
              ),
              staffPosition: 4,
              clef: activePreviewClef,
              keySignature: activePreviewKey,
            );

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 15, 14, 15),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          L10n.exerciseSettings,
                          style: Theme.of(
                            context,
                          ).textTheme.titleLarge?.copyWith(fontSize: 18),
                        ),
                      ),
                      AccessibleIconButton(
                        tooltip: L10n.close,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 19),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          L10n.readyExercises,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, c) {
                            final cols = c.maxWidth >= 560 ? 4 : 2;
                            final w = (c.maxWidth - (cols - 1) * 10) / cols;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final (preset, title, hint) in [
                                  (
                                    TrainerPreset.firstNotes,
                                    L10n.presetFirstNotes,
                                    L10n.presetFirstNotesHint,
                                  ),
                                  (
                                    TrainerPreset.treble,
                                    L10n.presetTrebleStaff,
                                    L10n.presetTrebleStaffHint,
                                  ),
                                  (
                                    TrainerPreset.bass,
                                    L10n.presetBassStaff,
                                    L10n.presetBassStaffHint,
                                  ),
                                  (
                                    TrainerPreset.grandStaff,
                                    L10n.presetGrandStaff,
                                    L10n.presetGrandStaffHint,
                                  ),
                                ])
                                  SizedBox(
                                    width: w,
                                    child: _PresetCard(
                                      cardKey: ValueKey(
                                        'trainer-preset-${preset.name}',
                                      ),
                                      title: title,
                                      hint: hint,
                                      selected: settings.preset == preset,
                                      onTap: () {
                                        trainer.applyPreset(preset);
                                        Navigator.of(context).pop();
                                      },
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 22),
                        const Divider(height: 1),
                        const SizedBox(height: 20),
                        LayoutBuilder(
                          builder: (context, c) {
                            final leftCol = Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  L10n.clefLabel,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final clef in TrainerClef.values)
                                      SizedBox(
                                        width: c.maxWidth >= 620 ? 92 : 105,
                                        child: InkWell(
                                          key: ValueKey(
                                            'dialog-clef-${clef.name}',
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          onTap: () {
                                            setState(() => _previewClef = clef);
                                            trainer.toggleClef(clef);
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.fromLTRB(
                                              6,
                                              6,
                                              6,
                                              9,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  settings.clefs.contains(clef)
                                                  ? colors.primaryTint
                                                  : colors.controlFill,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color:
                                                    settings.clefs.contains(
                                                      clef,
                                                    )
                                                    ? colors.primary
                                                    : colors.border,
                                              ),
                                            ),
                                            child: Column(
                                              children: [
                                                SizedBox(
                                                  height: 46,
                                                  width: double.infinity,
                                                  child: CustomPaint(
                                                    painter:
                                                        SightReadingClefThumbnailPainter(
                                                          clef: clef,
                                                          color:
                                                              settings.clefs
                                                                  .contains(
                                                                    clef,
                                                                  )
                                                              ? colors.primary
                                                              : colors.text,
                                                        ),
                                                  ),
                                                ),
                                                Text(
                                                  clef.localizedLabel,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        settings.clefs.contains(
                                                          clef,
                                                        )
                                                        ? colors.primary
                                                        : colors.text,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(child: Text(L10n.clefGrandStaff)),
                                    Switch(
                                      key: const ValueKey(
                                        'dialog-trainer-grand-staff',
                                      ),
                                      value: settings.grandStaff,
                                      onChanged: trainer.setGrandStaff,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  L10n.trainerModeLabel,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final (m, label) in [
                                      (
                                        TrainerExerciseMode.singleNotes,
                                        L10n.trainerModeNotes,
                                      ),
                                      (
                                        TrainerExerciseMode.intervals,
                                        L10n.trainerModeIntervals,
                                      ),
                                      (
                                        TrainerExerciseMode.chords,
                                        L10n.trainerModeChords,
                                      ),
                                    ])
                                      ChoiceChip(
                                        key: ValueKey('dialog-mode-${m.name}'),
                                        label: Text(
                                          label,
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        selected: settings.exerciseMode == m,
                                        onSelected: (_) =>
                                            trainer.setExerciseMode(m),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  L10n.keySignatureLabel,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final def in trainerKeySignatures)
                                      SizedBox(
                                        width: 68,
                                        child: InkWell(
                                          key: ValueKey(
                                            'dialog-key-${def.accidentals}',
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          onTap: () {
                                            setState(
                                              () => _previewKey =
                                                  def.accidentals,
                                            );
                                            trainer.toggleKeySignature(
                                              def.accidentals,
                                            );
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 7,
                                              horizontal: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: settings.keySignatures
                                                      .contains(
                                                        def.accidentals,
                                                      )
                                                  ? colors.primaryTint
                                                  : colors.controlFill,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: settings.keySignatures
                                                        .contains(
                                                          def.accidentals,
                                                        )
                                                    ? colors.primary
                                                    : colors.border,
                                              ),
                                            ),
                                            child: Column(
                                              children: [
                                                Text(
                                                  localizedTrainerTonic(
                                                    def.majorTonic,
                                                    lang,
                                                  ),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: settings
                                                            .keySignatures
                                                            .contains(
                                                              def.accidentals,
                                                            )
                                                        ? colors.primary
                                                        : colors.text,
                                                  ),
                                                ),
                                                Text(
                                                  def.signBadge,
                                                  style: TextStyle(
                                                    fontSize: 10,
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
                                const SizedBox(height: 20),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _LedgerRangePicker(
                                        label: L10n.ledgerLinesBelow,
                                        values: const [0, -1, -2, -3],
                                        selected: settings.lowerStaffRange,
                                        onChanged: (v) => trainer.applySettings(
                                          settings.copyWith(lowerStaffRange: v),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _LedgerRangePicker(
                                        label: L10n.ledgerLinesAbove,
                                        values: const [0, 1, 2, 3],
                                        selected: settings.preset ==
                                                TrainerPreset.firstNotes
                                            ? null
                                            : settings.upperStaffRange,
                                        onChanged: (v) => trainer.applySettings(
                                          settings.copyWith(upperStaffRange: v),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  L10n.notesRangeLabel(lowLabel, highLabel),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            );

                            final rightCol = Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: colors.controlFill,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SizedBox(
                                        height: 120,
                                        child: CustomPaint(
                                          painter: SightReadingStaffPainter(
                                            clef: activePreviewClef,
                                            grandStaff: settings.grandStaff,
                                            keySignature: activePreviewKey,
                                            note: previewNote,
                                            lineColor: colors.textMuted,
                                            noteColor: colors.text,
                                            targetHighlightColor:
                                                colors.primary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      SizedBox(
                                        height: 52,
                                        child: MiniScaleKeyboard(
                                          highlightedPitchClasses:
                                              scalePitchClassesForKey(
                                                activePreviewKey,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  L10n.noteNamingSystem,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 6),
                                DropdownButtonFormField<TrainerNotation>(
                                  key: const ValueKey(
                                    'dialog-trainer-notation',
                                  ),
                                  initialValue: settings.notation,
                                  isExpanded: true,
                                  items: [
                                    for (final n in TrainerNotation.values)
                                      DropdownMenuItem(
                                        value: n,
                                        child: Text(
                                          n.localizedLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (value) {
                                    if (value != null) {
                                      trainer.applySettings(
                                        settings.copyWith(notation: value),
                                        regenerate: false,
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(L10n.trainerAdaptiveMode),
                                          const SizedBox(height: 2),
                                          Text(
                                            L10n.trainerAdaptiveCaption,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch(
                                      key: const ValueKey(
                                        'dialog-trainer-adaptive',
                                      ),
                                      value: settings.adaptivePractice,
                                      onChanged: trainer.setAdaptivePractice,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(L10n.autoAdvance),
                                    Switch(
                                      key: const ValueKey(
                                        'dialog-trainer-autoadvance',
                                      ),
                                      value: settings.autoAdvance,
                                      onChanged: (v) => trainer.applySettings(
                                        settings.copyWith(autoAdvance: v),
                                        regenerate: false,
                                      ),
                                    ),
                                  ],
                                ),
                                if (settings.autoAdvance) ...[
                                  Slider(
                                    value: settings.advanceDelayMs
                                        .clamp(0, 2000)
                                        .toDouble(),
                                    min: 0,
                                    max: 2000,
                                    divisions: 20,
                                    onChanged: (v) => trainer.applySettings(
                                      settings.copyWith(
                                        advanceDelayMs: v.round(),
                                      ),
                                      regenerate: false,
                                    ),
                                  ),
                                  Text(
                                    settings.advanceDelayMs == 0
                                        ? L10n.immediately
                                        : L10n.advanceDelaySeconds(
                                            (settings.advanceDelayMs / 1000)
                                                .toStringAsFixed(1),
                                          ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                                const SizedBox(height: 14),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final (mode, label) in [
                                      (
                                        TrainerValidationMode.anyOctave,
                                        L10n.validationAnyOctave,
                                      ),
                                      (
                                        TrainerValidationMode.exact,
                                        L10n.validationExact,
                                      ),
                                      (
                                        TrainerValidationMode.calibratedRange,
                                        trainer.hasCalibratedRange
                                            ? '${sharpNoteName(trainer.calibratedMinMidi!)}–${sharpNoteName(trainer.calibratedMaxMidi!)}'
                                            : L10n.validationCalibrated,
                                      ),
                                    ])
                                      ChoiceChip(
                                        label: Text(
                                          label,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        selected:
                                            trainer.validationMode == mode,
                                        onSelected: (_) =>
                                            trainer.setValidationMode(mode),
                                      ),
                                  ],
                                ),
                                if (trainer.calibrationStep !=
                                    TrainerCalibrationStep.idle) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          trainer.feedbackText,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: colors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: trainer.cancelCalibration,
                                        child: Text(L10n.cancelAction),
                                      ),
                                    ],
                                  ),
                                ] else if (trainer.hasCalibratedRange) ...[
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: trainer.clearCalibration,
                                      icon: const Icon(
                                        Icons.restart_alt_rounded,
                                        size: 15,
                                      ),
                                      label: Text(L10n.clearCalibratedRange),
                                    ),
                                  ),
                                ],
                              ],
                            );

                            if (c.maxWidth >= 620) {
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 6, child: leftCol),
                                  const SizedBox(width: 22),
                                  Expanded(flex: 5, child: rightCol),
                                ],
                              );
                            }
                            return Column(
                              children: [
                                leftCol,
                                const SizedBox(height: 20),
                                rightCol,
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          L10n.changesApplyImmediately,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(L10n.done()),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.cardKey,
    required this.title,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  final Key cardKey;
  final String title;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return InkWell(
      key: cardKey,
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? colors.primaryTint : colors.controlFill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? colors.primary : colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: selected ? colors.primary : colors.text,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              hint,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: colors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LedgerRangePicker extends StatelessWidget {
  const _LedgerRangePicker({
    required this.label,
    required this.values,
    required this.selected,
    required this.onChanged,
  });

  final String label;
  final List<int> values;
  final int? selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors.controlFill,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            children: [
              for (final v in values)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => onChanged(v),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: selected == v
                            ? colors.surface
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${v.abs()}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: selected == v
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: selected == v
                              ? colors.primary
                              : colors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
