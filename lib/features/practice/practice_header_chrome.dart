part of 'practice_screen.dart';

MenuStyle _studioPopoverMenuStyle(AppPalette colors) {
  return MenuStyle(
    backgroundColor: WidgetStatePropertyAll(colors.surface),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.surface),
      ),
    ),
  );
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
                        borderRadius: BorderRadius.circular(AppRadii.control),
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
          const SizedBox(width: 2),
          AccessibleIconButton(
            tooltip: L10n.settings,
            onPressed: onSettings,
            icon: const Icon(Icons.tune, size: 19),
          ),
          const SizedBox(width: 4),
          _FocusModeTextButton(
            buttonKey: const ValueKey('enter-focus'),
            active: false,
            tooltip: L10n.focus,
            onPressed: onFocus,
          ),
        ],
      ),
    );
  }
}

class _FocusModeTextButton extends StatelessWidget {
  const _FocusModeTextButton({
    required this.buttonKey,
    required this.active,
    required this.tooltip,
    required this.onPressed,
  });

  final Key buttonKey;
  final bool active;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return Semantics(
      button: true,
      selected: active,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: buttonKey,
            borderRadius: BorderRadius.circular(AppRadii.control),
            onTap: onPressed,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? colors.primaryTint : colors.surface,
                borderRadius: BorderRadius.circular(AppRadii.control),
                border: Border.all(
                  color: active
                      ? colors.primary.withValues(alpha: 0.35)
                      : colors.border,
                ),
              ),
              child: Text(
                L10n.focus,
                style: TextStyle(
                  fontFamily: 'Arial',
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? colors.primary : colors.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderMenuSurface extends StatelessWidget {
  const _HeaderMenuSurface({
    this.leadingIcon,
    required this.label,
    this.maxLabelWidth,
  });

  final IconData? leadingIcon;
  final String label;
  final double? maxLabelWidth;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    final textWidget = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: colors.text,
      ),
    );
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: colors.controlFill,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingIcon != null) ...[
            Icon(leadingIcon, size: 14, color: colors.textMuted),
            const SizedBox(width: 6),
          ],
          if (maxLabelWidth != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxLabelWidth!),
              child: textWidget,
            )
          else
            textWidget,
          const SizedBox(width: 4),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: colors.textMuted,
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
        borderRadius: BorderRadius.circular(AppRadii.inner),
        child: InkWell(
          key: tabKey,
          borderRadius: BorderRadius.circular(AppRadii.inner),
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
    required this.maxMeasures,
    required this.onExitFocus,
    required this.onOpen,
    required this.onSettings,
  });
  final PracticeController controller;
  final bool compact, focus;
  final int maxMeasures;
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
        crossAxisAlignment: CrossAxisAlignment.center,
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
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primaryTint,
                          borderRadius: BorderRadius.circular(AppRadii.inner),
                        ),
                        child: Text(
                          [
                            keyName(piece.fifths),
                            ?piece.printedTimeSignature,
                          ].join(' · '),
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
          if (loopText != null) ...[
            Tooltip(
              message: L10n.clearLoop,
              child: InkWell(
                key: const ValueKey('active-loop-pill'),
                borderRadius: BorderRadius.circular(AppRadii.control),
                onTap: controller.clearLoop,
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: colors.primaryTint,
                    borderRadius: BorderRadius.circular(AppRadii.control),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.28),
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
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          loopText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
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
            _LoopRangeMenuButton(controller: controller),
          ],
          if (piece != null && piece.availableParts.length > 1) ...[
            const SizedBox(width: 6),
            _ScorePartMenuButton(controller: controller),
          ],
          if (piece?.midiMetadata != null) ...[
            const SizedBox(width: 6),
            _MidiArrangementMenuButton(controller: controller),
          ],
          if (piece != null) ...[
            const SizedBox(width: 6),
            _ViewMenu(controller: controller, maxMeasures: maxMeasures),
          ],
          if (focus) ...[
            const SizedBox(width: 6),
            AccessibleIconButton(
              tooltip: L10n.openScore,
              onPressed: onOpen,
              icon: const Icon(Icons.folder_open_outlined, size: 19),
            ),
            const SizedBox(width: 2),
            AccessibleIconButton(
              tooltip: L10n.settings,
              onPressed: onSettings,
              icon: const Icon(Icons.tune, size: 19),
            ),
            const SizedBox(width: 4),
            _FocusModeTextButton(
              buttonKey: const ValueKey('exit-focus'),
              active: true,
              tooltip: L10n.exitFocus,
              onPressed: onExitFocus,
            ),
          ],
        ],
      ),
    );
  }
}

class _ScorePartMenuButton extends StatelessWidget {
  const _ScorePartMenuButton({required this.controller});
  final PracticeController controller;

  @override
  Widget build(BuildContext context) {
    final piece = controller.piece;
    if (piece == null || piece.availableParts.length <= 1) {
      return const SizedBox.shrink();
    }
    final activePart =
        piece.availableParts
            .where((p) => p.id == piece.selectedPartId)
            .firstOrNull ??
        piece.availableParts.first;
    return PopupMenuButton<String>(
      key: const ValueKey('score-part-selector'),
      tooltip: L10n.chooseScorePart,
      initialValue: activePart.id,
      borderRadius: BorderRadius.circular(AppRadii.control),
      onSelected: controller.selectScorePart,
      itemBuilder: (context) => [
        for (final part in piece.availableParts)
          CheckedPopupMenuItem<String>(
            key: ValueKey('score-part-option-${part.id}'),
            value: part.id,
            checked: part.id == activePart.id,
            child: Text(
              part.staves >= 2 ? '${part.name} (2 staves)' : part.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      child: _HeaderMenuSurface(
        leadingIcon: Icons.piano_outlined,
        label: activePart.name,
        maxLabelWidth: 128,
      ),
    );
  }
}

class _ViewMenu extends StatelessWidget {
  const _ViewMenu({required this.controller, required this.maxMeasures});
  final PracticeController controller;
  final int maxMeasures;

  @override
  Widget build(BuildContext context) {
    final preferences = StudioScope.of(context);
    final colors = AppPalette.of(context);
    final clampedCurrent = math.min(controller.visibleMeasureCount, maxMeasures);
    return PopupMenuButton<int>(
      key: const ValueKey('view-menu-button'),
      tooltip: L10n.viewMenu,
      borderRadius: BorderRadius.circular(AppRadii.control),
      onSelected: (value) {
        switch (value) {
          case -10:
            preferences.toggleSingleLineScore();
          case -11:
            preferences.toggleTwoLineScore();
          case -4:
            controller.setShowFingering(!controller.showFingering);
          case -2:
            preferences.togglePianoRoll();
          default:
            if (value > 0) {
              controller.setVisibleMeasures(value, maxMeasures: maxMeasures);
            }
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<int>(
          enabled: false,
          height: 26,
          child: Text(
            L10n.scoreDisplayHeader,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colors.textMuted,
            ),
          ),
        ),
        CheckedPopupMenuItem(
          key: const ValueKey('menu-score-single'),
          value: -10,
          checked: preferences.singleLineScore,
          child: Text(L10n.scoreSingleLine),
        ),
        CheckedPopupMenuItem(
          key: const ValueKey('menu-toggle-sheet-view'),
          value: -11,
          checked: preferences.sheetView,
          child: Text(L10n.scoreMultiLine),
        ),
        CheckedPopupMenuItem(
          key: const ValueKey('menu-toggle-piano-roll'),
          value: -2,
          checked: preferences.pianoRollVisible,
          child: Text(L10n.pianoRollView),
        ),
        if (preferences.scoreVisible) ...[
          const PopupMenuDivider(),
          CheckedPopupMenuItem(
            key: const ValueKey('menu-toggle-fingering'),
            value: -4,
            checked: controller.showFingering,
            child: Text(L10n.showFingering),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<int>(
            enabled: false,
            height: 26,
            child: Text(
              L10n.measuresPerLine,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
          ),
          for (var count = 1; count <= maxMeasures; count++)
            CheckedPopupMenuItem(
              key: ValueKey('menu-measures-$count'),
              value: count,
              checked: clampedCurrent == count,
              child: Text(L10n.measuresCount(count)),
            ),
        ],
      ],
      child: _HeaderMenuSurface(label: L10n.viewMenu),
    );
  }
}

class _MidiArrangementMenuButton extends StatelessWidget {
  const _MidiArrangementMenuButton({required this.controller});
  final PracticeController controller;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return MenuAnchor(
      style: _studioPopoverMenuStyle(colors),
      menuChildren: [
        SizedBox(
          width: 320,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final meta = controller.piece?.midiMetadata;
                if (meta == null) return const SizedBox.shrink();
                final config = meta.config;
                final splitNote = sharpNoteName(config.splitPointMidi);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      L10n.midiArrangement,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            L10n.splitPointLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        AccessibleIconButton(
                          key: const ValueKey('midi-split-dec'),
                          tooltip: '−',
                          onPressed: config.splitPointMidi > 36
                              ? () => controller.updateMidiImportConfig(
                                  config.copyWith(
                                    splitPointMidi: config.splitPointMidi - 1,
                                  ),
                                )
                              : null,
                          icon: const Icon(Icons.remove_rounded, size: 16),
                        ),
                        SizedBox(
                          width: 38,
                          child: Text(
                            splitNote,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        AccessibleIconButton(
                          key: const ValueKey('midi-split-inc'),
                          tooltip: '+',
                          onPressed: config.splitPointMidi < 84
                              ? () => controller.updateMidiImportConfig(
                                  config.copyWith(
                                    splitPointMidi: config.splitPointMidi + 1,
                                  ),
                                )
                              : null,
                          icon: const Icon(Icons.add_rounded, size: 16),
                        ),
                      ],
                    ),
                    if (meta.tracks.length > 1) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              L10n.backingBand,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          SizedBox(
                            height: 28,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Switch(
                                key: const ValueKey('midi-backing-switch'),
                                value: config.backingEnabled,
                                onChanged: (val) => controller
                                    .updateMidiImportConfig(
                                      config.copyWith(backingEnabled: val),
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    Divider(height: 1, color: colors.border),
                    const SizedBox(height: 8),
                    Text(
                      L10n.midiTracksHeader,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 190),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final track in meta.tracks)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        track.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    DropdownButton<MidiTrackRole>(
                                      key: ValueKey(
                                        'midi-track-role-${track.trackIndex}',
                                      ),
                                      value:
                                          config.trackRoles[track.trackIndex] ??
                                          MidiTrackRole.backing,
                                      isDense: true,
                                      underline: const SizedBox.shrink(),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: colors.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      items: [
                                        if (!track.isPercussion) ...[
                                          DropdownMenuItem(
                                            value: MidiTrackRole.autoSplit,
                                            child: Text(L10n.roleAutoSplit),
                                          ),
                                          DropdownMenuItem(
                                            value: MidiTrackRole.rightHand,
                                            child: Text(L10n.roleRightHand),
                                          ),
                                          DropdownMenuItem(
                                            value: MidiTrackRole.leftHand,
                                            child: Text(L10n.roleLeftHand),
                                          ),
                                        ],
                                        DropdownMenuItem(
                                          value: MidiTrackRole.backing,
                                          child: Text(L10n.roleBacking),
                                        ),
                                        DropdownMenuItem(
                                          value: MidiTrackRole.muted,
                                          child: Text(L10n.roleMuted),
                                        ),
                                      ],
                                      onChanged: (nextRole) {
                                        if (nextRole == null) return;
                                        final updated =
                                            Map<int, MidiTrackRole>.of(
                                              config.trackRoles,
                                            )..[track.trackIndex] = nextRole;
                                        controller.updateMidiImportConfig(
                                          config.copyWith(trackRoles: updated),
                                        );
                                      },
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
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('midi-arrangement-button'),
          borderRadius: BorderRadius.circular(AppRadii.control),
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: const _HeaderMenuSurface(
            leadingIcon: Icons.tune_rounded,
            label: 'MIDI',
          ),
        ),
      ),
    );
  }
}

class _LoopRangeMenuButton extends StatelessWidget {
  const _LoopRangeMenuButton({required this.controller});
  final PracticeController controller;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return MenuAnchor(
      style: _studioPopoverMenuStyle(colors),
      menuChildren: [
        SizedBox(
          width: 280,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final total = controller.piece?.scoreMeasures.length ?? 0;
                final start = (controller.loopStartMeasure ?? 0)
                    .clamp(0, math.max(0, total - 1))
                    .toInt();
                final end = (controller.loopEndMeasure ?? start)
                    .clamp(start, math.max(0, total - 1))
                    .toInt();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      L10n.loopSettings,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _LoopBoundStepper(
                      label: L10n.loopStartLabel,
                      measureNumber: start + 1,
                      onDecrement: start > 0
                          ? () => controller.setLoopMeasures(start - 1, end)
                          : null,
                      onIncrement: start < total - 1
                          ? () => controller.setLoopMeasures(
                              start + 1,
                              math.max(start + 1, end),
                            )
                          : null,
                      decKey: const ValueKey('loop-start-dec'),
                      incKey: const ValueKey('loop-start-inc'),
                    ),
                    const SizedBox(height: 6),
                    _LoopBoundStepper(
                      label: L10n.loopEndLabel,
                      measureNumber: end + 1,
                      onDecrement: end > start
                          ? () => controller.setLoopMeasures(start, end - 1)
                          : null,
                      onIncrement: end < total - 1
                          ? () => controller.setLoopMeasures(start, end + 1)
                          : null,
                      decKey: const ValueKey('loop-end-dec'),
                      incKey: const ValueKey('loop-end-inc'),
                    ),
                    const SizedBox(height: 12),
                    Divider(height: 1, color: colors.border),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                L10n.tempoLadder,
                                style: const TextStyle(fontSize: 12),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                L10n.tempoLadderCaption(
                                  controller.tempoLadderStepBpm,
                                  controller.tempoLadderCleanPasses,
                                ),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          height: 28,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Switch(
                              key: const ValueKey('loop-menu-ladder-switch'),
                              value: controller.tempoLadderEnabled,
                              onChanged: controller.setTempoLadderEnabled,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      L10n.loopDragHint,
                      style: TextStyle(fontSize: 10.5, color: colors.textMuted),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => Padding(
        padding: const EdgeInsets.only(top: 1, right: 2),
        child: AccessibleIconButton(
          key: const ValueKey('loop-range-menu'),
          tooltip: L10n.loopSettings,
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          icon: Icon(Icons.tune_rounded, size: 15, color: colors.primary),
        ),
      ),
    );
  }
}

class _LoopBoundStepper extends StatelessWidget {
  const _LoopBoundStepper({
    required this.label,
    required this.measureNumber,
    required this.onDecrement,
    required this.onIncrement,
    required this.decKey,
    required this.incKey,
  });

  final String label;
  final int measureNumber;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;
  final Key decKey;
  final Key incKey;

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
        AccessibleIconButton(
          key: decKey,
          tooltip: '−',
          onPressed: onDecrement,
          icon: const Icon(Icons.remove_rounded, size: 16),
        ),
        SizedBox(
          width: 34,
          child: Text(
            '$measureNumber',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        AccessibleIconButton(
          key: incKey,
          tooltip: '+',
          onPressed: onIncrement,
          icon: const Icon(Icons.add_rounded, size: 16),
        ),
      ],
    );
  }
}
