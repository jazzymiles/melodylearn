import 'package:flutter/material.dart';
import '../../app/accessible_icon_button.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import 'practice_controller.dart';

Future<void> showScorePicker(
  BuildContext context,
  PracticeController controller,
) async {
  controller.pauseActivePracticeTimers();
  final selected = await showDialog<String>(
    context: context,
    builder: (context) {
      final colors = AppPalette.of(context);
      return Dialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.surface),
          side: BorderSide(color: colors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final recents = controller.recentUserScores;
              return SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              L10n.whatShallWePlay,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          AccessibleIconButton(
                            tooltip: L10n.close,
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close, size: 20),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.pop(context, 'file'),
                        icon: const Icon(Icons.upload_file_outlined, size: 22),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          backgroundColor: colors.controlFill,
                        ),
                        label: Column(
                          children: [
                            Text(L10n.openAScore),
                            const SizedBox(height: 5),
                            Text(
                              'MusicXML · MXL · MIDI',
                              style: TextStyle(
                                fontSize: 11,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (recents.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text(
                          L10n.recentScores,
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.4,
                            color: colors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final entry in recents) ...[
                          Divider(color: colors.border, height: 1),
                          ListTile(
                            key: ValueKey('recent-score-${entry.scoreId}'),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 4,
                            ),
                            leading: Icon(
                              Icons.history_rounded,
                              size: 20,
                              color: colors.primary,
                            ),
                            title: Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14),
                            ),
                            subtitle: Text(
                              [
                                if (entry.composer?.isNotEmpty == true)
                                  entry.composer!,
                                L10n.recentScoreMeta(
                                  entry.measureNumber,
                                  entry.tempo.round(),
                                ),
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textMuted,
                              ),
                            ),
                            trailing: AccessibleIconButton(
                              key: ValueKey('remove-recent-${entry.scoreId}'),
                              tooltip: L10n.removeFromRecent,
                              onPressed: () =>
                                  controller.removeRecentScore(entry.scoreId),
                              icon: const Icon(Icons.close_rounded, size: 16),
                            ),
                            onTap: () => Navigator.pop(
                              context,
                              'recent:${entry.scoreId}',
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 25),
                      Text(
                        L10n.includedScores,
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 1.4,
                          color: colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final (index, title, composer, asset) in [
                        (
                          '01',
                          'Für Elise',
                          'Ludwig van Beethoven',
                          PracticeController.defaultPiecePath,
                        ),
                        (
                          '02',
                          'Gymnopédie No. 1',
                          'Erik Satie',
                          'musicfiles/Gymnopdie_No._1__Satie.mxl',
                        ),
                        (
                          '03',
                          'Gnossienne No. 1',
                          'Erik Satie',
                          'musicfiles/Gnossienne_No._1.mxl',
                        ),
                      ]) ...[
                        Divider(color: colors.border, height: 1),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 5,
                          ),
                          leading: SizedBox(
                            width: 30,
                            child: Text(
                              index,
                              style: TextStyle(
                                fontFamily: 'Georgia',
                                fontSize: 24,
                                color: colors.textMuted,
                              ),
                            ),
                          ),
                          title: Text(
                            title,
                            style: const TextStyle(fontSize: 14),
                          ),
                          subtitle: Text(
                            composer,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textMuted,
                            ),
                          ),
                          trailing: const Icon(Icons.north_east, size: 17),
                          onTap: () => Navigator.pop(context, asset),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
  );
  if (!controller.mounted || selected == null) return;
  if (selected == 'file') {
    await controller.pickMxlFile();
  } else if (selected.startsWith('recent:')) {
    final scoreId = selected.substring('recent:'.length);
    final entry = controller.recentUserScores
        .where((s) => s.scoreId == scoreId)
        .firstOrNull;
    if (entry != null) {
      await controller.openRecentScore(entry);
    }
  } else {
    await controller.loadAssetPiece(selected);
  }
}
