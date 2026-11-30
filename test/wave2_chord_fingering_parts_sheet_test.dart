import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart'
    as notation;
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/app/studio_preferences.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';
import 'package:melodylearn/services/soundfont_service.dart';

class _RecordingSoundfont extends SoundfontService {
  final List<String> calls = [];

  @override
  Future<void> setSoundfontEnabled(bool enabled) async {
    soundfontEnabled = enabled;
    soundfontReady = enabled;
    notifyListeners();
  }

  @override
  Future<void> playSound(int midi, int velocity) async {
    calls.add('on $midi');
  }

  @override
  Future<void> stopSound(int midi) async {
    calls.add('off $midi');
  }

  @override
  Future<void> stopAllSounding() async {}

  @override
  Future<void> close() async {}
}

List<int> _midiChunk(String id, List<int> body) {
  final l = body.length;
  return [
    ...id.codeUnits,
    (l >> 24) & 0xff,
    (l >> 16) & 0xff,
    (l >> 8) & 0xff,
    l & 0xff,
    ...body,
  ];
}

List<int> _trackWithNameAndNotes(String name, List<int> pitches) {
  final nameBytes = utf8.encode(name);
  final events = <int>[
    0x00,
    0xff,
    0x03,
    nameBytes.length,
    ...nameBytes,
  ];
  for (final pitch in pitches) {
    events.addAll([0x00, 0x90, pitch, 100]);
    events.addAll([0x30, 0x80, pitch, 0]);
  }
  events.addAll([0x00, 0xff, 0x2f, 0x00]);
  return _midiChunk('MTrk', events);
}

const String _multiPartMusicXmlWithFingerings = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Vocal and Piano Study</work-title></work>
  <part-list>
    <score-part id="P1">
      <part-name>Vocal</part-name>
      <score-instrument id="P1-I1"><instrument-name>Voice</instrument-name></score-instrument>
      <midi-instrument id="P1-I1"><midi-program>53</midi-program></midi-instrument>
    </score-part>
    <score-part id="P2">
      <part-name>Grand Piano</part-name>
      <score-instrument id="P2-I1"><instrument-name>Acoustic Grand Piano</instrument-name></score-instrument>
      <midi-instrument id="P2-I1"><midi-program>1</midi-program></midi-instrument>
    </score-part>
  </part-list>
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>4</divisions>
        <key><fifths>0</fifths></key>
        <time><beats>4</beats><beat-type>4</beat-type></time>
      </attributes>
      <direction><sound tempo="108"/></direction>
      <note>
        <pitch><step>G</step><octave>5</octave></pitch>
        <duration>16</duration>
        <type>whole</type>
      </note>
    </measure>
  </part>
  <part id="P2">
    <measure number="1">
      <attributes>
        <divisions>4</divisions>
        <key><fifths>0</fifths></key>
        <time><beats>4</beats><beat-type>4</beat-type></time>
        <staves>2</staves>
      </attributes>
      <note>
        <rest measure="yes"/>
        <duration>16</duration>
        <voice>1</voice>
        <staff>1</staff>
      </note>
      <backup><duration>16</duration></backup>
      <note>
        <pitch><step>C</step><octave>3</octave></pitch>
        <duration>16</duration>
        <voice>2</voice>
        <type>whole</type>
        <staff>2</staff>
        <notations><technical><fingering>5</fingering></technical></notations>
      </note>
    </measure>
    <measure number="2">
      <note>
        <pitch><step>E</step><octave>4</octave></pitch>
        <duration>8</duration>
        <voice>1</voice>
        <type>half</type>
        <staff>1</staff>
        <notations>
          <technical>
            <fingering>2</fingering>
            <fingering substitution="yes">1</fingering>
          </technical>
        </notations>
      </note>
      <note>
        <pitch><step>G</step><octave>4</octave></pitch>
        <duration>8</duration>
        <voice>1</voice>
        <type>half</type>
        <staff>1</staff>
        <notations><technical><fingering>3</fingering></technical></notations>
      </note>
      <backup><duration>16</duration></backup>
      <note>
        <pitch><step>G</step><octave>3</octave></pitch>
        <duration>16</duration>
        <voice>2</voice>
        <type>whole</type>
        <staff>2</staff>
        <notations><technical><fingering>1</fingering></technical></notations>
      </note>
    </measure>
  </part>
</score-partwise>''';

String _eightMeasurePianoXml() {
  final buffer = StringBuffer('''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Eight Bar Sheet</work-title></work>
  <part-list>
    <score-part id="P1"><part-name>Piano</part-name></score-part>
  </part-list>
  <part id="P1">''');
  const steps = ['C', 'D', 'E', 'F', 'G', 'A', 'B', 'C'];
  for (var m = 1; m <= 8; m++) {
    final step = steps[m - 1];
    final oct = m == 8 ? 5 : 4;
    buffer.write('''
    <measure number="$m">
      ${m == 1 ? '<attributes><divisions>4</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves></attributes>' : ''}
      <note>
        <pitch><step>$step</step><octave>$oct</octave></pitch>
        <duration>16</duration>
        <voice>1</voice>
        <type>whole</type>
        <staff>1</staff>
        <notations><technical><fingering>${(m % 5) + 1}</fingering></technical></notations>
      </note>
      <backup><duration>16</duration></backup>
      <note>
        <pitch><step>C</step><octave>3</octave></pitch>
        <duration>16</duration>
        <voice>2</voice>
        <type>whole</type>
        <staff>2</staff>
      </note>
    </measure>''');
  }
  buffer.write('</part></score-partwise>');
  return buffer.toString();
}

void main() {
  group('Wave 2: Live Chord HUD, Fingering, Non-Step Flow Accompaniment, Smart Parts & Sheet View', () {
    test('ChordDetector names triads, 7ths, 9ths, bass disambiguations, and inversions', () {
      expect(ChordDetector.detect([60]), isNull);
      expect(ChordDetector.detect([60, 64, 67]), 'C');
      expect(ChordDetector.detect([60, 63, 67]), 'Cm');
      expect(ChordDetector.detect([60, 65, 67]), 'Csus4');
      expect(ChordDetector.detect([48, 55]), 'C5');
      expect(ChordDetector.detect([60, 64, 67, 71]), 'Cmaj7');
      expect(ChordDetector.detect([55, 59, 62, 65]), 'G7');
      expect(ChordDetector.detect([60, 64, 67, 71, 74]), 'Cmaj9');
      expect(ChordDetector.detect([60, 64, 67, 74]), 'Cadd9');

      // Bass note disambiguates Am7 (A in bass) vs C6 (C in bass).
      expect(ChordDetector.detect([57, 60, 64, 67]), 'Am7');
      expect(ChordDetector.detect([48, 60, 64, 67, 69]), 'C6');

      // Slash inversions and flat key spelling.
      expect(ChordDetector.detect([59, 62, 65, 67]), 'G7/B');
      expect(ChordDetector.detect([52, 60, 67]), 'C/E');
      expect(ChordDetector.detect([58, 62, 65], fifths: -2), 'B♭');
    });

    testWidgets('Live MIDI Chord HUD badge appears when holding chords and clears on release', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1100, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = PracticeController(soundfont: _RecordingSoundfont())
        ..piece = MxlParser.parse(
          Uint8List.fromList(utf8.encode(_eightMeasurePianoXml())),
          'sheet.xml',
        );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('midi-chord-pill')), findsNothing);
      expect(find.byKey(const ValueKey('status-chord-label')), findsNothing);

      // Hold Cmaj7 (C4-E4-G4-B4) via MIDI input.
      controller.handleMidiBytes(
        Uint8List.fromList([0x90, 60, 96, 0x90, 64, 96, 0x90, 67, 96, 0x90, 71, 96]),
        deviceId: 'ext-kbd',
      );
      await tester.pump();

      expect(controller.detectedChordName, 'Cmaj7');
      expect(find.byKey(const ValueKey('midi-chord-pill')), findsOneWidget);
      expect(find.byKey(const ValueKey('status-chord-label')), findsOneWidget);
      expect(find.text('Cmaj7'), findsWidgets);

      // Release keys -> Chord HUD disappears cleanly.
      controller.handleMidiBytes(
        Uint8List.fromList([0x80, 60, 0, 0x80, 64, 0, 0x80, 67, 0, 0x80, 71, 0]),
        deviceId: 'ext-kbd',
      );
      await tester.pump();
      expect(controller.detectedChordName, isNull);
      expect(find.byKey(const ValueKey('midi-chord-pill')), findsNothing);
    });

    test('MusicXML parser defaults to Piano part, inherits system tempo, and extracts fingerings', () {
      final bytes = Uint8List.fromList(utf8.encode(_multiPartMusicXmlWithFingerings));
      final piece = MxlParser.parse(bytes, 'study.xml');

      expect(piece.availableParts, hasLength(2));
      expect(piece.availableParts[0].name, 'Vocal');
      expect(piece.availableParts[1].name, 'Grand Piano');
      expect(piece.availableParts[1].staves, 2);

      // Defaults to P2 (Grand Piano) instead of P1 (Vocal), while inheriting 108 BPM from P1!
      expect(piece.selectedPartId, 'P2');
      expect(piece.tempo, 108);

      // Fingerings extracted accurately including substitution "2-1".
      expect(piece.events[0].noteDetails.single.fingering, '5');
      final m2Fingerings = piece.events[1].noteDetails
          .map((d) => (d.midi, d.fingering))
          .toSet();
      expect(m2Fingerings, contains((64, '2-1')));
      expect(m2Fingerings, contains((55, '1')));
      expect(piece.events[2].noteDetails.single.fingering, '3');

      // Explicit selection of P1 loads the Vocal part.
      final vocalPiece = MxlParser.parse(bytes, 'study.xml', selectedPartId: 'P1');
      expect(vocalPiece.selectedPartId, 'P1');
      expect(vocalPiece.events.single.notes, [79]); // G5
    });

    test('MIDI importer prefers Piano track names and RH/LH pairs even when all tracks share program 0', () {
      // Case 1: DAW export where every track defaults to program 0, and Strings has MORE notes than Grand Piano.
      final header1 = _midiChunk('MThd', [0x00, 0x01, 0x00, 0x04, 0x00, 0x60]);
      final metaTrack = _midiChunk('MTrk', [
        0x00, 0xff, 0x51, 0x03, 0x07, 0xa1, 0x20,
        0x00, 0xff, 0x2f, 0x00,
      ]);
      final stringsTrack = _trackWithNameAndNotes(
        'Strings Ensemble',
        [60, 62, 64, 65, 67, 69, 71, 72],
      );
      final pianoTrack = _trackWithNameAndNotes('Grand Piano', [48, 60, 64, 67]);
      final bassTrack = _trackWithNameAndNotes('Electric Bass', [36, 43]);

      final parsed1 = MidiFileParser.parseFile(
        Uint8List.fromList([
          ...header1,
          ...metaTrack,
          ...stringsTrack,
          ...pianoTrack,
          ...bassTrack,
        ]),
        'daw_song.mid',
      );
      final cfg1 = parsed1.defaultConfig();
      final pianoSummary = parsed1.tracks.singleWhere((t) => t.name == 'Grand Piano');
      final stringsSummary = parsed1.tracks.singleWhere((t) => t.name == 'Strings Ensemble');
      final bassSummary = parsed1.tracks.singleWhere((t) => t.name == 'Electric Bass');

      expect(cfg1.trackRoles[pianoSummary.trackIndex], MidiTrackRole.autoSplit);
      expect(cfg1.trackRoles[stringsSummary.trackIndex], MidiTrackRole.backing);
      expect(cfg1.trackRoles[bassSummary.trackIndex], MidiTrackRole.backing);

      // Case 2: Explicit "Piano RH" + "Piano LH" + "Strings" tracks.
      final rhTrack = _trackWithNameAndNotes('Piano RH', [64, 67, 72]);
      final lhTrack = _trackWithNameAndNotes('Piano LH', [48, 55]);
      final parsed2 = MidiFileParser.parseFile(
        Uint8List.fromList([
          ...header1,
          ...metaTrack,
          ...stringsTrack,
          ...rhTrack,
          ...lhTrack,
        ]),
        'split_hands.mid',
      );
      final cfg2 = parsed2.defaultConfig();
      final rhSummary = parsed2.tracks.singleWhere((t) => t.name == 'Piano RH');
      final lhSummary = parsed2.tracks.singleWhere((t) => t.name == 'Piano LH');
      expect(cfg2.trackRoles[rhSummary.trackIndex], MidiTrackRole.rightHand);
      expect(cfg2.trackRoles[lhSummary.trackIndex], MidiTrackRole.leftHand);
    });

    testWidgets(
      'Non-step Flow mode automatically rewinds and plays full non-human-hand intro & whole-note durations',
      (tester) async {
        final soundfont = _RecordingSoundfont()..soundfontEnabled = true;
        final piece = MxlParser.parse(
          Uint8List.fromList(utf8.encode(_multiPartMusicXmlWithFingerings)),
          'study.xml',
        );
        final controller = PracticeController(soundfont: soundfont)
          ..piece = piece
          ..tempo = 60; // 4/4 whole note = 4000 ms (> old 2500 ms cap)

        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();

        // Select Right Hand: in step-by-step Wait mode, eventIndex skips M1 (LH-only C3) to M2 (eventIndex 1).
        controller.setHandSelection(HandSelection.right);
        expect(controller.eventIndex, 1);

        // Enable Flow ("Go in tempo") and start playback: must rewind to M1 (eventIndex 0)
        // so the Left Hand intro measure (C3 = 48) plays in full from beat 1!
        controller.setFlowModeEnabled(true);
        expect(controller.eventIndex, 0);
        soundfont.calls.clear();
        controller.togglePlayback();
        await tester.pump();

        expect(controller.isFlowActive, isTrue);
        expect(controller.eventIndex, 0);
        expect(soundfont.calls, contains('on 48'));

        // At 3200 ms (well past the old 2500 ms clamp), whole-note C3 (48) must STILL be sustaining!
        await tester.pump(const Duration(milliseconds: 3200));
        expect(soundfont.calls, isNot(contains('off 48')));

        // Advance past 4000 ms into Measure 2: C3 releases, and Measure 2's Left Hand G3 (55) starts automatically!
        await tester.pump(const Duration(milliseconds: 900));
        expect(soundfont.calls, contains('off 48'));
        expect(controller.eventIndex, 1);
        expect(soundfont.calls, contains('on 55'));

        controller.dispose();
        await tester.pump();
      },
    );

    testWidgets(
      'Score part selector switches MusicXML parts and multi-system Sheet View renders multiple grand-staff rows cleanly',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1200, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final tempDir = Directory.systemTemp.createTempSync('melodylearn_wave2_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });
        final storage = StudioStorage(baseDirectory: tempDir);
        final controller = PracticeController(
          soundfont: _RecordingSoundfont(),
          storage: storage,
        )..piece = MxlParser.parse(
            Uint8List.fromList(utf8.encode(_multiPartMusicXmlWithFingerings)),
            'study.xml',
          );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();
        final preferences = StudioScope.of(
          tester.element(find.byType(MelodyLearnHome)),
        );

        // Multi-part selector is visible and shows "Grand Piano" by default.
        expect(find.byKey(const ValueKey('score-part-selector')), findsOneWidget);
        expect(find.text('Grand Piano'), findsOneWidget);

        // Switch to Vocal part (P1) via controller or menu.
        await tester.tap(find.byKey(const ValueKey('score-part-selector')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('score-part-option-P1')));
        await tester.pumpAndSettle();
        expect(controller.piece!.selectedPartId, 'P1');
        expect(controller.currentTargetNotes, {79}); // G5

        // Load 8-measure piano score and toggle Sheet View (multiple GrandStaffNotationView rows).
        controller.piece = MxlParser.parse(
          Uint8List.fromList(utf8.encode(_eightMeasurePianoXml())),
          'eight.xml',
        );
        controller.update(() => controller.eventIndex = 0);
        await tester.pumpAndSettle();

        expect(find.byType(notation.GrandStaffNotationView), findsOneWidget);

        preferences.setSheetView(true);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.byType(notation.GrandStaffNotationView),
          findsAtLeastNWidgets(2),
        );

        // Verify compact 800x600 window also has zero layout overflow in Sheet View!
        await tester.binding.setSurfaceSize(const Size(800, 600));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Verify persistence of sheetView and showFingering.
        controller.setShowFingering(false);
        storage.scheduleSave(controller.buildSnapshot(), debounce: Duration.zero);
        final loaded = storage.loadSync();
        expect(loaded.sheetView, isTrue);
        expect(loaded.showFingering, isFalse);
      },
    );

    testWidgets(
      'Loop A and B handles can be dragged directly without Shift on both the Grand Staff and measure bar',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1200, 820));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = PracticeController(soundfont: _RecordingSoundfont())
          ..piece = MxlParser.parse(
            Uint8List.fromList(utf8.encode(_eightMeasurePianoXml())),
            'eight.xml',
          );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();

        // Start with a 2-measure loop: Measure 1..2 (indices 0..1).
        controller.setLoopMeasures(0, 1);
        await tester.pumpAndSettle();
        expect(controller.loopStartMeasure, 0);
        expect(controller.loopEndMeasure, 1);

        final handleA = find.byKey(const ValueKey('score-loop-handle-a'));
        final handleB = find.byKey(const ValueKey('score-loop-handle-b'));
        expect(handleA, findsOneWidget);
        expect(handleB, findsOneWidget);

        // Drag B badge on the Grand Staff rightwards (without Shift!) -> expands loopEndMeasure!
        await tester.drag(handleB, const Offset(320, 0));
        await tester.pumpAndSettle();
        expect(controller.loopStartMeasure, 0);
        expect(controller.loopEndMeasure, greaterThanOrEqualTo(2));

        // Drag A badge on the Grand Staff rightwards (without Shift!) -> advances loopStartMeasure!
        final prevEnd = controller.loopEndMeasure!;
        await tester.drag(handleA, const Offset(280, 0));
        await tester.pumpAndSettle();
        expect(controller.loopStartMeasure, greaterThanOrEqualTo(1));
        expect(controller.loopEndMeasure, prevEnd);

        // Drag B bracket handle on the bottom measure bar rightwards without Shift -> expands further!
        controller.setLoopMeasures(1, 2);
        await tester.pumpAndSettle();
        final barRect = tester.getRect(find.byKey(const ValueKey('piece-position')));
        // For 8 measures, measure index 2 ends at bucket 2 right edge:
        const buckets = 8;
        const gap = 3.0;
        final segWidth = (barRect.width - gap * (buckets - 1)) / buckets;
        final bHandleX = barRect.left + 2 * (segWidth + gap) + segWidth;
        final dragGesture = await tester.startGesture(
          Offset(bHandleX, barRect.center.dy),
        );
        await tester.pump();
        await dragGesture.moveBy(Offset(segWidth * 3, 0));
        await tester.pump();
        await dragGesture.up();
        await tester.pumpAndSettle();

        expect(controller.loopStartMeasure, 1);
        expect(controller.loopEndMeasure, greaterThanOrEqualTo(4));
      },
    );

    test(
      'Held finger after solving a note never turns red on multi-port MIDI or Flow beat transitions',
      () {
        final controller = PracticeController(soundfont: _RecordingSoundfont())
          ..piece = MxlParser.parse(
            Uint8List.fromList(utf8.encode(_eightMeasurePianoXml())),
            'eight.xml',
          );
        addTearDown(controller.dispose);

        // Measure 1 target is C4 (60) + C3 (48); select Right Hand so target is {60}, next is D4 {62}.
        controller.setHandSelection(HandSelection.right);
        expect(controller.currentTargetNotes, {60});

        // 1. Dual-port / dual-channel MIDI keyboard sends NoteOn(60) on ch 0 and 1ms later on ch 1
        // while finger is still holding C4: C4 solves M1 -> eventIndex advances to D4 (62),
        // and the second NoteOn(60) while held must NOT mark 60 red!
        controller.handleMidiBytes(
          Uint8List.fromList([0x90, 60, 100]),
          deviceId: 'port-1',
        );
        expect(controller.eventIndex, 1);
        expect(controller.currentTargetNotes, {62});
        controller.handleMidiBytes(
          Uint8List.fromList([0x91, 60, 100]),
          deviceId: 'port-2',
        );
        expect(controller.wrongPressedKeys, isEmpty);
        expect(controller.wrongAttacks, 0);

        // Release C4 from both ports, and verify keybed rebound within 180ms also stays non-red.
        controller.handleMidiBytes(
          Uint8List.fromList([0x80, 60, 0]),
          deviceId: 'port-1',
        );
        controller.handleMidiBytes(
          Uint8List.fromList([0x81, 60, 0]),
          deviceId: 'port-2',
        );
        controller.handleMidiBytes(
          Uint8List.fromList([0x90, 60, 45]),
          deviceId: 'port-1',
        );
        expect(controller.wrongPressedKeys, isEmpty);
        expect(controller.wrongAttacks, 0);
        controller.handleMidiBytes(
          Uint8List.fromList([0x80, 60, 0]),
          deviceId: 'port-1',
        );

        // 2. Playing the other hand's written score note (C3 = 48) in RH solo practice is not red.
        controller.pressNote(48, sourceIsMidi: true);
        expect(controller.wrongPressedKeys, isEmpty);
        controller.releaseNote(48, sourceIsMidi: true);
      },
    );

    testWidgets(
      'Quiet accompaniment mute toggle silences second hand, and unified View menu switches Single / Sheet / Fullscreen Piano Roll',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1180, 820));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final soundfont = _RecordingSoundfont()..soundfontEnabled = true;
        final controller = PracticeController(soundfont: soundfont)
          ..piece = MxlParser.parse(
            Uint8List.fromList(utf8.encode(_eightMeasurePianoXml())),
            'eight.xml',
          );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();
        final preferences = StudioScope.of(
          tester.element(find.byType(MelodyLearnHome)),
        );

        // In Both Hands mode, the accompaniment mute button is hidden (zero clutter).
        expect(
          find.byKey(const ValueKey('accompaniment-sound-toggle')),
          findsNothing,
        );

        // Switch to Right Hand: quiet accompaniment mute button appears.
        controller.setHandSelection(HandSelection.right);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('accompaniment-sound-toggle')),
          findsOneWidget,
        );

        // Mute the other hand and verify solving RH C4 (60) does NOT play LH C3 (48)!
        await tester.tap(
          find.byKey(const ValueKey('accompaniment-sound-toggle')),
        );
        await tester.pumpAndSettle();
        expect(controller.accompanimentEnabled, isFalse);

        soundfont.calls.clear();
        controller.pressNote(60);
        controller.releaseNote(60);
        await tester.pumpAndSettle();
        expect(soundfont.calls, contains('on 60'));
        expect(soundfont.calls, isNot(contains('on 48')));

        // 1. Uncheck Notes (1 line) and check Piano Roll -> Piano Roll takes full upper space.
        await tester.tap(find.byKey(const ValueKey('view-menu-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('menu-score-single')));
        await tester.pumpAndSettle();
        expect(preferences.scoreViewMode, ScoreViewMode.off);
        expect(preferences.pianoRollVisible, isFalse);
        expect(
          find.byKey(const ValueKey('empty-upper-workspace')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('view-menu-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('menu-toggle-piano-roll')));
        await tester.pumpAndSettle();
        expect(preferences.scoreViewMode, ScoreViewMode.off);
        expect(preferences.pianoRollVisible, isTrue);
        expect(find.byType(MusicNotationScoreView), findsNothing);
        expect(
          find.byKey(const ValueKey('piano-roll-fullscreen-view')),
          findsOneWidget,
        );

        // 2. Check Notes (2 lines) -> Piano Roll disappears automatically!
        await tester.tap(find.byKey(const ValueKey('view-menu-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('menu-toggle-sheet-view')));
        await tester.pumpAndSettle();
        expect(preferences.sheetView, isTrue);
        expect(preferences.pianoRollVisible, isFalse);
        expect(find.byType(MusicNotationScoreView), findsOneWidget);
        expect(
          find.byKey(const ValueKey('piano-roll-fullscreen-view')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('piano-roll-view')), findsNothing);

        // 3. Uncheck Notes (2 lines) and check Piano Roll -> Piano Roll takes full space.
        await tester.tap(find.byKey(const ValueKey('view-menu-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('menu-toggle-sheet-view')));
        await tester.pumpAndSettle();
        expect(preferences.scoreViewMode, ScoreViewMode.off);
        expect(
          find.byKey(const ValueKey('empty-upper-workspace')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('view-menu-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('menu-toggle-piano-roll')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('piano-roll-fullscreen-view')),
          findsOneWidget,
        );

        // 4. Turn off Piano Roll too -> calm empty space (nothing forced back on!).
        await tester.tap(find.byKey(const ValueKey('view-menu-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('menu-toggle-piano-roll')));
        await tester.pumpAndSettle();
        expect(preferences.scoreViewMode, ScoreViewMode.off);
        expect(preferences.pianoRollVisible, isFalse);
        expect(
          find.byKey(const ValueKey('empty-upper-workspace')),
          findsOneWidget,
        );

        // 5. Re-enable Notes (1 line) + Piano Roll -> split score + lookahead strip!
        preferences.toggleSingleLineScore();
        preferences.togglePianoRoll();
        preferences.setKeyboardVisible(false);
        await tester.pumpAndSettle();
        expect(find.byType(MusicNotationScoreView), findsOneWidget);
        expect(find.byKey(const ValueKey('piano-roll-view')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Right-hand Open/Settings/Focus order never swaps, Focus is text-only far-right, window shrink clamps bar count, and canvas drags sync two-way',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1600, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = PracticeController(
          soundfont: _RecordingSoundfont(),
        )
          ..piece = MxlParser.parse(
            Uint8List.fromList(utf8.encode(_eightMeasurePianoXml())),
            'eight.xml',
          );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
        );
        await tester.pumpAndSettle();
        final preferences = StudioScope.of(
          tester.element(find.byType(MelodyLearnHome)),
        );

        // Verify normal-mode right-hand order: Open < Settings < Focus (text-only, no Icon inside).
        final openNormalX = tester.getCenter(find.byTooltip(L10n.openScore)).dx;
        final settingsNormalX = tester
            .getCenter(find.byTooltip(L10n.settings))
            .dx;
        final enterFocusBtn = find.byKey(const ValueKey('enter-focus'));
        final focusNormalX = tester.getCenter(enterFocusBtn).dx;
        expect(openNormalX, lessThan(settingsNormalX));
        expect(settingsNormalX, lessThan(focusNormalX));
        expect(
          find.descendant(of: enterFocusBtn, matching: find.byType(Icon)),
          findsNothing,
        );

        // Enter Focus mode and verify identical right-hand order: Open < Settings < Focus (text-only).
        await tester.tap(enterFocusBtn);
        await tester.pumpAndSettle();
        expect(preferences.focusMode, isTrue);
        final openFocusX = tester.getCenter(find.byTooltip(L10n.openScore)).dx;
        final settingsFocusX = tester
            .getCenter(find.byTooltip(L10n.settings))
            .dx;
        final exitFocusBtn = find.byKey(const ValueKey('exit-focus'));
        final focusActiveX = tester.getCenter(exitFocusBtn).dx;
        expect(openFocusX, lessThan(settingsFocusX));
        expect(settingsFocusX, lessThan(focusActiveX));
        expect(
          find.descendant(of: exitFocusBtn, matching: find.byType(Icon)),
          findsNothing,
        );
        await tester.tap(exitFocusBtn);
        await tester.pumpAndSettle();

        // 1-line horizontal canvas drag syncs eventIndex forward!
        controller.setVisibleMeasures(2);
        await tester.pumpAndSettle();
        expect(controller.eventIndex, 0);
        await tester.drag(
          find.byKey(const ValueKey('score-horizontal-drag-surface')),
          const Offset(-420, 0),
        );
        await tester.pumpAndSettle();
        expect(controller.eventIndex, greaterThan(0));

        // Wide window allows selecting 8 bars per line; 2-line mode fits exact width with 0 horizontal scroll.
        controller.seekToEvent(0);
        controller.setVisibleMeasures(8, maxMeasures: 10);
        preferences.toggleTwoLineScore();
        await tester.pumpAndSettle();
        expect(controller.visibleMeasureCount, 8);
        final horizScrollables = tester.widgetList<SingleChildScrollView>(
          find.descendant(
            of: find.byType(MusicNotationScoreView),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is SingleChildScrollView &&
                  w.scrollDirection == Axis.horizontal,
            ),
          ),
        );
        for (final s in horizScrollables) {
          expect(s.controller!.position.maxScrollExtent, 0.0);
        }

        // Shrink window to 800x600 -> visibleMeasureCount clamps down to max reasonable (4)!
        await tester.binding.setSurfaceSize(const Size(800, 600));
        await tester.pumpAndSettle();
        expect(controller.visibleMeasureCount, lessThanOrEqualTo(4));

        // Vertical drag on 2-line score (8 measures / <=4 per row => >=2 rows; set 2 per row => 4 rows) syncs eventIndex!
        controller.setVisibleMeasures(2);
        controller.seekToEvent(0);
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const ValueKey('score-vertical-drag-surface')),
          const Offset(0, -260),
        );
        await tester.pumpAndSettle();
        expect(controller.eventIndex, greaterThan(0));

        // Fullscreen Piano Roll 2D drag: vertical scrubs eventIndex, horizontal scrolls PianoKeyboard!
        controller.seekToEvent(0);
        preferences.togglePianoRoll();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('piano-roll-fullscreen-view')),
          findsOneWidget,
        );
        final kbScrollBefore = tester
            .widget<PianoKeyboard>(find.byType(PianoKeyboard))
            .scrollController!
            .offset;
        await tester.drag(
          find.byKey(const ValueKey('piano-roll-fullscreen-view')),
          const Offset(-160, 140),
        );
        await tester.pumpAndSettle();
        final kbScrollAfter = tester
            .widget<PianoKeyboard>(find.byType(PianoKeyboard))
            .scrollController!
            .offset;
        expect(kbScrollAfter, greaterThan(kbScrollBefore));
        expect(controller.eventIndex, greaterThan(0));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
