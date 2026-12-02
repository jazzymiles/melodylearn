import 'package:flutter/widgets.dart';
import 'package:flutter_music_notation/flutter_music_notation.dart'
    show NotationStyle;
import 'l10n_messages.dart';

class L10n {
  static const supportedLocales = [
    Locale('en'),
    Locale('ru'),
    Locale('it'),
    Locale('fr'),
    Locale('de'),
    Locale('es'),
  ];

  /// Use the first supported system language, including regional variants.
  /// English is the fallback when none of the preferred languages is supported.
  static Locale resolveLocales(
    List<Locale>? locales,
    Iterable<Locale> supported,
  ) {
    for (final preferred in locales ?? const <Locale>[]) {
      for (final locale in supported) {
        if (preferred.languageCode.toLowerCase() == locale.languageCode) {
          return locale;
        }
      }
    }
    return const Locale('en');
  }

  static String get languageCode {
    try {
      return resolveLocales(
        WidgetsBinding.instance.platformDispatcher.locales,
        supportedLocales,
      ).languageCode;
    } catch (_) {
      return 'en';
    }
  }

  static String _text(String key, [Map<String, Object> arguments = const {}]) {
    final template = localizedMessages[languageCode]![key]!;
    // Replace once so braces inside filenames, device names and errors stay literal.
    return template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      return arguments[match[1]]?.toString() ?? match[0]!;
    });
  }

  static String get loadMxl => _text('loadMxl');
  static String get openMxl => _text('openMxl');
  static String get waitMode => _text('waitMode');
  static String get playMode => _text('playMode');
  static String get updateMidi => _text('updateMidi');
  static String get hideHints => _text('hideHints');
  static String get showHints => _text('showHints');
  static String get fewerMeasures => _text('fewerMeasures');
  static String get moreMeasures => _text('moreMeasures');
  static String get selectSf2 => _text('selectSf2');
  static String midiFailed(Object error) =>
      _text('midiFailed', {'error': error});
  static String midiConnected(String deviceName) =>
      _text('midiConnected', {'deviceName': deviceName});
  static String opened(String title) => _text('opened', {'title': title});
  static String failedToOpenExample(Object error) =>
      _text('failedToOpenExample', {'error': error});
  static String failedToReadFile(Object error) =>
      _text('failedToReadFile', {'error': error});
  static String soundfontSelected(String filename) =>
      _text('soundfontSelected', {'filename': filename});
  static String loadingSoundfont() => _text('loadingSoundfont');
  static String pianoSoundfontOn() => _text('pianoSoundfontOn');
  static String soundfontLoadFailed(Object error) =>
      _text('soundfontLoadFailed', {'error': error});
  static String sf2TooSmall(String path) =>
      _text('sf2TooSmall', {'path': path});
  static String notSf2(String path) => _text('notSf2', {'path': path});
  static String doneMelodyFinished() => _text('doneMelodyFinished');
  static String playbackFinished() => _text('playbackFinished');
  static String noMusicXmlInMxl() => _text('noMusicXmlInMxl');
  static String get encryptedMxl => _text('encryptedMxl');
  static String measuresCount(int count) =>
      _text('measuresCount', {'count': count});
  static String done() => _text('done');
  static String get settings => _text('settings');
  static String get closeSettings => _text('closeSettings');
  static String get changesApplyImmediately => _text('changesApplyImmediately');
  static String get sound => _text('sound');
  static String get appearance => _text('appearance');
  static String get soundOff => _text('soundOff');
  static String get soundOn => _text('soundOn');
  static String get soundError => _text('soundError');
  static String get unsupportedPitch => _text('unsupportedPitch');
  static String get instrumentSound => _text('instrumentSound');
  static String get pianoSound => _text('pianoSound');
  static String get forKeysAndPlayback => _text('forKeysAndPlayback');
  static String get noSoundfontSelected => _text('noSoundfontSelected');
  static String get readyToPlay => _text('readyToPlay');
  static String get soundLibrary => _text('soundLibrary');
  static String get chooseSoundfont => _text('chooseSoundfont');
  static String get externalSoundLibraries => _text('externalSoundLibraries');
  static String get keyboardConnection => _text('keyboardConnection');
  static String get inputDevice => _text('inputDevice');
  static String get noDevicesFound => _text('noDevicesFound');
  static String get selectKeyboard => _text('selectKeyboard');
  static String get noExternalKeyboard => _text('noExternalKeyboard');
  static String get playOnScreen => _text('playOnScreen');
  static String get midiConnectedStatus => _text('midiConnectedStatus');
  static String get midiOutput => _text('midiOutput');
  static String get dawInputHint => _text('dawInputHint');
  static String get midiOutputUnavailable => _text('midiOutputUnavailable');
  static String get refreshDevices => _text('refreshDevices');
  static String get yourSpace => _text('yourSpace');
  static String get theme => _text('theme');
  static String get focusMode => _text('focusMode');
  static String get moreSpaceForScore => _text('moreSpaceForScore');
  static String get onScreenKeyboard => _text('onScreenKeyboard');
  static String get showWhilePlaying => _text('showWhilePlaying');
  static String get systemTheme => _text('systemTheme');
  static String get lightTheme => _text('lightTheme');
  static String get darkTheme => _text('darkTheme');
  static String get keys88 => _text('keys88');
  static String get hints => _text('hints');
  static String get fitAllKeys => _text('fitAllKeys');
  static String get fit88 => _text('fit88');
  static String get smallerKeys => _text('smallerKeys');
  static String get largerKeys => _text('largerKeys');
  static String get collapseKeyboard => _text('collapseKeyboard');
  static String get expandKeyboard => _text('expandKeyboard');
  static String get keyboardRange => _text('keyboardRange');
  static String get openScore => _text('openScore');
  static String get focus => _text('focus');
  static String get timeForMusic => _text('timeForMusic');
  static String get exitFocus => _text('exitFocus');
  static String get visibleMeasures => _text('visibleMeasures');
  static String get oneMoreMeasure => _text('oneMoreMeasure');
  static String measurePosition(int current, int total) =>
      _text('measurePosition', {'current': current, 'total': total});
  static String notePosition(int current, int total) =>
      _text('notePosition', {'current': current, 'total': total});
  static String get pieceCompleted => _text('pieceCompleted');
  static String get keyboardReady => _text('keyboardReady');
  static String get paused => _text('paused');
  static String get listening => _text('listening');
  static String get playAtYourOwnPace => _text('playAtYourOwnPace');
  static String get loadingSound => _text('loadingSound');
  static String get midiSettings => _text('midiSettings');
  static String get soundSettings => _text('soundSettings');
  static String get spaceShortcut => _text('spaceShortcut');
  static String get openScoreToStart => _text('openScoreToStart');
  static String get open => _text('open');
  static String get dismissMessage => _text('dismissMessage');
  static String get whatShallWePlay => _text('whatShallWePlay');
  static String get close => _text('close');
  static String get openAScore => _text('openAScore');
  static String get includedScores => _text('includedScores');
  static String get practice => _text('practice');
  static String get listen => _text('listen');
  static String get backToBeginning => _text('backToBeginning');
  static String get pause => _text('pause');
  static String get tempo => _text('tempo');
  static String get play => _text('play');
  static String get playNotes => _text('playNotes');
  static String majorMinor(String major, String minor) =>
      _text('majorMinor', {'major': major, 'minor': minor});
  static String fifths(int count) => _text('fifths', {'count': count});
  static String get invalidDivisions => _text('invalidDivisions');
  static String get invalidDuration => _text('invalidDuration');
  static String get invalidBackup => _text('invalidBackup');
  static String get tooManyRepeats => _text('tooManyRepeats');
  static String get soundfontCancelled => _text('soundfontCancelled');
  static String get bothHands => _text('bothHands');
  static String get rightHand => _text('rightHand');
  static String get leftHand => _text('leftHand');
  static String get bothHandsShort => _text('bothHandsShort');
  static String get rightHandShort => _text('rightHandShort');
  static String get leftHandShort => _text('leftHandShort');
  static String get noNotesForHand => _text('noNotesForHand');
  static String get metronome => _text('metronome');
  static String get countIn => _text('countIn');
  static String countInBeat(int beat, int total) =>
      _text('countInBeat', {'beat': beat, 'total': total});
  static String get macKeyboard => _text('macKeyboard');
  static String macKeyboardHint(int octave) =>
      _text('macKeyboardHint', {'octave': octave});
  static String get loopAb => _text('loopAb');
  static String loopSingleMeasure(int measure) =>
      _text('loopSingleMeasure', {'measure': measure});
  static String loopRange(int start, int end) =>
      _text('loopRange', {'start': start, 'end': end});
  static String loopHardSection(String bars) =>
      _text('loopHardSection', {'bars': bars});
  static String get clearLoop => _text('clearLoop');
  static String missedNote(String played) =>
      _text('missedNote', {'played': played});
  static String measureClean(int measure) =>
      _text('measureClean', {'measure': measure});
  static String measureMistakesCount(int measure, int count) =>
      _text('measureMistakesCount', {'measure': measure, 'count': count});
  static String completionSummary(int bpm, int clean, int total) =>
      _text('completionSummary', {'bpm': bpm, 'clean': clean, 'total': total});
  static String drillMeasure(int measure) =>
      _text('drillMeasure', {'measure': measure});
  static String playFasterBpm(int bpm) =>
      _text('playFasterBpm', {'bpm': bpm});
  static String get playAgain => _text('playAgain');

  // Sight-reading trainer (NoteLearn integration)
  static String get scoresWorkspace => _text('scoresWorkspace');
  static String get sightReadingWorkspace => _text('sightReadingWorkspace');
  static String get sightReadingSubtitle => _text('sightReadingSubtitle');
  static String get clefLabel => _text('clefLabel');
  static String get clefTreble => _text('clefTreble');
  static String get clefBass => _text('clefBass');
  static String get clefAlto => _text('clefAlto');
  static String get clefTenor => _text('clefTenor');
  static String get keySignatureLabel => _text('keySignatureLabel');
  static String get presetFirstNotes => _text('presetFirstNotes');
  static String get presetFirstNotesHint => _text('presetFirstNotesHint');
  static String get presetTrebleStaff => _text('presetTrebleStaff');
  static String get presetTrebleStaffHint => _text('presetTrebleStaffHint');
  static String get presetBassStaff => _text('presetBassStaff');
  static String get presetBassStaffHint => _text('presetBassStaffHint');
  static String get customExercise => _text('customExercise');
  static String get exerciseSettings => _text('exerciseSettings');
  static String get readyExercises => _text('readyExercises');
  static String get ledgerLinesBelow => _text('ledgerLinesBelow');
  static String get ledgerLinesAbove => _text('ledgerLinesAbove');
  static String notesRangeLabel(String low, String high) =>
      _text('notesRangeLabel', {'low': low, 'high': high});
  static String get noteNamingSystem => _text('noteNamingSystem');
  static String get notationRussian => _text('notationRussian');
  static String get notationEnglish => _text('notationEnglish');
  static String get notationGerman => _text('notationGerman');
  static String get notationSolfege => _text('notationSolfege');
  static String get notationNumeric => _text('notationNumeric');
  static String get keyLabelsMode => _text('keyLabelsMode');
  static String get keyLabelsAll => _text('keyLabelsAll');
  static String get keyLabelsCOnly => _text('keyLabelsCOnly');
  static String get keyLabelsHide => _text('keyLabelsHide');
  static String get validationAnyOctave => _text('validationAnyOctave');
  static String get validationExact => _text('validationExact');
  static String get validationCalibrated => _text('validationCalibrated');
  static String get calibrateRange => _text('calibrateRange');
  static String get clearCalibratedRange => _text('clearCalibratedRange');
  static String get pressLowestKeyPrompt => _text('pressLowestKeyPrompt');
  static String get pressHighestKeyPrompt => _text('pressHighestKeyPrompt');
  static String get cancelAction => _text('cancelAction');
  static String get revealAnswer => _text('revealAnswer');
  static String get hideAnswer => _text('hideAnswer');
  static String get nextNote => _text('nextNote');
  static String get autoAdvance => _text('autoAdvance');
  static String get manualAdvance => _text('manualAdvance');
  static String advanceDelaySeconds(String value) =>
      _text('advanceDelaySeconds', {'value': value});
  static String get immediately => _text('immediately');
  static String get trainerPromptPlay => _text('trainerPromptPlay');
  static String trainerCorrect(String note) =>
      _text('trainerCorrect', {'note': note});
  static String trainerWrong(String note) =>
      _text('trainerWrong', {'note': note});
  static String trainerWrongOctaveHigher(String note) =>
      _text('trainerWrongOctaveHigher', {'note': note});
  static String trainerWrongOctaveLower(String note) =>
      _text('trainerWrongOctaveLower', {'note': note});
  static String trainerWrongKeySig(String note) =>
      _text('trainerWrongKeySig', {'note': note});
  static String trainerStreakStats(int streak, int accuracy) =>
      _text('trainerStreakStats', {'streak': streak, 'accuracy': accuracy});
  static String get trainerNoPlayableNotes => _text('trainerNoPlayableNotes');

  // Step 1: Recent scores, Loop ladder, Flow mode, Hands-free MIDI
  static String get recentScores => _text('recentScores');
  static String recentScoreMeta(int measure, int bpm) =>
      _text('recentScoreMeta', {'measure': measure, 'bpm': bpm});
  static String get removeFromRecent => _text('removeFromRecent');
  static String get loopSettings => _text('loopSettings');
  static String get loopStartLabel => _text('loopStartLabel');
  static String get loopEndLabel => _text('loopEndLabel');
  static String get loopDragHint => _text('loopDragHint');
  static String get tempoLadder => _text('tempoLadder');
  static String tempoLadderCaption(int step, int passes) =>
      _text('tempoLadderCaption', {'step': step, 'passes': passes});
  static String tempoLadderSteppedUp(int step, int bpm) =>
      _text('tempoLadderSteppedUp', {'step': step, 'bpm': bpm});
  static String get flowPractice => _text('flowPractice');
  static String flowPracticeActive(int bpm) =>
      _text('flowPracticeActive', {'bpm': bpm});
  static String get handsFreeMidi => _text('handsFreeMidi');
  static String get midiCommandKey => _text('midiCommandKey');
  static String midiCommandKeyHint(String note) =>
      _text('midiCommandKeyHint', {'note': note});
  static String get midiPickKey => _text('midiPickKey');
  static String get midiPressAnyKey => _text('midiPressAnyKey');
  static String get midiResetAutoKey => _text('midiResetAutoKey');
  static String get midiControllerShortcuts => _text('midiControllerShortcuts');
  static String get midiLearnAssign => _text('midiLearnAssign');
  static String get midiLearnListening => _text('midiLearnListening');
  static String get midiClearBinding => _text('midiClearBinding');
  static String get cmdRestart => _text('cmdRestart');
  static String get cmdSlower => _text('cmdSlower');
  static String get cmdFaster => _text('cmdFaster');
  static String get cmdListenToggle => _text('cmdListenToggle');
  static String get cmdHandCycle => _text('cmdHandCycle');
  static String get cmdLoopToggle => _text('cmdLoopToggle');
  static String get cmdMetronomeToggle => _text('cmdMetronomeToggle');
  static String midiCommandOverlayBanner(String note) =>
      _text('midiCommandOverlayBanner', {'note': note});

  // Steps 2 & 3: MIDI import/arrangement, GM presets, Piano Roll, Trainer 2.0
  static String get midiArrangement => _text('midiArrangement');
  static String get splitPointLabel => _text('splitPointLabel');
  static String get backingBand => _text('backingBand');
  static String get midiTracksHeader => _text('midiTracksHeader');
  static String get roleAutoSplit => _text('roleAutoSplit');
  static String get roleRightHand => _text('roleRightHand');
  static String get roleLeftHand => _text('roleLeftHand');
  static String get roleBacking => _text('roleBacking');
  static String get roleMuted => _text('roleMuted');
  static String get instrumentPreset => _text('instrumentPreset');
  static String gmPresetName(int program) => switch (program) {
    0 => _text('presetGrandPiano'),
    1 => _text('presetBrightPiano'),
    4 => _text('presetElectricPiano'),
    5 => _text('presetChorusedEp'),
    6 => _text('presetHarpsichord'),
    10 => _text('presetMusicBox'),
    11 => _text('presetVibraphone'),
    19 => _text('presetChurchOrgan'),
    24 => _text('presetNylonGuitar'),
    48 => _text('presetStrings'),
    _ => 'GM ${program + 1}',
  };
  static String get pianoRollView => _text('pianoRollView');
  static String get pianoRollCaption => _text('pianoRollCaption');
  static String get clefGrandStaff => _text('clefGrandStaff');
  static String get presetGrandStaff => _text('presetGrandStaff');
  static String get presetGrandStaffHint => _text('presetGrandStaffHint');
  static String get trainerModeLabel => _text('trainerModeLabel');
  static String get trainerModeNotes => _text('trainerModeNotes');
  static String get trainerModeIntervals => _text('trainerModeIntervals');
  static String get trainerModeChords => _text('trainerModeChords');
  static String get trainerAdaptiveMode => _text('trainerAdaptiveMode');
  static String get trainerAdaptiveCaption => _text('trainerAdaptiveCaption');
  static String get trainerPromptChord => _text('trainerPromptChord');

  // Wave 2: Chord HUD, Fingering, Part selector, Multi-system Sheet View
  static String chordDetected(String chord) =>
      _text('chordDetected', {'chord': chord});
  static String get showFingering => _text('showFingering');
  static String get sheetView => _text('sheetView');
  static String get sheetViewCaption => _text('sheetViewCaption');
  static String get scorePartSelector => _text('scorePartSelector');
  static String get chooseScorePart => _text('chooseScorePart');
  static String get viewMenu => _text('viewMenu');
  static String get scoreDisplayHeader => _text('scoreDisplayHeader');
  static String get scoreSingleLine => _text('scoreSingleLine');
  static String get scoreMultiLine => _text('scoreMultiLine');
  static String get scoreHidden => _text('scoreHidden');
  static String get measuresPerLine => _text('measuresPerLine');
  static String get accompanimentSound => _text('accompanimentSound');
  static String get accompanimentMuted => _text('accompanimentMuted');
  static String get musicFontHeader => _text('musicFontHeader');
  static String get musicFontCaption => _text('musicFontCaption');
  static String get musicFontVariantHeader => _text('musicFontVariantHeader');
  static String notationVariantName(NotationStyle style) => switch (style) {
    NotationStyle.bravura ||
    NotationStyle.petaluma ||
    NotationStyle.leland ||
    NotationStyle.notoMusic => _text('variantRegular'),
    NotationStyle.bravuraText ||
    NotationStyle.petalumaText ||
    NotationStyle.lelandText => _text('variantText'),
    NotationStyle.petalumaScript => _text('variantScript'),
    NotationStyle.gonville11 => _text('variantGonville11'),
    NotationStyle.gonville18 => _text('variantGonville18'),
    NotationStyle.gonville26 => _text('variantGonville26'),
    NotationStyle.gootville => _text('variantGootville'),
    NotationStyle.gootvilleText => _text('variantGootvilleText'),
    NotationStyle.symbola => _text('variantSymbolaV13'),
    NotationStyle.symbolaClassic => _text('variantSymbolaClassic'),
  };
}
