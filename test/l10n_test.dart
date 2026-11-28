import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/app/l10n_messages.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('Arial')..addFont(
          File(
            '/System/Library/Fonts/Supplemental/Arial.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });
  test('all six catalogs have complete messages and matching placeholders', () {
    final english = localizedMessages['en']!;
    final placeholders = RegExp(r'\{\w+\}');
    expect(localizedMessages.keys.toSet(), {
      'en',
      'ru',
      'it',
      'fr',
      'de',
      'es',
    });
    for (final locale in L10n.supportedLocales) {
      final messages = localizedMessages[locale.languageCode]!;
      expect(messages.keys.toSet(), english.keys.toSet());
      for (final key in english.keys) {
        expect(messages[key]!.trim(), isNotEmpty, reason: '$locale: $key');
        expect(
          placeholders.allMatches(messages[key]!).map((m) => m[0]).toSet(),
          placeholders.allMatches(english[key]!).map((m) => m[0]).toSet(),
          reason: '$locale: $key',
        );
      }
    }
  });

  test('regional variants, preference order, and English fallback resolve', () {
    for (final language in ['en', 'ru', 'it', 'fr', 'de', 'es']) {
      expect(
        L10n.resolveLocales([Locale(language, 'CH')], L10n.supportedLocales),
        Locale(language),
      );
    }
    expect(
      L10n.resolveLocales([
        const Locale('ja'),
        const Locale('fr', 'CA'),
        const Locale('de'),
      ], L10n.supportedLocales),
      const Locale('fr'),
    );
    for (final preferred in [
      null,
      <Locale>[],
      [const Locale('ja')],
    ]) {
      expect(
        L10n.resolveLocales(preferred, L10n.supportedLocales),
        const Locale('en'),
      );
    }
  });

  testWidgets(
    'application and Flutter controls follow locale changes together',
    (tester) async {
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      final controller = PracticeController();
      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      for (final language in ['it', 'en', 'fr', 'de', 'es', 'ru', 'ja']) {
        tester.binding.platformDispatcher.localesTestValue = [Locale(language)];
        await tester.pumpAndSettle();
        final expected = language == 'ja' ? 'en' : language;
        expect(
          find.byTooltip(localizedMessages[expected]!['settings']!),
          findsOneWidget,
        );
        final context = tester.element(find.byType(MelodyLearnHome));
        expect(Localizations.localeOf(context).languageCode, expected);
        final frameworkMessages = await GlobalMaterialLocalizations.delegate
            .load(Locale(expected));
        expect(
          MaterialLocalizations.of(context).cancelButtonLabel,
          frameworkMessages.cancelButtonLabel,
        );
        expect(L10n.opened('Score {title}.mxl'), contains('Score {title}.mxl'));
        expect(L10n.measurePosition(2, 8), contains('2 / 8'));
        expect(L10n.notePosition(3, 12), isNot(contains('{')));
        expect(L10n.midiFailed('USB {error}'), contains('USB {error}'));
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.pump();
    },
  );

  for (final language in ['en', 'ru', 'it', 'fr', 'de', 'es']) {
    for (final size in [const Size(800, 600), const Size(1031, 827)]) {
      testWidgets('$language interface, dialogs and focus fit $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.binding.platformDispatcher.localesTestValue = [Locale(language)];
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.binding.platformDispatcher.clearLocalesTestValue();
        });
        final controller = PracticeController()
          ..piece = MxlParser.parse(
            File(PracticeController.defaultPiecePath).readAsBytesSync(),
            'Für Elise',
          );
        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();
        expect(find.text(L10n.practice), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip(L10n.settings));
        await tester.pumpAndSettle();
        expect(find.text(L10n.pianoSound), findsOneWidget);
        expect(tester.takeException(), isNull);
        for (final section in ['midi', 'appearance']) {
          await tester.tap(find.byKey(ValueKey('settings-tab-$section')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.tap(find.text(L10n.done()));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(L10n.openScore));
        await tester.pumpAndSettle();
        expect(find.text(L10n.includedScores), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip(L10n.close));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('enter-focus')));
        await tester.pumpAndSettle();
        expect(find.byTooltip(L10n.exitFocus), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        await tester.pump();
      });
    }
  }
}
