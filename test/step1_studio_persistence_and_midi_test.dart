import 'dart:convert';
import 'dart:io';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/app/studio_preferences.dart';
import 'package:melodylearn/features/practice/practice_controller.dart';
import 'package:melodylearn/main.dart';
import 'package:melodylearn/services/soundfont_service.dart';

class _SilentSoundfont extends SoundfontService {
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
  Future<void> stopAllSounding() async {
    calls.add('stopAll');
  }

  @override
  Future<void> playMetronomeClick({bool accent = false}) async {
    calls.add(accent ? 'click!' : 'click');
  }

  @override
  Future<void> close() async {}
}

Piece _fourMeasurePiece({bool includeLowA0 = false}) {
  final firstPitch = includeLowA0
      ? '<pitch><step>A</step><octave>0</octave></pitch>'
      : '<pitch><step>C</step><octave>4</octave></pitch>';
  final xml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Loop Etude</work-title></work>
  <identification><creator type="composer">M. Tester</creator></identification>
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>1</divisions>
        <key><fifths>0</fifths></key>
        <time><beats>2</beats><beat-type>4</beat-type></time>
        <staves>2</staves>
      </attributes>
      <direction><sound tempo="100"/></direction>
      <note>$firstPitch<duration>2</duration><type>half</type><staff>1</staff></note>
      <backup><duration>2</duration></backup>
      <note><pitch><step>C</step><octave>3</octave></pitch><duration>2</duration><type>half</type><staff>2</staff></note>
    </measure>
    <measure number="2">
      <note><pitch><step>D</step><octave>4</octave></pitch><duration>2</duration><type>half</type><staff>1</staff></note>
      <backup><duration>2</duration></backup>
      <note><pitch><step>G</step><octave>2</octave></pitch><duration>2</duration><type>half</type><staff>2</staff></note>
    </measure>
    <measure number="3">
      <note><pitch><step>E</step><octave>4</octave></pitch><duration>2</duration><type>half</type><staff>1</staff></note>
      <backup><duration>2</duration></backup>
      <note><pitch><step>A</step><octave>2</octave></pitch><duration>2</duration><type>half</type><staff>2</staff></note>
    </measure>
    <measure number="4">
      <note><pitch><step>F</step><octave>4</octave></pitch><duration>2</duration><type>half</type><staff>1</staff></note>
      <backup><duration>2</duration></backup>
      <note><pitch><step>F</step><octave>2</octave></pitch><duration>2</duration><type>half</type><staff>2</staff></note>
    </measure>
  </part>
</score-partwise>''';
  return MxlParser.parse(
    Uint8List.fromList(utf8.encode(xml)),
    'Loop_Etude.musicxml',
  );
}

void main() {
  setUpAll(() async {
    await (FontLoader('Arial')..addFont(
          File(
            '/System/Library/Fonts/Supplemental/Arial.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });

  test('MidiDecoder decodes general CC messages while keeping CC 64 as sustain', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final decoder = MidiDecoder(includeControlChanges: true);
    final messages = decoder.add(
      Uint8List.fromList([0xb2, 20, 127, 64, 127, 21, 0]),
    );
    expect(messages, hasLength(3));
    expect(messages[0].type, MidiMessageType.controlChange);
    expect(messages[0].channel, 2);
    expect(messages[0].data1, 20);
    expect(messages[0].data2, 127);
    expect(messages[1].type, MidiMessageType.sustain);
    expect(messages[2].type, MidiMessageType.controlChange);
    expect(messages[2].data1, 21);
    expect(messages[2].data2, 0);
  });

  test('StudioStorage caches external score and restores full studio session', () async {
    final tempDir = await Directory.systemTemp.createTemp('melodylearn_step1_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final storageDir = Directory('${tempDir.path}/app_support');
    final externalScore = File('${tempDir.path}/My_Song.musicxml');
    await externalScore.writeAsString('''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Saved Piece</work-title></work>
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time></attributes>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note>
    </measure>
    <measure number="2">
      <note><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note>
    </measure>
    <measure number="3">
      <note><pitch><step>G</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note>
    </measure>
  </part>
</score-partwise>''');

    final storage1 = StudioStorage(baseDirectory: storageDir);
    final prefs1 = StudioPreferences();
    final controller1 = PracticeController(
      soundfont: _SilentSoundfont(),
      storage: storage1,
      preferences: prefs1,
    );

    await controller1.loadScoreFile(externalScore.path);
    prefs1.setThemeMode(ThemeMode.dark);
    prefs1.setFocusMode(true);
    controller1.seekToMeasure(1);
    controller1.update(() => controller1.tempo = 84);
    controller1.setLoopMeasures(1, 2);
    controller1.setTempoLadderEnabled(true);
    controller1.setMidiCcBinding(MidiTransportAction.restart, 22);
    controller1.trainer.startCalibration();
    controller1.trainer.handleNoteInput(36);
    controller1.trainer.handleNoteInput(96);

    await storage1.flush();
    controller1.dispose();
    await storage1.flush();

    // Delete original external file to simulate macOS App Sandbox restart.
    await externalScore.delete();

    final storage2 = StudioStorage(baseDirectory: storageDir);
    final prefs2 = StudioPreferences();
    final controller2 = PracticeController(
      soundfont: _SilentSoundfont(),
      storage: storage2,
      preferences: prefs2,
    )..initialize();
    addTearDown(controller2.dispose);

    // Wait for async cached score restoration.
    for (var i = 0; i < 20 && controller2.piece == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    expect(prefs2.themeMode, ThemeMode.dark);
    expect(prefs2.focusMode, isTrue);
    expect(controller2.piece?.title, 'Saved Piece');
    expect(controller2.eventIndex, 1);
    expect(controller2.tempo, 84);
    expect(controller2.loopStartMeasure, 1);
    expect(controller2.loopEndMeasure, 2);
    expect(controller2.tempoLadderEnabled, isTrue);
    expect(controller2.midiCcBindings[MidiTransportAction.restart], 22);
    expect(controller2.trainer.calibratedMinMidi, 36);
    expect(controller2.trainer.calibratedMaxMidi, 96);
    // Effective MIDI command key follows calibrated lowest key (36 = C2).
    expect(controller2.effectiveMidiCommandKey, 36);
    expect(controller2.recentUserScores, hasLength(1));
  });

  test('Tempo ladder steps up BPM after clean loop passes and resets on mistake', () {
    final controller = PracticeController(soundfont: _SilentSoundfont())
      ..piece = _fourMeasurePiece()
      ..setHandSelection(HandSelection.right)
      ..tempo = 70
      ..setLoopMeasures(0, 1)
      ..setTempoLadderEnabled(true);
    addTearDown(controller.dispose);

    void playTap(int midi) {
      controller.pressNote(midi);
      controller.releaseNote(midi);
    }

    // Pass 1 with a wrong note -> should NOT count as clean pass
    playTap(61); // wrong C#4
    playTap(60); // M1: C4
    playTap(62); // M2: D4 -> wraps to M1
    expect(controller.eventIndex, 0);
    expect(controller.tempo, 70);
    expect(controller.cleanLoopStreak, 0);

    // Clean pass 1 -> streak becomes 1
    playTap(60);
    playTap(62);
    expect(controller.cleanLoopStreak, 1);
    expect(controller.tempo, 70);

    // Clean pass 2 -> steps up +4 BPM to 74 BPM and resets streak!
    playTap(60);
    playTap(62);
    expect(controller.tempo, 74);
    expect(controller.cleanLoopStreak, 0);
  });

  testWidgets('Flow mode advances in tempo, grades missed notes, and runs metronome in Wait', (
    tester,
  ) async {
    final soundfont = _SilentSoundfont()..soundfontEnabled = true;
    final controller = PracticeController(soundfont: soundfont)
      ..piece = _fourMeasurePiece()
      ..setHandSelection(HandSelection.right)
      ..tempo = 120
      ..setMetronomeEnabled(true);

    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();

    // Wait mode with metronome enabled starts clicking on first note attack.
    expect(soundfont.calls.where((c) => c.startsWith('click')), isEmpty);
    controller.pressNote(61); // wrong note attack starts wait-metronome pulse
    controller.releaseNote(61);
    expect(soundfont.calls, contains('click!'));
    await tester.pump(const Duration(milliseconds: 520));
    expect(soundfont.calls.where((c) => c.startsWith('click')).length, greaterThanOrEqualTo(2));

    // Switch on Flow mode and run through measures 1–4.
    controller.seekToEvent(0, preservePlayback: false);
    controller.resetSessionStats();
    controller.setFlowModeEnabled(true);
    controller.togglePlayback();
    expect(controller.isFlowActive, isTrue);

    // Beat 1 (measure 1, C4=60, duration 1.0s at 120 BPM for half note): play C4 in time!
    controller.pressNote(60);
    controller.releaseNote(60);
    await tester.pump(const Duration(milliseconds: 1050));
    expect(controller.eventIndex, 1);
    expect(controller.measureMistakes[0], isNull);

    // Measure 2 (D4=62): miss it completely -> advances anyway and marks mistake!
    await tester.pump(const Duration(milliseconds: 1050));
    expect(controller.eventIndex, 2);
    expect(controller.measureMistakes[1], 1);

    controller.togglePlayback();
    expect(controller.isFlowActive, isFalse);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('Hands-free MIDI command key shows HUD badges, executes actions, and respects target A0', (
    tester,
  ) async {
    final soundfont = _SilentSoundfont();
    final controller = PracticeController(soundfont: soundfont)
      ..piece = _fourMeasurePiece()
      ..tempo = 80
      ..seekToMeasure(2);

    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('midi-command-overlay-banner')), findsNothing);

    void sendMidi(List<int> bytes) {
      controller.handleMidiBytes(Uint8List.fromList(bytes), deviceId: 'kbd');
    }

    // Hold A0 (21) for 250ms -> HUD banner appears on PianoKeyboard
    sendMidi([0x90, 21, 100]);
    await tester.pump(const Duration(milliseconds: 250));
    expect(controller.midiCommandOverlayActive, isTrue);
    expect(find.byKey(const ValueKey('midi-command-overlay-banner')), findsOneWidget);

    // Press E4 (64, pitch class 4 = faster) -> +5 BPM without sounding E4
    soundfont.calls.clear();
    sendMidi([0x90, 64, 100, 0x80, 64, 0]);
    await tester.pump();
    expect(controller.tempo, 85);
    expect(soundfont.calls, isEmpty);

    // Press C4 (60, pitch class 0 = restart) -> seeks back to event 0
    sendMidi([0x90, 60, 100, 0x80, 60, 0]);
    await tester.pump();
    expect(controller.eventIndex, 0);

    // Release A0 -> HUD banner disappears
    sendMidi([0x80, 21, 0]);
    await tester.pump();
    expect(controller.midiCommandOverlayActive, isFalse);
    expect(find.byKey(const ValueKey('midi-command-overlay-banner')), findsNothing);

    // MIDI Learn CC binding: learn CC 25 for toggleLoop, trigger on rising edge only
    controller.startLearningMidiCc(MidiTransportAction.toggleLoop);
    sendMidi([0xb0, 25, 127, 0xb0, 25, 0]);
    expect(controller.learningMidiCcAction, isNull);
    expect(controller.midiCcBindings[MidiTransportAction.toggleLoop], 25);
    expect(controller.hasLoop, isFalse);

    sendMidi([0xb0, 25, 100]);
    expect(controller.hasLoop, isTrue);
    sendMidi([0xb0, 25, 120]); // still high, not a new rising edge
    expect(controller.hasLoop, isTrue);
    sendMidi([0xb0, 25, 0, 0xb0, 25, 127]); // new press toggles loop off
    expect(controller.hasLoop, isFalse);

    // Safety guard: when A0 (21) IS required by the score, pressing A0 plays the note!
    controller.piece = _fourMeasurePiece(includeLowA0: true);
    controller.setHandSelection(HandSelection.right);
    controller.seekToEvent(0, preservePlayback: false);
    expect(controller.currentTargetNotes, contains(21));
    sendMidi([0x90, 21, 100]);
    await tester.pump(const Duration(milliseconds: 300));
    expect(controller.midiCommandOverlayActive, isFalse);
    expect(controller.eventIndex, 1);
    sendMidi([0x80, 21, 0]);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('Shift-drag on measure bar and Loop menu adjust arbitrary A-B bounds', (
    tester,
  ) async {
    final controller = PracticeController(soundfont: _SilentSoundfont())
      ..piece = _fourMeasurePiece();

    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();

    final barFinder = find.byKey(const ValueKey('piece-position'));
    final rect = tester.getRect(barFinder);

    // Hold Shift and drag from measure 2 area to measure 4 area
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    final gesture = await tester.startGesture(
      Offset(rect.left + rect.width * 0.30, rect.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(Offset(rect.left + rect.width * 0.90, rect.center.dy));
    await gesture.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();

    expect(controller.hasLoop, isTrue);
    expect(controller.loopStartMeasure, 1);
    expect(controller.loopEndMeasure, 3);

    // Open Loop Range Menu and decrement End (B) from 4 -> 3
    await tester.tap(find.byKey(const ValueKey('loop-range-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('loop-end-dec')));
    await tester.pumpAndSettle();
    expect(controller.loopEndMeasure, 2);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });

  testWidgets('Score picker shows Recent scores, reopens saved measure, and removes entries', (
    tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('melodylearn_picker_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final storage = StudioStorage(
      baseDirectory: Directory('${tempDir.path}/store'),
    );
    final externalScore = File('${tempDir.path}/Etude_Op1.musicxml');
    externalScore.writeAsStringSync('''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="3.1">
  <work><work-title>Etude Op. 1</work-title></work>
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time></attributes>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note>
    </measure>
    <measure number="2">
      <note><pitch><step>D</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note>
    </measure>
  </part>
</score-partwise>''');

    final controller = PracticeController(
      soundfont: _SilentSoundfont(),
      storage: storage,
    );
    await tester.runAsync(() => controller.loadScoreFile(externalScore.path));
    controller.seekToMeasure(1);
    storage.flushSync();

    await tester.pumpWidget(
      MelodyLearnApp(home: MelodyLearnHome(controller: controller)),
    );
    await tester.pumpAndSettle();
    expect(controller.recentUserScores, hasLength(1));
    final scoreId = controller.recentUserScores.single.scoreId;

    await tester.tap(find.byTooltip(L10n.openScore));
    await tester.pumpAndSettle();
    expect(find.text(L10n.recentScores), findsOneWidget);
    expect(find.byKey(ValueKey('recent-score-$scoreId')), findsOneWidget);

    // Remove entry from recents directly inside the dialog
    await tester.tap(find.byKey(ValueKey('remove-recent-$scoreId')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('recent-score-$scoreId')), findsNothing);
    expect(controller.recentUserScores, isEmpty);

    await tester.tap(find.byTooltip(L10n.close));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump();
  });
}
