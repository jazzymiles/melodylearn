part of 'practice_screen.dart';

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
        borderRadius: BorderRadius.circular(AppRadii.surface),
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

    final sweep = 2 * math.pi * fraction.clamp(0, 1);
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
    final chordName = controller.detectedChordName;
    final chordBadge = chordName != null
        ? Container(
            key: const ValueKey('midi-chord-pill'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: colors.primaryTint,
              borderRadius: BorderRadius.circular(AppRadii.inner),
              border: Border.all(color: colors.primary.withValues(alpha: 0.28)),
            ),
            child: Text(
              chordName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.primary,
              ),
            ),
          )
        : null;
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
          ? '${L10n.playNotes} ${trainer.currentNote!.displaySummary(trainer.settings.notation)}'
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
            if (chordBadge != null) ...[
              const SizedBox(width: 8),
              chordBadge,
            ],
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
              borderRadius: BorderRadius.circular(AppRadii.inner),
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
              if (chordBadge != null) ...[
                const SizedBox(width: 8),
                chordBadge,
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
          if (chordBadge != null) ...[
            const SizedBox(width: 8),
            chordBadge,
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
        borderRadius: BorderRadius.circular(AppRadii.inner),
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
          if (controller.detectedChordName != null) ...[
            const SizedBox(width: 14),
            Text(
              L10n.chordDetected(controller.detectedChordName!),
              key: const ValueKey('status-chord-label'),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: colors.primary,
              ),
            ),
          ],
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

class _QuietEmptyWorkspace extends StatelessWidget {
  const _QuietEmptyWorkspace({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppRadii.surface),
        border: Border.all(color: colors.border.withValues(alpha: 0.7)),
      ),
    );
  }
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
