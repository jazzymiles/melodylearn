import 'dart:math' as math;

enum PracticeMode { wait, play }

enum HandSelection { both, right, left }

enum StudioWorkspace { scores, trainer }

enum MidiTrackRole { autoSplit, rightHand, leftHand, backing, muted }

class MidiTrackSummary {
  const MidiTrackSummary({
    required this.trackIndex,
    required this.name,
    required this.channel,
    required this.program,
    required this.noteCount,
    required this.minMidi,
    required this.maxMidi,
    required this.medianMidi,
  });

  final int trackIndex;
  final String name;
  final int channel;
  final int program;
  final int noteCount;
  final int minMidi;
  final int maxMidi;
  final int medianMidi;

  bool get isPercussion => channel == 9;
}

class MidiImportConfig {
  const MidiImportConfig({
    this.splitPointMidi = 60,
    this.backingEnabled = true,
    this.trackRoles = const {},
  });

  final int splitPointMidi;
  final bool backingEnabled;
  final Map<int, MidiTrackRole> trackRoles;

  MidiImportConfig copyWith({
    int? splitPointMidi,
    bool? backingEnabled,
    Map<int, MidiTrackRole>? trackRoles,
  }) => MidiImportConfig(
    splitPointMidi: (splitPointMidi ?? this.splitPointMidi).clamp(36, 84),
    backingEnabled: backingEnabled ?? this.backingEnabled,
    trackRoles: trackRoles ?? this.trackRoles,
  );
}

class BackingMidiNote {
  const BackingMidiNote({
    required this.tick,
    required this.durationDivisions,
    required this.midi,
    required this.velocity,
    required this.program,
    required this.isPercussion,
    required this.measureIndex,
  });

  final int tick;
  final int durationDivisions;
  final int midi;
  final int velocity;
  final int program;
  final bool isPercussion;
  final int measureIndex;
}

class MidiScoreMetadata {
  const MidiScoreMetadata({
    required this.tracks,
    required this.config,
  });

  final List<MidiTrackSummary> tracks;
  final MidiImportConfig config;

  bool get hasBackingTracks =>
      config.trackRoles.values.any((role) => role == MidiTrackRole.backing);
}

class ScorePartSummary {
  const ScorePartSummary({
    required this.id,
    required this.name,
    this.instrumentName,
    this.midiProgram,
    this.staves = 1,
    this.noteCount = 0,
  });

  final String id;
  final String name;
  final String? instrumentName;
  final int? midiProgram;
  final int staves;
  final int noteCount;
}

class Piece {
  Piece({
    required this.title,
    required this.rawXml,
    required this.divisions,
    required this.fifths,
    required this.timeSignature,
    required this.tempo,
    required this.events,
    required this.measures,
    required this.scoreMeasures,
    this.composer,
    this.tempoChanges = const [],
    this.gracesByStepTick = const {},
    this.totalTicks = 0,
    this.backingNotes = const [],
    this.midiMetadata,
    this.availableParts = const [],
    this.selectedPartId,
  });

  final String title;
  final String? composer;
  final String rawXml;
  final int divisions;
  final int fifths;
  final String timeSignature;
  final int? tempo;
  final List<PracticeEvent> events;
  final List<MeasureInfo> measures;
  final List<ScoreMeasure> scoreMeasures;
  final List<TempoChange> tempoChanges;

  /// Explicitly timed grace notes during each interval between practice attacks.
  final Map<int, List<PlaybackGrace>> gracesByStepTick;
  final int totalTicks;
  final List<BackingMidiNote> backingNotes;
  final MidiScoreMetadata? midiMetadata;
  final List<ScorePartSummary> availableParts;
  final String? selectedPartId;

  String? get printedTimeSignature =>
      scoreMeasures.firstOrNull?.showTimeSignature == false
      ? null
      : timeSignature;

  double secondsBetween(int from, int to, {double tempoScale = 1}) {
    if (to <= from) return 0;
    var bpm = (tempo ?? 72).toDouble();
    var cursor = from;
    var seconds = 0.0;
    for (final change in tempoChanges) {
      if (change.tick <= from) {
        bpm = change.bpm.toDouble();
        continue;
      }
      if (change.tick >= to) break;
      seconds += (change.tick - cursor) / divisions * 60 / bpm / tempoScale;
      cursor = change.tick;
      bpm = change.bpm.toDouble();
    }
    return seconds + (to - cursor) / divisions * 60 / bpm / tempoScale;
  }

  int measureIndexForEvent(int eventIndex) {
    if (events.isEmpty) return 0;
    return events[eventIndex.clamp(0, events.length - 1)].measureIndex;
  }
}

/// Engraving data preserved from MusicXML independently of practice events.
class ScoreMeasure {
  ScoreMeasure({
    required this.number,
    required this.index,
    required this.startTick,
    required this.endTick,
    required this.divisions,
    required this.fifths,
    required this.timeSignature,
    required this.elements,
    this.playbackGraces = const [],
    this.showTimeSignature = true,
    this.showEndBarline = true,
    this.repeatStart = false,
    this.repeatTimes = 0,
    this.endingNumbers = const {},
  });

  final String number;
  final int index;
  final int startTick;
  final int endTick;
  final int divisions;
  final int fifths;
  final String timeSignature;
  final List<ScoreElement> elements;
  final List<PlaybackGrace> playbackGraces;
  final bool showTimeSignature;
  final bool showEndBarline;
  final bool repeatStart;
  final int repeatTimes;
  final Set<int> endingNumbers;
}

class ScoreElement {
  ScoreElement({
    required this.tick,
    required this.durationDivisions,
    required this.staff,
    required this.voice,
    required this.isRest,
    required this.isMeasureRest,
    required this.type,
    required this.dots,
    required this.notes,
    required this.tieStart,
    required this.tieStop,
    required this.beams,
    required this.tupletActual,
    required this.tupletNormal,
    this.isGrace = false,
    this.graceSlash = false,
  });

  final int tick;
  final int durationDivisions;
  final int staff;
  final String voice;
  final bool isRest;
  final bool isMeasureRest;

  /// Grace notes remain in the score without becoming required MIDI attacks.
  final bool isGrace;
  final bool graceSlash;
  final String? type;
  final int dots;
  final List<NoteDetail> notes;
  final bool tieStart;
  final bool tieStop;
  final List<BeamInfo> beams;
  final int? tupletActual;
  final int? tupletNormal;
}

typedef PlaybackGrace = ({int tick, int endTick, NoteDetail note});

class BeamInfo {
  const BeamInfo({required this.number, required this.value});

  final int number;
  final String value;
}

class MeasureInfo {
  MeasureInfo({
    required this.number,
    required this.index,
    required this.startTick,
    required this.endTick,
    required this.width,
  });

  final String number;
  final int index;
  final int startTick;
  final int endTick;
  final double width;

  double get leftPadding => math.min(24, width * 0.08);
}

class PracticeEvent {
  PracticeEvent({
    required this.tick,
    required this.durationDivisions,
    required this.noteDetails,
    required this.measureIndex,
    int? sourceTick,
  }) : sourceTick = sourceTick ?? tick;

  final int tick;
  final int sourceTick;
  final int durationDivisions;
  final List<NoteDetail> noteDetails;
  final int measureIndex;

  List<int> get notes => noteDetails.map((note) => note.midi).toSet().toList();
  String get measureNumber =>
      noteDetails.isEmpty ? '' : noteDetails.first.measureNumber;
}

class NoteDetail {
  NoteDetail({
    required this.midi,
    this.step,
    this.explicitAccidental = false,
    this.alter = 0,
    this.octave,
    required this.staff,
    required this.voice,
    required this.durationDivisions,
    required this.defaultX,
    required this.defaultY,
    required this.staffOffset,
    required this.type,
    required this.accidental,
    required this.dots,
    required this.tieStart,
    required this.tieStop,
    required this.beams,
    required this.tupletActual,
    required this.tupletNormal,
    required this.measureIndex,
    required this.measureNumber,
    this.fingering,
  });

  final int midi;
  final String? step;
  final bool explicitAccidental;
  final int alter;
  final int? octave;
  final String? fingering;

  NoteDetail withDuration(int duration) => NoteDetail(
    midi: midi,
    explicitAccidental: explicitAccidental,
    step: step,
    alter: alter,
    octave: octave,
    fingering: fingering,
    staff: staff,
    voice: voice,
    durationDivisions: duration,
    defaultX: defaultX,
    defaultY: defaultY,
    staffOffset: staffOffset,
    type: type,
    accidental: accidental,
    dots: dots,
    tieStart: tieStart,
    tieStop: tieStop,
    beams: beams,
    tupletActual: tupletActual,
    tupletNormal: tupletNormal,
    measureIndex: measureIndex,
    measureNumber: measureNumber,
  );

  final int staff;
  final String voice;
  final int durationDivisions;
  final double? defaultX;
  final double? defaultY;
  final int staffOffset;
  final String? type;
  final String? accidental;
  final int dots;
  final bool tieStart;
  final bool tieStop;
  final List<BeamInfo> beams;
  final int? tupletActual;
  final int? tupletNormal;
  final int measureIndex;
  final String measureNumber;
}

class TempoChange {
  const TempoChange(this.tick, this.bpm);
  final int tick;
  final int bpm;
}
