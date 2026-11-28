import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/main.dart';

import 'music_xml_edge_cases_test.dart' show scoreXml;

const assetPath = 'musicfiles/Fur_Elise_-_Beethoven_-_for_beginner_piano.mxl';

String practiceXml({int tempo = 60}) => scoreXml('''
  <measure number="1"><attributes><divisions>2</divisions></attributes>
    <direction><sound tempo="$tempo"/></direction>
    <note><pitch><step>C</step><octave>3</octave></pitch>
      <duration>4</duration><voice>2</voice><type>half</type><staff>2</staff></note>
    <backup><duration>4</duration></backup>
    <forward><duration>1</duration></forward>
    <note><pitch><step>C</step><octave>5</octave></pitch>
      <duration>1</duration><voice>1</voice><type>eighth</type><staff>1</staff></note>
  </measure>''');

void main() {
  Future<void> loadApp(
    WidgetTester tester, {
    int tempo = 60,
    String? xml,
  }) async {
    final bytes = Uint8List.fromList(
      utf8.encode(xml ?? practiceXml(tempo: tempo)),
    );
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (message) async {
        final key = utf8.decode(
          message!.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          ),
        );
        return key == assetPath ? ByteData.sublistView(bytes) : null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        null,
      );
    });
    await tester.pumpWidget(const MelodyLearnApp());
    await tester.pump();
    expect(find.byType(MusicNotationScoreView), findsOneWidget);
  }

  testWidgets(
    'playback preserves polyphony and finishes after the longest voice',
    (tester) async {
      await loadApp(tester);
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      Set<int> sounding() => tester
          .widget<PianoKeyboard>(find.byType(PianoKeyboard))
          .playbackNotes
          .toSet();
      expect(sounding(), {48});
      await tester.pump(const Duration(milliseconds: 500));
      expect(sounding(), {48, 72});
      await tester.pump(const Duration(milliseconds: 500));
      expect(sounding(), {48});
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(sounding(), isEmpty);
      expect(find.byTooltip('Play'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'pause cancels note lifetimes and prevents further cursor movement',
    (tester) async {
      await loadApp(tester);
      await tester.tap(find.byTooltip('Play'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump(const Duration(seconds: 3));
      final keyboard = tester.widget<PianoKeyboard>(find.byType(PianoKeyboard));
      expect(keyboard.playbackNotes, isEmpty);
      expect(
        tester
            .widget<MusicNotationScoreView>(find.byType(MusicNotationScoreView))
            .currentIndex,
        0,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'an unrelated key cannot skip a repeated target held from the previous event',
    (tester) async {
      final repeated = scoreXml(
        '<measure number="1">${List.filled(3, '<note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>').join()}</measure>',
      );
      await loadApp(tester, xml: repeated);
      PianoKeyboard keyboard() =>
          tester.widget<PianoKeyboard>(find.byType(PianoKeyboard));
      int position() => tester
          .widget<MusicNotationScoreView>(find.byType(MusicNotationScoreView))
          .currentIndex;
      keyboard().onNoteDown(60);
      await tester.pump();
      expect(position(), 1);
      keyboard().onNoteDown(64);
      await tester.pump();
      expect(position(), 1);
      keyboard().onNoteUp(60);
      keyboard().onNoteDown(60);
      await tester.pump();
      expect(position(), 2);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  for (final tempo in [20, 240]) {
    testWidgets('imported tempo $tempo fits the tempo slider', (tester) async {
      await loadApp(tester, tempo: tempo);
      await tester.tap(find.byKey(const ValueKey('tempo-menu')));
      await tester.pumpAndSettle();
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('tempo-slider')),
      );
      expect(slider.value, tempo);
      expect(slider.min, lessThanOrEqualTo(tempo));
      expect(slider.max, greaterThanOrEqualTo(tempo));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  testWidgets('late asset failure after closing the screen is ignored', (
    tester,
  ) async {
    final asset = Completer<ByteData?>();
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (_) => asset.future,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        null,
      ),
    );
    await tester.pumpWidget(const MelodyLearnApp());
    await tester.pumpWidget(const SizedBox());
    asset.complete(null);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(800, 600),
    const Size(900, 650),
    const Size(1031, 827),
    const Size(1440, 900),
  ]) {
    for (final language in ['ru', 'en']) {
      testWidgets('loaded shell fits $size in $language', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.binding.platformDispatcher.localesTestValue = [Locale(language)];
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.binding.platformDispatcher.clearLocalesTestValue();
        });
        await loadApp(tester);
        expect(tester.takeException(), isNull);
        if (size == const Size(800, 600)) {
          final viewport = find.byKey(const ValueKey('score-vertical-scroll'));
          final scrollable = tester.state<ScrollableState>(
            find
                .descendant(of: viewport, matching: find.byType(Scrollable))
                .first,
          );
          if (scrollable.position.maxScrollExtent > 0) {
            await tester.drag(viewport, const Offset(0, -150));
            await tester.pumpAndSettle();
            expect(scrollable.position.pixels, greaterThan(0));
          }
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      });
    }
  }
}
