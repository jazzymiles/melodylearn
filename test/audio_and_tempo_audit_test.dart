import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';
import 'package:melodylearn/services/soundfont_service.dart';

import 'soundfont_service_test.dart' show FakeMidiPro;

class _TestSoundfont extends SoundfontService {
  _TestSoundfont(FakeMidiPro midiPro, {this.failure}) : super(midiPro: midiPro);
  Object? failure;

  @override
  Future<int> loadDefaultSoundfont() async {
    if (failure != null) throw failure!;
    return 1;
  }
}

class _FileMidiPro extends FakeMidiPro {
  @override
  Future<int> loadSoundfontDirectFile({
    required String filePath,
    int bank = 0,
    int program = 0,
  }) async {
    calls.add('load $filePath');
    return 1;
  }
}

void main() {
  test('closed audio ignores late note and pedal callbacks', () async {
    final midi = FakeMidiPro();
    final soundfont = _TestSoundfont(midi);
    await soundfont.setSoundfontEnabled(true);
    await soundfont.close();
    midi.calls.clear();

    await soundfont.playSound(60, 100);
    await soundfont.setSustainPedal(true);
    await soundfont.stopSound(60);

    expect(midi.calls, isEmpty);
    expect(soundfont.currentlySounding, isEmpty);
  });

  test(
    'a missing selected SF2 reports an error without loading another bank',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'melodylearn-audio-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final midi = _FileMidiPro();
      final soundfont = SoundfontService(midiPro: midi)
        ..soundfontPath = '${directory.path}/missing.sf2';

      await soundfont.setSoundfontEnabled(true);

      expect(soundfont.soundfontEnabled, isFalse);
      expect(soundfont.soundfontReady, isFalse);
      expect(soundfont.status, contains('missing.sf2'));
      expect(midi.calls, isEmpty);
      await soundfont.close();
    },
  );

  testWidgets('sound errors remain visible across all supported languages', (
    tester,
  ) async {
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    final soundfont = _TestSoundfont(
      FakeMidiPro(),
      failure: StateError('test bank unavailable'),
    );
    final controller = PracticeController(soundfont: soundfont);
    await soundfont.setSoundfontEnabled(true);
    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(L10n.settings));
    await tester.pumpAndSettle();

    for (final locale in L10n.supportedLocales) {
      tester.binding.platformDispatcher.localesTestValue = [locale];
      await tester.pumpAndSettle();
      expect(
        find.text(L10n.soundfontLoadFailed(soundfont.failure!)),
        findsOneWidget,
        reason: 'The load error must stay visible in ${locale.languageCode}',
      );
      expect(tester.takeException(), isNull);
    }

    soundfont.failure = null;
    await soundfont.setSoundfontEnabled(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('test bank unavailable'), findsNothing);
    expect(find.text(L10n.soundOn), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });

  for (final original in [20, 240]) {
    testWidgets(
      'tempo slider keeps the score range after adjusting $original BPM',
      (tester) async {
        final controller = PracticeController()
          ..piece = MxlParser.parse(
            Uint8List.fromList(
              utf8.encode('''
          <score-partwise><part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
          <part id="P1"><measure number="1"><attributes><divisions>1</divisions></attributes>
          <direction><sound tempo="$original"/></direction>
          <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>
          </measure></part></score-partwise>
        '''),
            ),
            'Tempo',
          )
          ..tempo = original.toDouble();
        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('tempo-menu')));
        await tester.pumpAndSettle();
        final sliderFinder = find.byKey(const ValueKey('tempo-slider'));
        final initial = tester.widget<Slider>(sliderFinder);
        initial.onChanged!(original == 20 ? 25 : 200);
        await tester.pump();
        final changed = tester.widget<Slider>(sliderFinder);
        expect(changed.min, initial.min);
        expect(changed.max, initial.max);
        expect(changed.min, lessThanOrEqualTo(original * .5));
        expect(changed.max, greaterThanOrEqualTo(original));
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        await tester.pump();
      },
    );
  }
}
