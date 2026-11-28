import 'package:flutter/material.dart';
import '../../app/accessible_icon_button.dart';
import '../../app/design_tokens.dart';
import '../../app/l10n.dart';
import 'practice_controller.dart';

Future<void> showScorePicker(
  BuildContext context,
  PracticeController controller,
) async {
  if (!controller.playbackPaused) controller.togglePlayback();
  final selected = await showDialog<String>(
    context: context,
    builder: (context) {
      final colors = AppPalette.of(context);
      return Dialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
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
                          'MusicXML · MXL · XML',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 5),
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
                      title: Text(title, style: const TextStyle(fontSize: 14)),
                      subtitle: Text(
                        composer,
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                      trailing: const Icon(Icons.north_east, size: 17),
                      onTap: () => Navigator.pop(context, asset),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
  if (!controller.mounted || selected == null) return;
  if (selected == 'file') {
    await controller.pickMxlFile();
  } else {
    await controller.loadAssetPiece(selected);
  }
}
