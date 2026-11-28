import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';
import 'package:melodylearn/services/soundfont_service.dart';

import 'music_xml_edge_cases_test.dart' show scoreXml;
import 'soundfont_service_test.dart' show FakeMidiPro;

class _RecoverableSoundfont extends SoundfontService {
  _RecoverableSoundfont() : super(midiPro: FakeMidiPro());
  bool fail = true;

  @override
  Future<int> loadDefaultSoundfont() async {
    if (fail) throw StateError('unavailable-bank.sf2');
    return 1;
  }
}

void main() {
  for (final (step, alter, octave, writtenName) in [
    ('D', -1, 4, 'D♭4'),
    ('B', 1, 3, 'B♯3'),
    ('F', 2, 4, 'F𝄪4'),
    ('C', 0, 4, 'C4'),
  ]) {
    testWidgets('practice cue preserves the written pitch $writtenName', (
      tester,
    ) async {
      final controller = PracticeController()
        ..piece = MxlParser.parse(
          Uint8List.fromList(
            utf8.encode(
              scoreXml('''
            <measure number="1">
              <note><pitch><step>$step</step><alter>$alter</alter><octave>$octave</octave></pitch>
                <duration>1</duration><type>quarter</type></note>
            </measure>
          '''),
            ),
          ),
          'Written pitch',
        );
      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      await tester.pumpAndSettle();
      expect(find.text('${L10n.playNotes} $writtenName'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await tester.pump();
    });
  }

  testWidgets('footer exposes sound failure and recovery in every locale', (
    tester,
  ) async {
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    final soundfont = _RecoverableSoundfont();
    final controller = PracticeController(soundfont: soundfont);
    await soundfont.setSoundfontEnabled(true);
    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();

    for (final locale in L10n.supportedLocales) {
      tester.binding.platformDispatcher.localesTestValue = [locale];
      await tester.pumpAndSettle();
      expect(find.text(L10n.soundError), findsOneWidget);
      expect(find.text(L10n.soundOff), findsNothing);
      expect(find.text(L10n.loadingSound), findsNothing);
      final error = find.byTooltip(soundfont.errorMessage!);
      expect(error, findsOneWidget);
      await tester.tap(error);
      await tester.pumpAndSettle();
      expect(find.text(soundfont.errorMessage!), findsOneWidget);
      await tester.tap(find.byTooltip(L10n.closeSettings));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    soundfont.fail = false;
    await soundfont.setSoundfontEnabled(true);
    await tester.pumpAndSettle();
    expect(find.text(L10n.soundError), findsNothing);
    expect(find.text(L10n.soundOn), findsOneWidget);
    expect(find.byTooltip(L10n.soundSettings), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });
}
