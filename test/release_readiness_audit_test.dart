import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart' as notation;
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';

import 'music_xml_edge_cases_test.dart' show parseXml, scoreXml;
import 'practice_controller_audit_test.dart' show RecordingSoundfont;

void main() {
  test('XML without a part element throws FormatException instead of StateError', () {
    const xml = '<?xml version="1.0"?><score-partwise version="4.0"><part-list/></score-partwise>';
    expect(
      () => MxlParser.parse(Uint8List.fromList(utf8.encode(xml)), 'empty.xml'),
      throwsFormatException,
    );
  });

  test('whitespace-padded pitch and time signature elements parse cleanly', () {
    final piece = parseXml(
      scoreXml('''
      <measure number="1">
        <attributes>
          <divisions> 4 </divisions>
          <time><beats>\n  3\n</beats><beat-type>\n  4\n</beat-type></time>
        </attributes>
        <note>
          <pitch><step> c </step><octave> 4 </octave></pitch>
          <duration>4</duration><type>quarter</type>
        </note>
      </measure>'''),
    );
    expect(piece.timeSignature, '3/4');
    expect(piece.events.single.notes, [60]);
    expect(piece.events.single.noteDetails.single.step, 'C');
    expect(piece.events.single.noteDetails.single.octave, 4);
  });

  test('malformed pitch missing step or octave throws FormatException', () {
    for (final badPitch in [
      '<pitch><octave>4</octave></pitch>',
      '<pitch><step>C</step></pitch>',
      '<pitch><step>H</step><octave>4</octave></pitch>',
    ]) {
      expect(
        () => parseXml(
          scoreXml(
            '<measure number="1"><note>$badPitch<duration>1</duration></note></measure>',
          ),
        ),
        throwsFormatException,
      );
    }
  });

  test('MXL container resolves backslash and relative rootfile paths', () {
    final xml = scoreXml(
      '<measure number="1"><note><pitch><step>E</step><octave>4</octave></pitch><duration>1</duration></note></measure>',
    );
    final archive = Archive()
      ..add(
        ArchiveFile.string(
          'META-INF/container.xml',
          '''<container><rootfiles>
            <rootfile full-path=".\\scores\\piece.musicxml" media-type="application/vnd.recordare.musicxml+xml"/>
          </rootfiles></container>''',
        ),
      )
      ..add(ArchiveFile.string('scores/piece.musicxml', xml));
    final piece = MxlParser.parse(
      Uint8List.fromList(ZipEncoder().encode(archive)),
      'windows.mxl',
    );
    expect(piece.events.single.notes, [64]);
  });

  testWidgets(
    'score engraves slashed grace notes independently of targets and preserves pickup and barlines',
    (tester) async {
      final piece = parseXml(
        scoreXml('''
        <measure number="0">
          <attributes><divisions>4</divisions></attributes>
          <note><grace slash="yes"/><pitch><step>D</step><octave>4</octave></pitch><voice>1</voice><type>eighth</type><staff>1</staff></note>
          <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><voice>1</voice><type>quarter</type><staff>1</staff></note>
        </measure>
        <measure number="1">
          <note><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration><voice>1</voice><type>quarter</type><staff>1</staff></note>
        </measure>
        <measure number="2">
          <note><pitch><step>G</step><octave>4</octave></pitch><duration>4</duration><voice>1</voice><type>quarter</type><staff>1</staff></note>
        </measure>'''),
      );

      Future<notation.GrandStaffNotationView> pumpAt(int eventIndex) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MusicNotationScoreView(
                piece: piece,
                currentIndex: eventIndex,
                playbackNotes: const {},
                showTargets: true,
                visibleMeasureCount: 2,
                onSeekToEvent: (_) {},
              ),
            ),
          ),
        );
        await tester.pump();
        return tester.widget(find.byType(notation.GrandStaffNotationView));
      }

      final page1 = await pumpAt(0);
      expect(page1.measureLabels, ['', '1', '2']);
      expect(page1.trebleMeasures.first.notes.map((n) => n.pitch.midiNumber), [60]);
      final grace = page1.trebleMeasures.first.graceNotes[0]!.single;
      expect(grace.notes.single.pitch.midiNumber, 62);
      expect(grace.slash, isTrue);
      expect(page1.bassMeasures.first.graceNotes, isEmpty);
      expect(page1.activeTrebleNotes.map((n) => n.pitch.midiNumber), [60]);
      expect(page1.trebleMeasures[1].endBarline, notation.BarlineType.single);
      expect(page1.trebleMeasures.last.endBarline, notation.BarlineType.final_);

      final page2 = await pumpAt(2);
      expect(page2.activeTrebleNotes.map((n) => n.pitch.midiNumber), [67]);
      expect(page2.trebleMeasures.last.endBarline, notation.BarlineType.final_);
    },
  );

  test('selecting Practice mode again after completion restarts from event 0', () {
    final controller = PracticeController(soundfont: RecordingSoundfont())
      ..piece = parseXml(
        scoreXml(
          '<measure number="1">'
          '<note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note>'
          '<note><pitch><step>D</step><octave>4</octave></pitch><duration>1</duration></note>'
          '</measure>',
        ),
      );
    addTearDown(controller.dispose);

    controller.pressNote(60);
    controller.releaseNote(60);
    controller.pressNote(62);
    controller.releaseNote(62);
    expect(controller.completed, isTrue);
    expect(controller.eventIndex, 1);

    controller.setMode(PracticeMode.wait);
    expect(controller.completed, isFalse);
    expect(controller.eventIndex, 0);
  });

  testWidgets('native menu channel opens settings once without stacking dialogs', (
    tester,
  ) async {
    const channel = MethodChannel('melodylearn/menu');
    final controller = PracticeController();
    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();

    ByteData? encode(String method) =>
        const StandardMethodCodec().encodeMethodCall(MethodCall(method));

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      encode('openSettings'),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-dialog')), findsOneWidget);

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      encode('openSettings'),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-dialog')), findsOneWidget);

    await tester.tap(find.byTooltip(L10n.closeSettings));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-dialog')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });
}
