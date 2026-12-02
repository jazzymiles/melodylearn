import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart'
    show GlyphProvider, MusicFontFamily, NotationStyle;
import '../../app/accessible_icon_button.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import '../../app/studio_preferences.dart';
import '../../models/music_helpers.dart';
import '../../services/soundfont_service.dart';
import '../../services/studio_storage.dart';
import '../practice/practice_controller.dart';

enum StudioSettingsSection { sound, midi, appearance }

Future<void> showStudioSettings(
  BuildContext context, {
  required PracticeController controller,
  StudioSettingsSection section = StudioSettingsSection.sound,
}) async {
  controller.pauseActivePracticeTimers();
  try {
    await showDialog<void>(
      context: context,
      builder: (context) => _StudioSettingsDialog(
        controller: controller,
        initialSection: section,
      ),
    );
  } finally {
    if (controller.mounted) controller.cancelMidiLearning();
  }
}

class _StudioSettingsDialog extends StatefulWidget {
  const _StudioSettingsDialog({
    required this.controller,
    required this.initialSection,
  });

  final PracticeController controller;
  final StudioSettingsSection initialSection;

  @override
  State<_StudioSettingsDialog> createState() => _StudioSettingsDialogState();
}

class _StudioSettingsDialogState extends State<_StudioSettingsDialog> {
  late StudioSettingsSection section = widget.initialSection;
  bool refreshingMidi = false;
  bool connectingMidi = false;
  bool choosingSoundfont = false;

  PracticeController get controller => widget.controller;

  Future<void> _refreshMidi() async {
    setState(() => refreshingMidi = true);
    try {
      await controller.refreshMidiDevices();
    } finally {
      if (mounted) setState(() => refreshingMidi = false);
    }
  }

  Future<void> _connectMidi(MidiDevice device) async {
    setState(() => connectingMidi = true);
    try {
      await controller.connectMidiDevice(device);
    } finally {
      if (mounted) setState(() => connectingMidi = false);
    }
  }

  Future<void> _chooseSoundfont() async {
    setState(() => choosingSoundfont = true);
    try {
      await controller.pickSoundfontFile();
    } finally {
      if (mounted) setState(() => choosingSoundfont = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final preferences = StudioScope.of(context);
    final viewport = MediaQuery.sizeOf(context);
    final inset = viewport.width < 560 ? 12.0 : 24.0;
    return Dialog(
      key: const ValueKey('settings-dialog'),
      insetPadding: EdgeInsets.all(inset),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 650,
        height: math.min(520, math.max(0, viewport.height - inset * 2)),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 15, 14, 15),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        L10n.settings,
                        style: Theme.of(
                          context,
                        ).textTheme.titleLarge?.copyWith(fontSize: 18),
                      ),
                    ),
                    AccessibleIconButton(
                      tooltip: L10n.closeSettings,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 540;
                    final content = SingleChildScrollView(
                      padding: EdgeInsets.all(narrow ? 20 : 24),
                      child: switch (section) {
                        StudioSettingsSection.sound => _soundSection(context),
                        StudioSettingsSection.midi => _midiSection(context),
                        StudioSettingsSection.appearance => _appearanceSection(
                          context,
                          preferences,
                        ),
                      },
                    );
                    if (narrow) {
                      return Column(
                        children: [
                          _navigation(context, horizontal: true),
                          Expanded(child: content),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 155, child: _navigation(context)),
                        Expanded(child: content),
                      ],
                    );
                  },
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
                    Icon(Icons.check_rounded, size: 15, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        L10n.changesApplyImmediately,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(L10n.done()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navigation(BuildContext context, {bool horizontal = false}) {
    final colors = AppPalette.of(context);
    final tabs = StudioSettingsSection.values.map((item) {
      final selected = section == item;
      final (label, icon) = switch (item) {
        StudioSettingsSection.sound => (L10n.sound, Icons.volume_up_outlined),
        StudioSettingsSection.midi => ('MIDI', Icons.piano_outlined),
        StudioSettingsSection.appearance => (
          L10n.appearance,
          Icons.contrast_rounded,
        ),
      };
      final tab = Semantics(
        selected: selected,
        child: TextButton(
          key: ValueKey('settings-tab-${item.name}'),
          style: TextButton.styleFrom(
            foregroundColor: selected ? colors.primary : colors.textMuted,
            backgroundColor: selected ? colors.primaryTint : Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
          ),
          onPressed: () => setState(() => section = item),
          child: Row(
            mainAxisAlignment: horizontal
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(icon, size: 17),
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
      return horizontal ? Expanded(child: tab) : tab;
    }).toList();
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: horizontal ? 8 : 18,
      ),
      decoration: BoxDecoration(
        color: colors.controlFill,
        border: horizontal
            ? Border(bottom: BorderSide(color: colors.border))
            : Border(right: BorderSide(color: colors.border)),
      ),
      child: horizontal
          ? Row(children: tabs)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: tabs,
            ),
    );
  }

  Widget _soundSection(BuildContext context) {
    final colors = AppPalette.of(context);
    final path = controller.soundfontPath;
    final filename = path?.split(RegExp(r'[/\\]')).last;
    final serviceError = controller.soundfont.errorMessage;
    final error = serviceError != null;
    final loading =
        !error && controller.soundfontEnabled && !controller.soundfontReady;
    final status = error
        ? serviceError
        : !controller.soundfontEnabled
        ? L10n.soundOff
        : loading
        ? L10n.loadingSoundfont()
        : L10n.soundOn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, L10n.instrumentSound),
        _settingSwitch(
          context,
          label: L10n.pianoSound,
          caption: L10n.forKeysAndPlayback,
          value: controller.soundfontEnabled,
          onChanged: controller.setSoundfontEnabled,
          settingKey: 'settings-sound-enabled',
        ),
        const SizedBox(height: 22),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(AppRadii.surface),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      color: colors.primaryTint,
                      borderRadius: BorderRadius.circular(AppRadii.control),
                    ),
                    child: Icon(
                      Icons.piano_outlined,
                      color: colors.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Tooltip(
                          message: path ?? '',
                          child: Text(
                            filename ?? L10n.noSoundfontSelected,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          controller.soundfontReady
                              ? L10n.readyToPlay
                              : L10n.soundLibrary,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                key: const ValueKey('settings-choose-soundfont'),
                onPressed: choosingSoundfont ? null : _chooseSoundfont,
                icon: const Icon(Icons.folder_open_outlined, size: 17),
                label: Text(L10n.chooseSoundfont),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          L10n.externalSoundLibraries,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 20),
        Text(
          L10n.instrumentPreset,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final program in SoundfontService.curatedPrograms)
              ChoiceChip(
                key: ValueKey('settings-preset-$program'),
                label: Text(
                  L10n.gmPresetName(program),
                  style: const TextStyle(fontSize: 11.5),
                ),
                selected: controller.selectedInstrumentProgram == program,
                selectedColor: colors.primaryTint,
                backgroundColor: colors.controlFill,
                side: BorderSide(
                  color: controller.selectedInstrumentProgram == program
                      ? colors.primary
                      : colors.border,
                ),
                onSelected: controller.soundfontEnabled
                    ? (_) => controller.setInstrumentProgram(program)
                    : null,
              ),
          ],
        ),
        const SizedBox(height: 16),
        _status(context, status, error: error, loading: loading),
      ],
    );
  }

  Widget _midiSection(BuildContext context) {
    final colors = AppPalette.of(context);
    final connected = controller.connectedDevice;
    final devices = {
      for (final device in controller.midiDevices) device.id: device,
    };
    if (connected != null) devices.putIfAbsent(connected.id, () => connected);
    final busy = refreshingMidi || connectingMidi;
    final status = controller.midiError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, L10n.keyboardConnection),
        Text(L10n.inputDevice, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 9),
        DropdownButtonFormField<String>(
          key: ValueKey('settings-midi-device-${connected?.id}'),
          initialValue: connected?.id,
          isExpanded: true,
          hint: Text(
            devices.isEmpty ? L10n.noDevicesFound : L10n.selectKeyboard,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          style: Theme.of(context).textTheme.bodyMedium,
          items: devices.values
              .map(
                (device) => DropdownMenuItem(
                  value: device.id,
                  child: Text(
                    device.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: busy || devices.isEmpty
              ? null
              : (id) {
                  if (id != null) _connectMidi(devices[id]!);
                },
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.controlFill,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Icon(
                connected == null ? Icons.piano_outlined : Icons.cable_outlined,
                size: 22,
                color: colors.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      connected == null
                          ? L10n.noExternalKeyboard
                          : connected.name,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      connected == null
                          ? L10n.playOnScreen
                          : L10n.midiConnectedStatus,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          key: const ValueKey('settings-refresh-midi'),
          onPressed: busy ? null : _refreshMidi,
          icon: busy
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                )
              : const Icon(Icons.refresh_rounded, size: 17),
          label: Text(L10n.refreshDevices),
        ),
        if (status != null) ...[
          const SizedBox(height: 16),
          _status(context, status, error: true),
        ],
        const SizedBox(height: 20),
        _sectionTitle(context, L10n.midiOutput),
        Text(
          controller.midiOutputAvailable
              ? L10n.dawInputHint
              : L10n.midiOutputUnavailable,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        const Divider(height: 1),
        const SizedBox(height: 20),
        _settingSwitch(
          context,
          label: L10n.macKeyboard,
          caption: L10n.macKeyboardHint(controller.qwertyOctave),
          value: controller.qwertyEnabled,
          onChanged: controller.setQwertyEnabled,
          settingKey: 'settings-qwerty-enabled',
        ),
        if (controller.qwertyEnabled) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              AccessibleIconButton(
                key: const ValueKey('settings-qwerty-octave-down'),
                tooltip: 'Z',
                onPressed: controller.qwertyOctave > 0
                    ? () => controller.shiftQwertyOctave(-1)
                    : null,
                icon: const Icon(Icons.remove, size: 17),
              ),
              const SizedBox(width: 8),
              Text(
                'C${controller.qwertyOctave}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 8),
              AccessibleIconButton(
                key: const ValueKey('settings-qwerty-octave-up'),
                tooltip: 'X',
                onPressed: controller.qwertyOctave < 7
                    ? () => controller.shiftQwertyOctave(1)
                    : null,
                icon: const Icon(Icons.add, size: 17),
              ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        const Divider(height: 1),
        const SizedBox(height: 20),
        _sectionTitle(context, L10n.handsFreeMidi),
        _settingSwitch(
          context,
          label: L10n.midiCommandKey,
          caption: L10n.midiCommandKeyHint(
            sharpNoteName(controller.effectiveMidiCommandKey),
          ),
          value: controller.midiCommandKeyEnabled,
          onChanged: controller.setMidiCommandKeyEnabled,
          settingKey: 'settings-midi-command-key',
        ),
        if (controller.midiCommandKeyEnabled) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryTint,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  sharpNoteName(controller.effectiveMidiCommandKey),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.primary,
                  ),
                ),
              ),
              OutlinedButton(
                key: const ValueKey('settings-midi-pick-key'),
                onPressed: controller.learningMidiCommandKey
                    ? controller.cancelMidiLearning
                    : controller.startLearningMidiCommandKey,
                child: Text(
                  controller.learningMidiCommandKey
                      ? L10n.midiPressAnyKey
                      : L10n.midiPickKey,
                ),
              ),
              if (controller.customMidiCommandKey != null)
                TextButton(
                  key: const ValueKey('settings-midi-reset-key'),
                  onPressed: controller.resetMidiCommandKeyToAuto,
                  child: Text(L10n.midiResetAutoKey),
                ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        Text(
          L10n.midiControllerShortcuts,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final (action, label) in [
          (MidiTransportAction.restart, L10n.cmdRestart),
          (MidiTransportAction.toggleListen, L10n.cmdListenToggle),
          (MidiTransportAction.slower, L10n.cmdSlower),
          (MidiTransportAction.faster, L10n.cmdFaster),
          (MidiTransportAction.cycleHand, L10n.cmdHandCycle),
          (MidiTransportAction.toggleLoop, L10n.cmdLoopToggle),
          (MidiTransportAction.toggleMetronome, L10n.cmdMetronomeToggle),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                const SizedBox(width: 8),
                if (controller.midiCcBindings.containsKey(action))
                  AccessibleIconButton(
                    key: ValueKey('settings-midi-cc-clear-${action.name}'),
                    tooltip: L10n.midiClearBinding,
                    onPressed: () => controller.clearMidiCcBinding(action),
                    icon: const Icon(Icons.close_rounded, size: 15),
                  ),
                OutlinedButton(
                  key: ValueKey('settings-midi-cc-${action.name}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    backgroundColor: controller.learningMidiCcAction == action
                        ? colors.primaryTint
                        : null,
                  ),
                  onPressed: controller.learningMidiCcAction == action
                      ? controller.cancelMidiLearning
                      : () => controller.startLearningMidiCc(action),
                  child: Text(
                    controller.learningMidiCcAction == action
                        ? L10n.midiLearnListening
                        : controller.midiCcBindings.containsKey(action)
                        ? 'CC ${controller.midiCcBindings[action]}'
                        : L10n.midiLearnAssign,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _appearanceSection(
    BuildContext context,
    StudioPreferences preferences,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(context, L10n.yourSpace),
        Text(L10n.theme, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final mode in ThemeMode.values) ...[
              if (mode != ThemeMode.system) const SizedBox(width: 9),
              Expanded(child: _themeOption(context, mode, preferences)),
            ],
          ],
        ),
        const SizedBox(height: 26),
        _settingSwitch(
          context,
          label: L10n.focusMode,
          caption: L10n.moreSpaceForScore,
          value: preferences.focusMode,
          onChanged: preferences.setFocusMode,
          settingKey: 'settings-focus',
        ),
        const SizedBox(height: 22),
        _settingSwitch(
          context,
          label: L10n.onScreenKeyboard,
          caption: L10n.showWhilePlaying,
          value: preferences.keyboardVisible,
          onChanged: preferences.setKeyboardVisible,
          settingKey: 'settings-keyboard',
        ),
        const SizedBox(height: 22),
        Text(
          L10n.scoreDisplayHeader,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (idx, mode, label) in [
              (0, ScoreViewMode.singleLine, L10n.scoreSingleLine),
              (1, ScoreViewMode.sheet, L10n.scoreMultiLine),
              (2, ScoreViewMode.off, L10n.scoreHidden),
            ]) ...[
              if (idx > 0) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  selected: preferences.scoreViewMode == mode,
                  child: OutlinedButton(
                    key: ValueKey('settings-score-mode-${mode.name}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: preferences.scoreViewMode == mode
                          ? AppPalette.of(context).primary
                          : AppPalette.of(context).textMuted,
                      backgroundColor: preferences.scoreViewMode == mode
                          ? AppPalette.of(context).primaryTint
                          : Colors.transparent,
                      side: BorderSide(
                        color: preferences.scoreViewMode == mode
                            ? AppPalette.of(context).primary
                            : AppPalette.of(context).border,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      textStyle: const TextStyle(fontSize: 11),
                    ),
                    onPressed: () => preferences.setScoreViewMode(mode),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 22),
        _settingSwitch(
          context,
          label: L10n.pianoRollView,
          caption: L10n.pianoRollCaption,
          value: preferences.pianoRollVisible,
          onChanged: preferences.setPianoRollVisible,
          settingKey: 'settings-piano-roll',
        ),
        const SizedBox(height: 24),
        const Divider(height: 1),
        const SizedBox(height: 20),
        _musicFontSelector(context, preferences),
      ],
    );
  }

  Widget _musicFontSelector(
    BuildContext context,
    StudioPreferences preferences,
  ) {
    final colors = AppPalette.of(context);
    final activeFamily = preferences.musicFontFamily;
    final activeStyle = preferences.notationStyle;
    final variants = activeFamily.variants;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(L10n.musicFontHeader),
        const SizedBox(height: 3),
        Text(
          L10n.musicFontCaption,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final family in MusicFontFamily.values)
              ChoiceChip(
                key: ValueKey('settings-font-family-${family.name}'),
                label: Text(
                  family.displayName,
                  style: const TextStyle(fontSize: 12),
                ),
                selected: activeFamily == family,
                selectedColor: colors.primaryTint,
                backgroundColor: colors.controlFill,
                side: BorderSide(
                  color: activeFamily == family
                      ? colors.primary
                      : colors.border,
                ),
                onSelected: (_) => preferences.setMusicFontFamily(family),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          L10n.musicFontVariantHeader,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final variant in variants)
              ChoiceChip(
                key: ValueKey('settings-font-variant-${variant.name}'),
                label: Text(
                  L10n.notationVariantName(variant),
                  style: const TextStyle(fontSize: 11.5),
                ),
                selected: activeStyle == variant,
                selectedColor: colors.primaryTint,
                backgroundColor: colors.controlFill,
                side: BorderSide(
                  color: activeStyle == variant
                      ? colors.primary
                      : colors.border,
                ),
                onSelected: (_) => preferences.setNotationStyle(variant),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          key: const ValueKey('settings-font-preview'),
          width: double.infinity,
          height: 76,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: colors.border),
          ),
          child: CustomPaint(
            painter: _MusicFontSamplePainter(
              style: activeStyle,
              noteColor: colors.text,
              accentColor: colors.primary,
              lineColor: colors.textMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _themeOption(
    BuildContext context,
    ThemeMode mode,
    StudioPreferences preferences,
  ) {
    final colors = AppPalette.of(context);
    final swatch = mode == ThemeMode.dark
        ? AppPalette.dark
        : mode == ThemeMode.light
        ? AppPalette.light
        : colors;
    final selected = preferences.themeMode == mode;
    final label = switch (mode) {
      ThemeMode.system => L10n.systemTheme,
      ThemeMode.light => L10n.lightTheme,
      ThemeMode.dark => L10n.darkTheme,
    };
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        key: ValueKey('settings-theme-${mode.name}'),
        style: OutlinedButton.styleFrom(
          foregroundColor: selected ? colors.primary : colors.textMuted,
          backgroundColor: selected ? colors.primaryTint : Colors.transparent,
          side: BorderSide(color: selected ? colors.primary : colors.border),
          padding: const EdgeInsets.all(9),
          textStyle: const TextStyle(fontSize: 11),
        ),
        onPressed: () => preferences.setThemeMode(mode),
        child: Column(
          children: [
            Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              decoration: BoxDecoration(
                color: swatch.controlFill,
                border: Border.all(color: swatch.border),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    height: 2,
                    color: swatch.textMuted.withValues(alpha: 0.4),
                  ),
                  Container(
                    height: 2,
                    color: swatch.textMuted.withValues(alpha: 0.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _settingSwitch(
    BuildContext context, {
    required String label,
    required String caption,
    required bool value,
    required ValueChanged<bool> onChanged,
    required String settingKey,
  }) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            const SizedBox(height: 4),
            Text(caption, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      const SizedBox(width: 16),
      Semantics(
        label: label,
        child: Switch(
          key: ValueKey(settingKey),
          value: value,
          onChanged: onChanged,
        ),
      ),
    ],
  );

  Widget _status(
    BuildContext context,
    String status, {
    bool error = false,
    bool loading = false,
  }) => Semantics(
    liveRegion: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (loading) ...[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            status,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: error
                  ? Theme.of(context).colorScheme.error
                  : AppPalette.of(context).textMuted,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MusicFontSamplePainter extends CustomPainter {
  const _MusicFontSamplePainter({
    required this.style,
    required this.noteColor,
    required this.accentColor,
    required this.lineColor,
  });

  final NotationStyle style;
  final Color noteColor;
  final Color accentColor;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const ss = 9.0;
    final staffHeight = ss * 4.0;
    final topY = (size.height - staffHeight) / 2.0 + 3.0;
    final bottomY = topY + staffHeight;
    final leftX = 16.0;
    final rightX = math.max(leftX + 60.0, size.width - 16.0);

    final linePaint = Paint()
      ..color = lineColor.withValues(alpha: 0.58)
      ..strokeWidth = 1.05;
    for (var i = 0; i < 5; i++) {
      final y = topY + i * ss;
      canvas.drawLine(Offset(leftX, y), Offset(rightX, y), linePaint);
    }
    final barPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.68)
      ..strokeWidth = 1.15;
    canvas.drawLine(Offset(leftX, topY), Offset(leftX, bottomY), barPaint);
    canvas.drawLine(Offset(rightX, topY), Offset(rightX, bottomY), barPaint);

    final labelFamily = style.labelFontFamily;
    final barLabel = TextPainter(
      text: TextSpan(
        text: '1',
        style: TextStyle(
          fontFamily: labelFamily ?? 'Arial',
          package: labelFamily != null ? GlyphProvider.packageName : null,
          fontSize: labelFamily != null ? 11.5 : 10.0,
          color: noteColor.withValues(alpha: 0.55),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    barLabel.paint(canvas, Offset(leftX + 2, math.max(2.0, topY - 14.0)));
    barLabel.dispose();

    var cursorX = leftX + ss * 0.5;
    // Treble clef on G4 (topY + 3 * ss)
    final clefSize = GlyphProvider.paintSmuflGlyph(
      canvas,
      GlyphProvider.trebleClef,
      ss,
      Offset(cursorX, topY + 3.0 * ss),
      color: noteColor,
      style: style,
    );
    cursorX += clefSize.width + ss * 0.75;

    // F# key accidental on top line (topY)
    final sharpSize = GlyphProvider.paintSmuflGlyph(
      canvas,
      GlyphProvider.sharp,
      ss,
      Offset(cursorX, topY),
      color: noteColor,
      style: style,
    );
    cursorX += sharpSize.width + ss * 0.85;

    // Common time on middle line (topY + 2 * ss)
    final tsSize = GlyphProvider.paintSmuflGlyph(
      canvas,
      GlyphProvider.timeSigCommon,
      ss,
      Offset(cursorX, topY + 2.0 * ss),
      color: noteColor,
      style: style,
    );
    cursorX += tsSize.width + ss * 1.4;

    final span = math.max(80.0, rightX - cursorX - ss * 1.6);
    final headHalfW = (style.noteheadWidthSpaces * ss) / 2.0;
    final stemPaint = Paint()
      ..color = noteColor
      ..strokeWidth = 1.15;
    final accentStemPaint = Paint()
      ..color = accentColor
      ..strokeWidth = 1.15;

    // 1. Quarter note G4 (accented)
    final n1x = cursorX + span * 0.12;
    final n1y = topY + 3.0 * ss;
    GlyphProvider.paintSmuflGlyph(
      canvas,
      GlyphProvider.noteheadBlack,
      ss,
      Offset(n1x, n1y),
      color: accentColor,
      centerHorizontally: true,
      style: style,
    );
    canvas.drawLine(
      Offset(n1x + headHalfW - 0.55, n1y - ss * 0.16),
      Offset(n1x + headHalfW - 0.55, n1y - ss * 3.1),
      accentStemPaint,
    );

    // 2. Eighth note B4 with stem down + flag
    final n2x = cursorX + span * 0.40;
    final n2y = topY + 2.0 * ss;
    GlyphProvider.paintSmuflGlyph(
      canvas,
      GlyphProvider.noteheadBlack,
      ss,
      Offset(n2x, n2y),
      color: noteColor,
      centerHorizontally: true,
      style: style,
    );
    final stem2X = n2x - headHalfW + 0.55;
    final tip2Y = n2y + ss * 3.0;
    canvas.drawLine(Offset(stem2X, n2y + ss * 0.16), Offset(stem2X, tip2Y), stemPaint);
    GlyphProvider.paintSmuflGlyph(
      canvas,
      GlyphProvider.flag8thDown,
      ss,
      Offset(stem2X - 0.55, tip2Y),
      color: noteColor,
      style: style,
    );

    // 3. Half note D5
    final n3x = cursorX + span * 0.68;
    final n3y = topY + 1.0 * ss;
    GlyphProvider.paintSmuflGlyph(
      canvas,
      GlyphProvider.noteheadHalf,
      ss,
      Offset(n3x, n3y),
      color: noteColor,
      centerHorizontally: true,
      style: style,
    );
    canvas.drawLine(
      Offset(n3x - headHalfW + 0.55, n3y + ss * 0.16),
      Offset(n3x - headHalfW + 0.55, n3y + ss * 3.0),
      stemPaint,
    );

    // 4. Quarter rest
    final r4x = cursorX + span * 0.92;
    GlyphProvider.paintSmuflGlyph(
      canvas,
      GlyphProvider.quarterRest,
      ss,
      Offset(r4x, topY + 2.0 * ss),
      color: noteColor,
      centerHorizontally: true,
      style: style,
    );
  }

  @override
  bool shouldRepaint(covariant _MusicFontSamplePainter oldDelegate) =>
      oldDelegate.style != style ||
      oldDelegate.noteColor != noteColor ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.lineColor != lineColor;
}
