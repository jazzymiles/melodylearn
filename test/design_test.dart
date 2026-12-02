import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/main.dart';
import 'package:melodylearn/app/studio_preferences.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Georgia')..addFont(
          File(
            '/System/Library/Fonts/Supplemental/Georgia.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
    await (FontLoader('packages/flutter_music_notation/Petaluma')..addFont(
          rootBundle.load(
            'packages/flutter_music_notation/assets/fonts/Petaluma.otf',
          ),
        ))
        .load();
    // The app and CI target macOS; load the system UI font for readable goldens.
    await (FontLoader('Arial')..addFont(
          File(
            '/System/Library/Fonts/Supplemental/Arial.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader('packages/flutter_music_notation/Bravura')..addFont(
          rootBundle.load(
            'packages/flutter_music_notation/assets/fonts/Bravura.otf',
          ),
        ))
        .load();
    await (FontLoader('packages/flutter_music_notation/Leland')..addFont(
          rootBundle.load(
            'packages/flutter_music_notation/assets/fonts/Leland.otf',
          ),
        ))
        .load();
  });
  for (final size in [
    const Size(800, 600),
    const Size(1031, 827),
    const Size(1440, 900),
  ]) {
    testWidgets(
      'practice design ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.binding.platformDispatcher.localesTestValue = [
          const Locale('ru'),
        ];
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.binding.platformDispatcher.clearLocalesTestValue();
        });
        final piece = MxlParser.parse(
          File(
            'musicfiles/Fur_Elise_-_Beethoven_-_for_beginner_piano.mxl',
          ).readAsBytesSync(),
          'Für Elise',
        );
        final controller = PracticeController()
          ..piece = piece
          ..tempo = piece.tempo!.toDouble()
          ..status = L10n.opened(piece.title);
        await tester.pumpWidget(
          RepaintBoundary(
            key: const ValueKey('design'),
            child: MelodyLearnApp(
              home: MelodyLearnHome(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(const ValueKey('design')),
          matchesGoldenFile(
            'goldens/practice_${size.width.toInt()}x${size.height.toInt()}.png',
          ),
        );
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        await tester.pump();
      },
    );
  }

  testWidgets('keyboard retains 88 named keys and a separate hints control', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 190,
            child: PianoKeyboard(
              pressedNotes: const {},
              playbackNotes: const {},
              targetNotes: const {},
              showTargets: true,
              onToggleTargets: () {},
              onNoteDown: (_, {velocity = 100, sourceIsMidi = false}) {},
              onNoteUp: (_, {sourceIsMidi = false}) {},
            ),
          ),
        ),
      ),
    );
    final keys = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .where(
          (w) => RegExp(r'^[A-G]♯?\d$').hasMatch(w.properties.label ?? ''),
        );
    expect(keys, hasLength(88));
    expect(keys.where((k) => k.properties.label!.contains('♯')), hasLength(36));
    final hint = find.text(L10n.hints);
    final firstKey = find.byWidget(keys.first);
    expect(
      tester.getBottomLeft(hint).dy,
      lessThan(tester.getTopLeft(firstKey).dy),
    );
  });

  testWidgets('settings preserve the session through theme and focus changes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1031, 827);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final piece = MxlParser.parse(
      File(PracticeController.defaultPiecePath).readAsBytesSync(),
      'Für Elise',
    );
    final controller = PracticeController()
      ..piece = piece
      ..eventIndex = 3;
    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-choose-soundfont')),
      findsNothing,
    );
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-choose-soundfont')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('settings-tab-appearance')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-theme-dark')));
    await tester.tap(find.byKey(const ValueKey('settings-focus')));
    await tester.tap(find.byKey(const ValueKey('settings-keyboard')));
    await tester.pumpAndSettle();
    final preferences = StudioScope.of(
      tester.element(find.byType(MelodyLearnHome)),
    );
    expect(preferences.themeMode, ThemeMode.dark);
    expect(preferences.focusMode, isTrue);
    expect(preferences.keyboardVisible, isFalse);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('enter-focus')), findsNothing);
    expect(
      tester.widget<PianoKeyboard>(find.byType(PianoKeyboard)).expanded,
      isFalse,
    );
    expect(controller.eventIndex, 3);
    expect(
      Theme.of(tester.element(find.byType(MusicNotationScoreView))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.byTooltip('Exit focus'));
    preferences.setKeyboardVisible(true);
    await tester.pumpAndSettle();
    expect(
      tester.widget<PianoKeyboard>(find.byType(PianoKeyboard)).expanded,
      isTrue,
    );
    expect(controller.eventIndex, 3);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });
}
