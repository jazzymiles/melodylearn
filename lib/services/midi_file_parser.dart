import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import '../models/piece.dart';

class _RawMidiNote {
  const _RawMidiNote({
    required this.startTick,
    required this.endTick,
    required this.midi,
    required this.velocity,
    required this.channel,
    required this.program,
    required this.trackIndex,
  });

  final int startTick;
  final int endTick;
  final int midi;
  final int velocity;
  final int channel;
  final int program;
  final int trackIndex;
}

class _RawTimeSig {
  const _RawTimeSig(this.tick, this.beats, this.beatType);
  final int tick;
  final int beats;
  final int beatType;
}

/// Parsed binary Standard MIDI File (Type 0 / Type 1) that can be rapidly
/// re-projected into a [Piece] whenever the user tweaks split point or track roles.
class ParsedMidiFile {
  const ParsedMidiFile._({
    required this.title,
    required this.sourceTpqn,
    required this.fifths,
    required this.tempoChanges,
    required List<_RawTimeSig> timeSignatures,
    required this.tracks,
    required List<_RawMidiNote> notes,
  }) : _timeSignatures = timeSignatures,
       _notes = notes;

  final String title;
  final int sourceTpqn;
  final int fifths;
  final List<TempoChange> tempoChanges;
  final List<_RawTimeSig> _timeSignatures;
  final List<MidiTrackSummary> tracks;
  final List<_RawMidiNote> _notes;

  MidiImportConfig defaultConfig() {
    final melodicTracks = tracks.where((t) => !t.isPercussion).toList();
    final roles = <int, MidiTrackRole>{};
    if (melodicTracks.isEmpty) {
      for (final track in tracks) {
        roles[track.trackIndex] = MidiTrackRole.autoSplit;
      }
      return MidiImportConfig(splitPointMidi: 60, trackRoles: roles);
    }

    // 1. Explicit Right-Hand + Left-Hand track pair detection.
    final rhCandidates = melodicTracks.where(_looksLikeRightHandTrack).toList();
    final lhCandidates = melodicTracks
        .where((t) => _looksLikeLeftHandTrack(t) && !rhCandidates.contains(t))
        .toList();
    if (rhCandidates.isNotEmpty && lhCandidates.isNotEmpty) {
      rhCandidates.sort(
        (a, b) => _pianoTrackScore(b).compareTo(_pianoTrackScore(a)),
      );
      lhCandidates.sort(
        (a, b) => _pianoTrackScore(b).compareTo(_pianoTrackScore(a)),
      );
      roles[rhCandidates.first.trackIndex] = MidiTrackRole.rightHand;
      roles[lhCandidates.first.trackIndex] = MidiTrackRole.leftHand;
      for (final track in tracks) {
        roles.putIfAbsent(track.trackIndex, () => MidiTrackRole.backing);
      }
      return MidiImportConfig(splitPointMidi: 60, trackRoles: roles);
    }

    // 2. Score tracks by Piano/Keyboard name affinity, GM program, and range.
    final scores = <int, int>{
      for (final t in melodicTracks) t.trackIndex: _pianoTrackScore(t),
    };
    final bestScore = scores.values.reduce(math.max);
    final topCandidates = melodicTracks.where((t) {
      final s = scores[t.trackIndex]!;
      return bestScore > 0 ? (s >= bestScore - 20 && s > 0) : s == bestScore;
    }).toList();
    final candidates = topCandidates.isNotEmpty ? topCandidates : melodicTracks;

    // Two piano-like tracks separated in register (e.g. MuseScore Treble + Bass).
    if (candidates.length == 2 &&
        (candidates[0].medianMidi - candidates[1].medianMidi).abs() >= 7) {
      final sorted = [...candidates]
        ..sort((a, b) => b.medianMidi.compareTo(a.medianMidi));
      roles[sorted[0].trackIndex] = MidiTrackRole.rightHand;
      roles[sorted[1].trackIndex] = MidiTrackRole.leftHand;
      for (final track in tracks) {
        roles.putIfAbsent(track.trackIndex, () => MidiTrackRole.backing);
      }
      return MidiImportConfig(splitPointMidi: 60, trackRoles: roles);
    }

    // Pick highest-affinity Piano/Keys track (breaking close ties by noteCount).
    final primary = [...candidates]..sort((a, b) {
      final scoreDiff = scores[b.trackIndex]! - scores[a.trackIndex]!;
      if (scoreDiff.abs() > 10) return scoreDiff;
      return b.noteCount.compareTo(a.noteCount);
    });
    final chosen = primary.first;
    roles[chosen.trackIndex] = MidiTrackRole.autoSplit;
    for (final track in tracks) {
      roles.putIfAbsent(track.trackIndex, () => MidiTrackRole.backing);
    }
    final smartSplit = chosen.medianMidi.clamp(48, 67);
    // Keep split near C4 (60) unless the piece sits unusually low or high.
    final split = (smartSplit - 60).abs() <= 6 ? 60 : smartSplit;
    return MidiImportConfig(splitPointMidi: split, trackRoles: roles);
  }

  static bool _looksLikeRightHandTrack(MidiTrackSummary t) {
    final lower = t.name.toLowerCase();
    return RegExp(
      r'(\brh\b|right\s*hand|правая|main\s*droite|mano\s*destra|piano\s*r\b|pno\s*r\b)',
    ).hasMatch(lower);
  }

  static bool _looksLikeLeftHandTrack(MidiTrackSummary t) {
    final lower = t.name.toLowerCase();
    return RegExp(
      r'(\blh\b|left\s*hand|левая|main\s*gauche|mano\s*sinistra|piano\s*l\b|pno\s*l\b)',
    ).hasMatch(lower);
  }

  static int _pianoTrackScore(MidiTrackSummary t) {
    var score = 0;
    final lower = t.name.toLowerCase();
    final hasPianoWord = RegExp(
      r'(piano|pno|grand|upright|klavier|clavier|pianoforte|фортепиано|рояль|пианино)',
    ).hasMatch(lower);
    final hasKeysWord = RegExp(
      r'(keys|keyboard|rhodes|wurlitzer|epiano|e-piano|harpsichord|cembalo|clav|celesta|organ|клавиш)',
    ).hasMatch(lower);
    if (hasPianoWord) {
      score += 85;
    } else if (hasKeysWord) {
      score += 55;
    } else if (RegExp(r'(melody|lead|solo|main|мелодия)').hasMatch(lower)) {
      score += 15;
    } else if (RegExp(
      r'(\bbass\b|бас|drum|perc|kit|strings|\bstr\b|pad|choir|brass|horn|trumpet|sax|guitar|gtr|flute|violin|cello|\bfx\b|sfx|vocal|voice)',
    ).hasMatch(lower)) {
      score -= 45;
    }

    if (t.program >= 1 && t.program <= 7) {
      score += 50;
    } else if (t.program == 0) {
      score += 35;
    } else if (t.program >= 16 && t.program <= 23) {
      score += 25;
    } else if (t.program >= 8 && t.program <= 15) {
      score += 10;
    } else if (t.program >= 32 && t.program <= 39) {
      score -= 35;
    } else if (t.program >= 112) {
      score -= 50;
    } else {
      score -= 10;
    }

    if (t.minMidi <= 55 && t.maxMidi >= 65) {
      score += 15;
    }
    score += math.min(12, t.noteCount ~/ 24);
    return score;
  }

  Piece buildPiece({MidiImportConfig? config}) {
    final effective = config ?? defaultConfig();
    final completeRoles = <int, MidiTrackRole>{
      for (final t in tracks)
        t.trackIndex:
            effective.trackRoles[t.trackIndex] ?? MidiTrackRole.backing,
    };
    if (!completeRoles.values.any(
      (r) =>
          r == MidiTrackRole.autoSplit ||
          r == MidiTrackRole.rightHand ||
          r == MidiTrackRole.leftHand,
    )) {
      if (tracks.isNotEmpty) {
        completeRoles[tracks.first.trackIndex] = MidiTrackRole.autoSplit;
      }
    }
    final resolvedConfig = effective.copyWith(trackRoles: completeRoles);

    // Normalize ticks to divisions = 12 per quarter note (16th = 3, triplet = 4).
    const divisions = 12;
    const grid = 3; // 16th-note quantization grid for clean sheet engraving
    double scale(int rawTick) => rawTick * divisions / sourceTpqn;
    int quantizeOnset(int rawTick) =>
        (scale(rawTick) / grid).round() * grid;
    int quantizeDuration(int rawStart, int rawEnd) {
      final rawLen = math.max(1, rawEnd - rawStart);
      final scaled = scale(rawLen);
      return math.max(grid, (scaled / grid).round() * grid);
    }

    final normalizedTempos = <TempoChange>[
      for (final tc in tempoChanges)
        TempoChange(math.max(0, scale(tc.tick).round()), tc.bpm.clamp(20, 300)),
    ]..sort((a, b) => a.tick.compareTo(b.tick));
    final initialTempo = normalizedTempos.firstOrNull?.bpm ?? 100;

    final firstTimeSig =
        _timeSignatures.firstOrNull ?? const _RawTimeSig(0, 4, 4);
    final beats = firstTimeSig.beats.clamp(1, 16);
    final beatType = firstTimeSig.beatType.clamp(1, 32);
    final timeSigStr = '$beats/$beatType';
    final measureTicks = math.max(
      grid,
      ((divisions * 4 * beats) / beatType).round(),
    );

    // Separate player notes vs backing notes.
    final rawPlayerNotes = <({int tick, int dur, int midi, int staff})>[];
    final rawBacking = <({
      int tick,
      int dur,
      int midi,
      int velocity,
      int program,
      bool isPercussion,
    })>[];

    // Group auto-split notes by quantized tick for chord-aware hand assignment.
    final autoSplitByTick = <int, List<_RawMidiNote>>{};
    for (final note in _notes) {
      final role =
          completeRoles[note.trackIndex] ?? MidiTrackRole.backing;
      if (role == MidiTrackRole.muted) continue;
      if (role == MidiTrackRole.backing) {
        if (!resolvedConfig.backingEnabled) continue;
        final qStart = math.max(0, scale(note.startTick).round());
        final qDur = math.max(1, scale(note.endTick - note.startTick).round());
        rawBacking.add((
          tick: qStart,
          dur: qDur,
          midi: note.midi.clamp(0, 127),
          velocity: note.velocity.clamp(1, 127),
          program: note.program.clamp(0, 127),
          isPercussion: note.channel == 9,
        ));
        continue;
      }
      if (note.midi < 21 || note.midi > 108) continue;
      final qStart = math.max(0, quantizeOnset(note.startTick));
      final qDur = quantizeDuration(note.startTick, note.endTick);
      if (role == MidiTrackRole.rightHand) {
        rawPlayerNotes.add((tick: qStart, dur: qDur, midi: note.midi, staff: 1));
      } else if (role == MidiTrackRole.leftHand) {
        rawPlayerNotes.add((tick: qStart, dur: qDur, midi: note.midi, staff: 2));
      } else {
        autoSplitByTick.putIfAbsent(qStart, () => []).add(note);
      }
    }

    final splitPoint = resolvedConfig.splitPointMidi;
    for (final entry in autoSplitByTick.entries) {
      final tick = entry.key;
      final chord = [...entry.value]..sort((a, b) => a.midi.compareTo(b.midi));
      for (final note in chord) {
        final qDur = quantizeDuration(note.startTick, note.endTick);
        // Assign by splitPoint, keeping compact upper chords together in RH
        // and compact lower chords together in LH when spanning just across splitPoint.
        int staff;
        if (chord.length >= 2 &&
            chord.last.midi - chord.first.midi <= 12 &&
            chord.first.midi >= splitPoint - 3 &&
            chord.last.midi >= splitPoint + 4) {
          staff = 1;
        } else if (chord.length >= 2 &&
            chord.last.midi - chord.first.midi <= 12 &&
            chord.last.midi <= splitPoint + 2 &&
            chord.first.midi <= splitPoint - 5) {
          staff = 2;
        } else {
          staff = note.midi >= splitPoint ? 1 : 2;
        }
        rawPlayerNotes.add((tick: tick, dur: qDur, midi: note.midi, staff: staff));
      }
    }

    // Deduplicate identical (tick, midi, staff) keeping longest duration.
    final dedupedMap = <(int, int, int), int>{};
    for (final n in rawPlayerNotes) {
      final key = (n.tick, n.midi, n.staff);
      dedupedMap[key] = math.max(dedupedMap[key] ?? 0, n.dur);
    }

    var maxEndTick = measureTicks;
    for (final entry in dedupedMap.entries) {
      maxEndTick = math.max(maxEndTick, entry.key.$1 + entry.value);
    }
    for (final b in rawBacking) {
      maxEndTick = math.max(maxEndTick, b.tick + b.dur);
    }
    final measureCount = math.max(1, (maxEndTick / measureTicks).ceil());
    final totalTicks = measureCount * measureTicks;

    // Group player attacks by tick to build PracticeEvents and ScoreMeasures.
    final attacksByTick = <int, List<({int midi, int dur, int staff})>>{};
    for (final entry in dedupedMap.entries) {
      attacksByTick
          .putIfAbsent(entry.key.$1, () => [])
          .add((midi: entry.key.$2, dur: entry.value, staff: entry.key.$3));
    }
    final sortedTicks = attacksByTick.keys.toList()..sort();

    final events = <PracticeEvent>[];
    final elementsByMeasure = <int, List<ScoreElement>>{};

    for (var idx = 0; idx < sortedTicks.length; idx++) {
      final tick = sortedTicks[idx];
      final mIdx = (tick ~/ measureTicks).clamp(0, measureCount - 1);
      final mEnd = (mIdx + 1) * measureTicks;
      final measureNum = '${mIdx + 1}';
      final items = attacksByTick[tick]!
        ..sort((a, b) => a.midi.compareTo(b.midi));

      // Truncate engraved notehead duration at barline or next attack on same staff
      // so GrandStaffNotationView renders crisp non-overlapping columns.
      final details = <NoteDetail>[];
      for (final staff in [1, 2]) {
        final staffItems = items.where((i) => i.staff == staff).toList();
        if (staffItems.isEmpty) continue;
        int? nextStaffTick;
        for (var j = idx + 1; j < sortedTicks.length; j++) {
          final candTick = sortedTicks[j];
          if (candTick >= mEnd) break;
          if (attacksByTick[candTick]!.any((x) => x.staff == staff)) {
            nextStaffTick = candTick;
            break;
          }
        }
        final maxVisualDur = math.max(
          grid,
          (nextStaffTick ?? mEnd) - tick,
        );
        final rawMaxDur = staffItems.fold<int>(
          grid,
          (m, e) => math.max(m, e.dur),
        );
        final visualDur = math.min(rawMaxDur, maxVisualDur);
        final (noteType, dots) = _typeAndDotsForTicks(visualDur, divisions);
        final voice = staff == 1 ? '1' : '2';
        final chordNotes = <NoteDetail>[];
        for (final item in staffItems) {
          final spelled = _spellMidiInFifths(item.midi, fifths);
          final detail = NoteDetail(
            midi: item.midi,
            step: spelled.step,
            alter: spelled.alter,
            octave: spelled.octave,
            explicitAccidental: spelled.accidental != null,
            accidental: spelled.accidental,
            staff: staff,
            voice: voice,
            durationDivisions: item.dur,
            defaultX: null,
            defaultY: null,
            staffOffset: 0,
            type: noteType,
            dots: dots,
            tieStart: false,
            tieStop: false,
            beams: const [],
            tupletActual: null,
            tupletNormal: null,
            measureIndex: mIdx,
            measureNumber: measureNum,
          );
          details.add(detail);
          chordNotes.add(detail.withDuration(visualDur));
        }
        elementsByMeasure.putIfAbsent(mIdx, () => []).add(
          ScoreElement(
            tick: tick,
            durationDivisions: visualDur,
            staff: staff,
            voice: voice,
            isRest: false,
            isMeasureRest: false,
            type: noteType,
            dots: dots,
            notes: chordNotes,
            tieStart: false,
            tieStop: false,
            beams: const [],
            tupletActual: null,
            tupletNormal: null,
          ),
        );
      }

      if (details.isNotEmpty) {
        final maxDur = details.fold<int>(
          grid,
          (m, d) => math.max(m, d.durationDivisions),
        );
        events.add(
          PracticeEvent(
            tick: tick,
            durationDivisions: maxDur,
            noteDetails: details,
            measureIndex: mIdx,
          ),
        );
      }
    }

    final measures = <MeasureInfo>[];
    final scoreMeasures = <ScoreMeasure>[];
    for (var mIdx = 0; mIdx < measureCount; mIdx++) {
      final mStart = mIdx * measureTicks;
      final mEnd = mStart + measureTicks;
      final numStr = '${mIdx + 1}';
      final elems = _fillMeasureRests(
        existing: elementsByMeasure[mIdx] ?? const [],
        measureStart: mStart,
        measureEnd: mEnd,
        divisions: divisions,
      );
      measures.add(
        MeasureInfo(
          number: numStr,
          index: mIdx,
          startTick: mStart,
          endTick: mEnd,
          width: 240,
        ),
      );
      scoreMeasures.add(
        ScoreMeasure(
          number: numStr,
          index: mIdx,
          startTick: mStart,
          endTick: mEnd,
          divisions: divisions,
          fifths: fifths,
          timeSignature: timeSigStr,
          elements: elems,
          showTimeSignature: mIdx == 0,
        ),
      );
    }

    final backingNotes = <BackingMidiNote>[
      for (final b in rawBacking)
        BackingMidiNote(
          tick: b.tick,
          durationDivisions: b.dur,
          midi: b.midi,
          velocity: b.velocity,
          program: b.program,
          isPercussion: b.isPercussion,
          measureIndex: (b.tick ~/ measureTicks).clamp(0, measureCount - 1),
        ),
    ]..sort((a, b) => a.tick.compareTo(b.tick));

    return Piece(
      title: title,
      rawXml: '',
      divisions: divisions,
      fifths: fifths,
      timeSignature: timeSigStr,
      tempo: initialTempo,
      events: events,
      measures: measures,
      scoreMeasures: scoreMeasures,
      tempoChanges: normalizedTempos,
      totalTicks: totalTicks,
      backingNotes: backingNotes,
      midiMetadata: MidiScoreMetadata(
        tracks: tracks,
        config: resolvedConfig,
      ),
    );
  }
}

List<ScoreElement> _fillMeasureRests({
  required List<ScoreElement> existing,
  required int measureStart,
  required int measureEnd,
  required int divisions,
}) {
  final result = <ScoreElement>[];
  for (final staff in [1, 2]) {
    final voice = staff == 1 ? '1' : '2';
    final staffElems = existing.where((e) => e.staff == staff).toList()
      ..sort((a, b) => a.tick.compareTo(b.tick));
    if (staffElems.isEmpty) {
      final fullDur = measureEnd - measureStart;
      final (rType, rDots) = _typeAndDotsForTicks(fullDur, divisions);
      result.add(
        ScoreElement(
          tick: measureStart,
          durationDivisions: fullDur,
          staff: staff,
          voice: voice,
          isRest: true,
          isMeasureRest: true,
          type: rType,
          dots: rDots,
          notes: const [],
          tieStart: false,
          tieStop: false,
          beams: const [],
          tupletActual: null,
          tupletNormal: null,
        ),
      );
      continue;
    }
    var cursor = measureStart;
    for (final elem in staffElems) {
      if (elem.tick > cursor) {
        final gap = elem.tick - cursor;
        final (rType, rDots) = _typeAndDotsForTicks(gap, divisions);
        result.add(
          ScoreElement(
            tick: cursor,
            durationDivisions: gap,
            staff: staff,
            voice: voice,
            isRest: true,
            isMeasureRest: false,
            type: rType,
            dots: rDots,
            notes: const [],
            tieStart: false,
            tieStop: false,
            beams: const [],
            tupletActual: null,
            tupletNormal: null,
          ),
        );
      }
      result.add(elem);
      cursor = math.max(cursor, elem.tick + elem.durationDivisions);
    }
    if (cursor < measureEnd) {
      final tail = measureEnd - cursor;
      final (rType, rDots) = _typeAndDotsForTicks(tail, divisions);
      result.add(
        ScoreElement(
          tick: cursor,
          durationDivisions: tail,
          staff: staff,
          voice: voice,
          isRest: true,
          isMeasureRest: false,
          type: rType,
          dots: rDots,
          notes: const [],
          tieStart: false,
          tieStop: false,
          beams: const [],
          tupletActual: null,
          tupletNormal: null,
        ),
      );
    }
  }
  result.sort((a, b) => a.tick.compareTo(b.tick));
  return result;
}

(String, int) _typeAndDotsForTicks(int ticks, int divisions) {
  // With divisions = 12: whole=48, dotted half=36, half=24, dotted quarter=18,
  // quarter=12, dotted eighth=9, eighth=6, sixteenth=3.
  final q = divisions;
  if (ticks >= q * 4) return ('whole', 0);
  if (ticks >= q * 3) return ('half', 1);
  if (ticks >= q * 2) return ('half', 0);
  if (ticks >= (q * 3) ~/ 2) return ('quarter', 1);
  if (ticks >= q) return ('quarter', 0);
  if (ticks >= (q * 3) ~/ 4) return ('eighth', 1);
  if (ticks >= q ~/ 2) return ('eighth', 0);
  return ('16th', 0);
}

({String step, int alter, int octave, String? accidental}) _spellMidiInFifths(
  int midi,
  int fifths,
) {
  final octave = (midi ~/ 12) - 1;
  final pc = (midi % 12 + 12) % 12;
  final useFlats = fifths < 0;
  const sharpTable = <(String, int, String?)>[
    ('C', 0, null),
    ('C', 1, 'sharp'),
    ('D', 0, null),
    ('D', 1, 'sharp'),
    ('E', 0, null),
    ('F', 0, null),
    ('F', 1, 'sharp'),
    ('G', 0, null),
    ('G', 1, 'sharp'),
    ('A', 0, null),
    ('A', 1, 'sharp'),
    ('B', 0, null),
  ];
  const flatTable = <(String, int, String?)>[
    ('C', 0, null),
    ('D', -1, 'flat'),
    ('D', 0, null),
    ('E', -1, 'flat'),
    ('E', 0, null),
    ('F', 0, null),
    ('G', -1, 'flat'),
    ('G', 0, null),
    ('A', -1, 'flat'),
    ('A', 0, null),
    ('B', -1, 'flat'),
    ('B', 0, null),
  ];
  final chosen = useFlats ? flatTable[pc] : sharpTable[pc];
  return (
    step: chosen.$1,
    alter: chosen.$2,
    octave: octave,
    accidental: chosen.$3,
  );
}

class MidiFileParser {
  static bool isMidiFileName(String pathOrName) {
    final lower = pathOrName.toLowerCase();
    return lower.endsWith('.mid') || lower.endsWith('.midi');
  }

  static bool hasMidiHeader(Uint8List bytes) =>
      bytes.length >= 14 &&
      bytes[0] == 0x4d &&
      bytes[1] == 0x54 &&
      bytes[2] == 0x68 &&
      bytes[3] == 0x64;

  static ParsedMidiFile parseFile(Uint8List bytes, String fallbackName) {
    if (!hasMidiHeader(bytes)) {
      throw const FormatException('Invalid MIDI header (expected MThd).');
    }
    final view = ByteData.sublistView(bytes);
    final headerLen = view.getUint32(4);
    if (headerLen < 6 || bytes.length < 8 + headerLen) {
      throw const FormatException('Truncated MIDI header.');
    }
    final format = view.getUint16(8);
    if (format > 2) {
      throw FormatException('Unsupported MIDI format: $format.');
    }
    final numTracks = view.getUint16(10);
    final rawDivision = view.getInt16(12);
    final tpqn = rawDivision > 0 ? rawDivision : 480;

    var offset = 8 + headerLen;
    String? sequenceTitle;
    var fifths = 0;
    var hasKeySig = false;
    final tempoChanges = <TempoChange>[];
    final timeSignatures = <_RawTimeSig>[];
    final allNotes = <_RawMidiNote>[];
    final trackSummaries = <MidiTrackSummary>[];

    for (var trackIdx = 0; trackIdx < numTracks && offset + 8 <= bytes.length; trackIdx++) {
      final chunkId = ascii.decode(
        bytes.sublist(offset, offset + 4),
        allowInvalid: true,
      );
      final chunkLen = view.getUint32(offset + 4);
      offset += 8;
      final trackEnd = math.min(bytes.length, offset + chunkLen);
      if (chunkId != 'MTrk') {
        offset = trackEnd;
        continue;
      }

      var pos = offset;
      var tick = 0;
      int? runningStatus;
      String? trackName;
      final channelPrograms = <int, int>{};
      final activeNotes = <(int, int), List<(int tick, int velocity, int program)>>{};
      final trackNotes = <_RawMidiNote>[];

      int readVlq() {
        var value = 0;
        var count = 0;
        while (pos < trackEnd && count < 4) {
          final b = bytes[pos++];
          value = (value << 7) | (b & 0x7f);
          count++;
          if ((b & 0x80) == 0) break;
        }
        return value;
      }

      while (pos < trackEnd) {
        tick += readVlq();
        if (pos >= trackEnd) break;
        var status = bytes[pos];
        if (status < 0x80) {
          if (runningStatus == null) {
            pos++;
            continue;
          }
          status = runningStatus;
        } else {
          pos++;
          if (status < 0xf0) runningStatus = status;
        }

        if (status == 0xff) {
          // Meta event
          runningStatus = null;
          if (pos >= trackEnd) break;
          final metaType = bytes[pos++];
          final len = readVlq();
          final metaEnd = math.min(trackEnd, pos + len);
          final payload = bytes.sublist(pos, metaEnd);
          pos = metaEnd;
          if (metaType == 0x03 && payload.isNotEmpty) {
            final text = _decodeText(payload).trim();
            if (text.isNotEmpty) {
              trackName ??= text;
              if (trackIdx == 0) sequenceTitle ??= text;
            }
          } else if (metaType == 0x51 && payload.length == 3) {
            final micros = (payload[0] << 16) | (payload[1] << 8) | payload[2];
            if (micros > 0) {
              final bpm = (60000000 / micros).round().clamp(20, 300);
              tempoChanges.add(TempoChange(tick, bpm));
            }
          } else if (metaType == 0x58 && payload.length >= 2) {
            final num = payload[0];
            final denPow = payload[1];
            final den = 1 << denPow.clamp(0, 6);
            if (num > 0 && den > 0) {
              timeSignatures.add(_RawTimeSig(tick, num, den));
            }
          } else if (metaType == 0x59 && payload.isNotEmpty && !hasKeySig) {
            final sf = payload[0] > 127 ? payload[0] - 256 : payload[0];
            if (sf >= -7 && sf <= 7) {
              fifths = sf;
              hasKeySig = true;
            }
          } else if (metaType == 0x2f) {
            break;
          }
          continue;
        }

        if (status == 0xf0 || status == 0xf7) {
          runningStatus = null;
          final len = readVlq();
          pos = math.min(trackEnd, pos + len);
          continue;
        }

        if (status >= 0xf0) {
          continue;
        }

        final cmd = status & 0xf0;
        final ch = status & 0x0f;
        if (cmd == 0xc0 || cmd == 0xd0) {
          if (pos >= trackEnd) break;
          final d1 = bytes[pos++] & 0x7f;
          if (cmd == 0xc0) channelPrograms[ch] = d1;
          continue;
        }

        if (pos + 1 >= trackEnd) break;
        final d1 = bytes[pos++] & 0x7f;
        final d2 = bytes[pos++] & 0x7f;

        if (cmd == 0x90 && d2 > 0) {
          final prog = channelPrograms[ch] ?? 0;
          activeNotes
              .putIfAbsent((ch, d1), () => [])
              .add((tick, d2, prog));
        } else if (cmd == 0x80 || (cmd == 0x90 && d2 == 0)) {
          final stack = activeNotes[(ch, d1)];
          if (stack != null && stack.isNotEmpty) {
            final started = stack.removeAt(0);
            if (stack.isEmpty) activeNotes.remove((ch, d1));
            trackNotes.add(
              _RawMidiNote(
                startTick: started.$1,
                endTick: math.max(started.$1 + 1, tick),
                midi: d1,
                velocity: started.$2,
                channel: ch,
                program: started.$3,
                trackIndex: trackIdx,
              ),
            );
          }
        }
      }

      // Close any unclosed notes at track end.
      for (final entry in activeNotes.entries) {
        final (ch, pitch) = entry.key;
        for (final started in entry.value) {
          trackNotes.add(
            _RawMidiNote(
              startTick: started.$1,
              endTick: math.max(started.$1 + (tpqn ~/ 4), tick),
              midi: pitch,
              velocity: started.$2,
              channel: ch,
              program: started.$3,
              trackIndex: trackIdx,
            ),
          );
        }
      }

      // For Format 0 single-track multi-channel MIDIs, split summaries per channel!
      if (format == 0 && trackNotes.isNotEmpty) {
        final byChannel = <int, List<_RawMidiNote>>{};
        for (final n in trackNotes) {
          byChannel.putIfAbsent(n.channel, () => []).add(n);
        }
        if (byChannel.length > 1) {
          final sortedChannels = byChannel.keys.toList()..sort();
          for (final ch in sortedChannels) {
            final syntheticIdx = 100 + ch;
            final chNotes = byChannel[ch]!
              ..sort((a, b) => a.startTick.compareTo(b.startTick));
            final remapped = [
              for (final n in chNotes)
                _RawMidiNote(
                  startTick: n.startTick,
                  endTick: n.endTick,
                  midi: n.midi,
                  velocity: n.velocity,
                  channel: n.channel,
                  program: n.program,
                  trackIndex: syntheticIdx,
                ),
            ];
            allNotes.addAll(remapped);
            trackSummaries.add(
              _summarizeTrack(
                trackIndex: syntheticIdx,
                name: ch == 9 ? 'Drums' : 'Channel ${ch + 1}',
                notes: remapped,
              ),
            );
          }
          offset = trackEnd;
          continue;
        }
      }

      if (trackNotes.isNotEmpty) {
        allNotes.addAll(trackNotes);
        trackSummaries.add(
          _summarizeTrack(
            trackIndex: trackIdx,
            name: trackName ?? 'Track ${trackSummaries.length + 1}',
            notes: trackNotes,
          ),
        );
      }

      offset = trackEnd;
    }

    if (allNotes.isEmpty) {
      throw const FormatException('MIDI file contains no playable notes.');
    }

    final cleanFallback = fallbackName
        .replaceAll(RegExp(r'\.(mid|midi)$', caseSensitive: false), '')
        .replaceAll('_', ' ')
        .trim();
    final title = (sequenceTitle != null && sequenceTitle.isNotEmpty)
        ? sequenceTitle
        : (cleanFallback.isNotEmpty ? cleanFallback : 'MIDI Score');

    return ParsedMidiFile._(
      title: title,
      sourceTpqn: tpqn,
      fifths: fifths,
      tempoChanges: tempoChanges,
      timeSignatures: timeSignatures,
      tracks: trackSummaries,
      notes: allNotes,
    );
  }

  static Piece parse(
    Uint8List bytes,
    String fallbackName, {
    MidiImportConfig? config,
  }) => parseFile(bytes, fallbackName).buildPiece(config: config);

  static MidiTrackSummary _summarizeTrack({
    required int trackIndex,
    required String name,
    required List<_RawMidiNote> notes,
  }) {
    final pitches = notes.map((n) => n.midi).toList()..sort();
    final channelCounts = <int, int>{};
    final programCounts = <int, int>{};
    for (final n in notes) {
      channelCounts[n.channel] = (channelCounts[n.channel] ?? 0) + 1;
      programCounts[n.program] = (programCounts[n.program] ?? 0) + 1;
    }
    final primaryChannel = channelCounts.entries
        .reduce((a, b) => a.value >= b.value ? a : b)
        .key;
    final primaryProgram = programCounts.entries
        .reduce((a, b) => a.value >= b.value ? a : b)
        .key;
    return MidiTrackSummary(
      trackIndex: trackIndex,
      name: name,
      channel: primaryChannel,
      program: primaryProgram,
      noteCount: notes.length,
      minMidi: pitches.first,
      maxMidi: pitches.last,
      medianMidi: pitches[pitches.length ~/ 2],
    );
  }

  static String _decodeText(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return latin1.decode(bytes, allowInvalid: true);
    }
  }
}
