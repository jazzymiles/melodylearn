import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/app/studio_preferences.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';

void main() {
  setUpAll(() async {
    final loadedFamilies = <String>{};
    for (final style in NotationStyle.values) {
      if (loadedFamilies.add(style.fontFamily)) {
        await (FontLoader(
          'packages/flutter_music_notation/${style.fontFamily}',
        )..addFont(
              rootBundle.load(
                'packages/flutter_music_notation/${style.assetPath}',
              ),
            ))
            .load();
      }
      final labelFam = style.labelFontFamily;
      if (labelFam != null && loadedFamilies.add(labelFam)) {
        await (FontLoader('packages/flutter_music_notation/$labelFam')..addFont(
              rootBundle.load(
                'packages/flutter_music_notation/assets/fonts/PetalumaScript.otf',
              ),
            ))
            .load();
      }
    }
  });

  tearDown(() {
    GlyphProvider.setNotationStyle(NotationStyle.bravura);
  });

  test(
    'all 6 music font families and 15 variants load and paint glyphs cleanly',
    () {
      expect(MusicFontFamily.values.length, 6);
      expect(NotationStyle.values.length, 15);

      const probes = [
        GlyphProvider.trebleClef,
        GlyphProvider.bassClef,
        GlyphProvider.altoClef,
        GlyphProvider.noteheadBlack,
        GlyphProvider.noteheadHalf,
        GlyphProvider.noteheadWhole,
        GlyphProvider.sharp,
        GlyphProvider.flat,
        GlyphProvider.natural,
        GlyphProvider.doubleSharp,
        GlyphProvider.doubleFlat,
        GlyphProvider.wholeRest,
        GlyphProvider.halfRest,
        GlyphProvider.quarterRest,
        GlyphProvider.eighthRest,
        GlyphProvider.sixteenthRest,
        GlyphProvider.flag8thUp,
        GlyphProvider.flag8thDown,
        GlyphProvider.flag16thUp,
        GlyphProvider.flag16thDown,
        GlyphProvider.timeSigCommon,
        GlyphProvider.timeSigCutCommon,
      ];

      for (final style in NotationStyle.values) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        for (final token in [
          ...probes,
          GlyphProvider.getTimeSignatureNumber(3),
          GlyphProvider.getTimeSignatureNumber(12),
        ]) {
          final measured = GlyphProvider.measureSmuflGlyph(
            token,
            10.0,
            style: style,
          );
          expect(
            measured.width,
            greaterThan(0),
            reason: '${style.name} failed width on ${token.runes.toList()}',
          );
          expect(measured.height, greaterThan(0));
          final painted = GlyphProvider.paintSmuflGlyph(
            canvas,
            token,
            10.0,
            const Offset(40, 40),
            centerHorizontally: true,
            style: style,
          );
          expect(painted.width, closeTo(measured.width, 0.01));
        }
        recorder.endRecording().dispose();
      }
    },
  );

  testWidgets(
    'settings appearance switches across all 6 font families, variants, trainer, and storage',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final tempDir = Directory.systemTemp.createTempSync('melodylearn_fonts_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final storage = StudioStorage(baseDirectory: tempDir);
      final piece = MxlParser.parse(
        File(
          'musicfiles/Fur_Elise_-_Beethoven_-_for_beginner_piano.mxl',
        ).readAsBytesSync(),
        'Für Elise',
      );
      final controller = PracticeController(storage: storage)..piece = piece;
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      await tester.pumpAndSettle();

      final scope = StudioScope.of(
        tester.element(find.byType(MelodyLearnHome)),
      );
      controller.attachPreferences(scope);
      expect(scope.notationStyle, NotationStyle.leland);

      // Open Settings -> Appearance
      await tester.tap(find.byTooltip(L10n.settings));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-tab-appearance')));
      await tester.pumpAndSettle();

      for (final family in MusicFontFamily.values) {
        final familyChip = find.byKey(
          ValueKey('settings-font-family-${family.name}'),
        );
        await tester.ensureVisible(familyChip);
        await tester.tap(familyChip);
        await tester.pumpAndSettle();
        expect(scope.musicFontFamily, family);

        for (final variant in family.variants) {
          final variantChip = find.byKey(
            ValueKey('settings-font-variant-${variant.name}'),
          );
          await tester.ensureVisible(variantChip);
          await tester.tap(variantChip);
          await tester.pumpAndSettle();
          expect(scope.notationStyle, variant);
          expect(tester.takeException(), isNull);
        }
      }

      // Close settings, switch to Note Trainer, verify Symbola Classic paints cleanly
      expect(scope.notationStyle, NotationStyle.symbolaClassic);
      await tester.tap(find.byTooltip(L10n.closeSettings));
      await tester.pumpAndSettle();

      await tester.tap(find.text(L10n.sightReadingWorkspace));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('trainer-staff')), findsOneWidget);
      expect(tester.takeException(), isNull);

      storage.flushSync();
      final reloaded = storage.loadSync();
      expect(reloaded.notationStyle, NotationStyle.symbolaClassic);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
