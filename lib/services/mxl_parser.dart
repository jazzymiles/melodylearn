import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:xml/xml.dart';
import '../models/piece.dart';
import '../app/l10n.dart';
import 'score_timeline.dart';
import 'mxl_archive.dart';

class MxlParser {
  static Piece parse(
    Uint8List bytes,
    String fallbackName, {
    String? selectedPartId,
  }) {
    final xmlText = _extractXml(bytes);
    final document = XmlDocument.parse(xmlText);
    if (document.rootElement.name.local != 'score-partwise') {
      throw FormatException(L10n.noMusicXmlInMxl());
    }
    final title =
        _credit(document, 'title') ??
        _metadataText(document, 'work-title') ??
        _metadataText(document, 'movement-title') ??
        fallbackName.replaceAll(
          RegExp(r'\.(mxl|xml|musicxml)$', caseSensitive: false),
          '',
        );
    final composers = document
        .findAllElements('identification')
        .expand((element) => element.findElements('creator'))
        .where((element) => element.getAttribute('type')?.trim() == 'composer')
        .map((element) => element.innerText.trim())
        .where((name) => name.isNotEmpty)
        .toList();
    final composer = composers.isEmpty
        ? _credit(document, 'composer')
        : composers.join(' · ');
    final partElements = document.rootElement.findElements('part').toList();
    if (partElements.isEmpty) {
      throw FormatException(L10n.noMusicXmlInMxl());
    }
    final (availableParts, chosenPartIndex) = _selectPart(
      document,
      partElements,
      selectedPartId: selectedPartId,
    );
    final part = partElements[chosenPartIndex];
    final chosenPartId = availableParts[chosenPartIndex].id;
    // Convert every duration to a common integer tick unit. Source divisions
    // may change between measures or even between voices in one measure.
    var divisions = 1;
    for (final element in part.findAllElements('divisions')) {
      final value = int.tryParse(element.innerText.trim());
      if (value == null || value <= 0) {
        throw FormatException(L10n.invalidDivisions);
      }
      divisions = divisions ~/ divisions.gcd(value) * value;
    }
    var sourceDivisions = 1;
    int durationOf(XmlElement element) {
      final value = _intText(element, 'duration') ?? 0;
      if (value < 0) {
        throw FormatException(L10n.invalidDuration);
      }
      return value * (divisions ~/ sourceDivisions);
    }

    var fifths = 0;
    var beats = '4';
    var beatType = '4';
    var showTimeSignature = true;
    final tempoChanges = <TempoChange>[];
    var activeEndings = <int>{};
    final measures = <MeasureInfo>[];
    final scoreMeasures = <ScoreMeasure>[];
    final lastStaffByVoice = <String, int>{};
    var measureStart = 0;

    var measureIndex = 0;
    for (final measure in part.findElements('measure')) {
      final measureNumber = measure.getAttribute('number') ?? '';
      final endings = measure.findAllElements('ending').toList();
      for (final ending in endings.where(
        (e) => e.getAttribute('type') == 'start',
      )) {
        activeEndings = _endingNumbers(ending.getAttribute('number') ?? '');
      }
      final measureEndings = {...activeEndings};
      final repeats = measure.findAllElements('repeat').toList();
      final backward = repeats
          .where((r) => r.getAttribute('direction') == 'backward')
          .firstOrNull;
      final measureWidth =
          double.tryParse(measure.getAttribute('width') ?? '') ?? 240;
      var cursor = measureStart;
      var measureEnd = measureStart;
      var lastOnset = measureStart;
      var lastDuration = 0;
      var lastStaff = 1;
      var measureDivisions = divisions;
      var measureFifths = fifths;
      var measureTimeSignature = '$beats/$beatType';
      final scoreElements = <ScoreElement>[];
      final playbackGraces = <PlaybackGrace>[];
      for (final child in measure.children.whereType<XmlElement>()) {
        if (child.name.local == 'attributes') {
          sourceDivisions = _intText(child, 'divisions') ?? sourceDivisions;
          fifths = _intText(child, 'fifths') ?? fifths;
          final time = child.getElement('time');
          if (time != null) {
            showTimeSignature =
                time.getAttribute('print-object') != 'no' &&
                time.getElement('senza-misura') == null;
          }
          final nextBeats = child
              .findAllElements('beats')
              .firstOrNull
              ?.innerText
              .trim();
          final nextBeatType = child
              .findAllElements('beat-type')
              .firstOrNull
              ?.innerText
              .trim();
          if (nextBeats != null && nextBeats.isNotEmpty) beats = nextBeats;
          if (nextBeatType != null && nextBeatType.isNotEmpty) {
            beatType = nextBeatType;
          }
          measureDivisions = divisions;
          measureFifths = fifths;
          measureTimeSignature = '$beats/$beatType';
        } else if (child.name.local == 'direction' ||
            child.name.local == 'sound') {
          final value = _soundTempo(child) ?? _metronomeTempo(child);
          if (value != null) {
            final offset =
                (_intText(child, 'offset') ?? 0) *
                (divisions ~/ sourceDivisions);
            tempoChanges.add(
              TempoChange(math.max(measureStart, cursor + offset), value),
            );
          }
        } else if (child.name.local == 'backup') {
          cursor -= durationOf(child);
          if (cursor < measureStart) {
            throw FormatException(L10n.invalidBackup);
          }
        } else if (child.name.local == 'forward') {
          cursor += durationOf(child);
          measureEnd = math.max(measureEnd, cursor);
        } else if (child.name.local == 'note') {
          // Grace notes have no metrical duration. Keep their engraving data,
          // but never turn them into a simultaneous required piano attack.
          final grace = child.getElement('grace');
          final isGrace = grace != null;
          final duration = isGrace ? 0 : durationOf(child);
          final chord = child.findElements('chord').isNotEmpty;
          final onset = chord ? lastOnset : cursor;
          final voice =
              child.findElements('voice').firstOrNull?.innerText.trim() ?? '1';
          final explicitStaff = _intText(child, 'staff');
          final pitch = child.findElements('pitch').firstOrNull;
          final rest = child.findElements('rest').firstOrNull;
          final staff =
              explicitStaff ??
              (chord ? lastStaff : lastStaffByVoice[voice]) ??
              1;
          final noteType = child
              .findElements('type')
              .firstOrNull
              ?.innerText
              .trim();
          final dots = child.findElements('dot').length;
          final timeModification = child
              .findElements('time-modification')
              .firstOrNull;
          final tupletActual = timeModification == null
              ? null
              : _intText(timeModification, 'actual-notes');
          final tupletNormal = timeModification == null
              ? null
              : _intText(timeModification, 'normal-notes');
          final ties = _tieTypes(child);
          final beams = child
              .findElements('beam')
              .map(
                (beam) => BeamInfo(
                  number: int.tryParse(beam.getAttribute('number') ?? '') ?? 1,
                  value: beam.innerText.trim(),
                ),
              )
              .toList(growable: false);
          if (pitch != null) {
            final midi = _midiFromPitch(pitch);
            lastStaffByVoice[voice] = staff;
            lastStaff = staff;
            final detail = NoteDetail(
              midi: midi,
              explicitAccidental: child.findElements('accidental').isNotEmpty,
              step: pitch
                  .findElements('step')
                  .firstOrNull
                  ?.innerText
                  .trim()
                  .toUpperCase(),
              alter: _pitchAlter(pitch),
              octave: _intText(pitch, 'octave'),
              staff: staff,
              voice: voice,
              durationDivisions: isGrace ? 0 : math.max(1, duration),
              defaultX: double.tryParse(child.getAttribute('default-x') ?? ''),
              defaultY: double.tryParse(child.getAttribute('default-y') ?? ''),
              staffOffset: _staffOffset(pitch, staff),
              type: noteType,
              accidental: _accidentalFor(child, pitch),
              dots: dots,
              tieStart: ties.contains('start'),
              tieStop: ties.contains('stop'),
              beams: beams,
              tupletActual: tupletActual,
              tupletNormal: tupletNormal,
              measureIndex: measureIndex,
              measureNumber: measureNumber,
              fingering: _fingeringFor(child),
            );
            ScoreElement? chordElement;
            if (isGrace) {
              // For a zero-duration grace note, attack and release both refer
              // to its written onset. A negative attack anticipates the beat.
              final scale = divisions ~/ sourceDivisions;
              final attack = _performanceOffset(child, 'attack', scale);
              final release = _performanceOffset(child, 'release', scale) ?? 0;
              if (attack != null &&
                  attack < 0 &&
                  release > attack &&
                  release <= 0) {
                playbackGraces.add((
                  tick: onset + attack,
                  endTick: onset + release,
                  note: detail,
                ));
              }
            }
            if (chord) {
              for (final element in scoreElements.reversed) {
                if (!element.isRest &&
                    element.isGrace == isGrace &&
                    element.tick == onset &&
                    element.staff == staff &&
                    element.voice == voice) {
                  chordElement = element;
                  break;
                }
              }
            }
            if (chordElement != null) {
              chordElement.notes.add(detail);
            } else {
              scoreElements.add(
                ScoreElement(
                  tick: onset,
                  durationDivisions: isGrace ? 0 : math.max(1, duration),
                  staff: staff,
                  voice: voice,
                  isRest: false,
                  isMeasureRest: false,
                  isGrace: isGrace,
                  graceSlash: grace?.getAttribute('slash') == 'yes',
                  type: noteType,
                  dots: dots,
                  notes: [detail],
                  tieStart: ties.contains('start'),
                  tieStop: ties.contains('stop'),
                  beams: beams,
                  tupletActual: tupletActual,
                  tupletNormal: tupletNormal,
                ),
              );
            }
          } else if (rest != null) {
            lastStaffByVoice[voice] = staff;
            lastStaff = staff;
            scoreElements.add(
              ScoreElement(
                tick: onset,
                durationDivisions: math.max(1, duration),
                staff: staff,
                voice: voice,
                isRest: true,
                isMeasureRest: rest.getAttribute('measure') == 'yes',
                type: noteType,
                dots: dots,
                notes: [],
                tieStart: false,
                tieStop: false,
                beams: beams,
                tupletActual: tupletActual,
                tupletNormal: tupletNormal,
              ),
            );
          }
          if (explicitStaff != null) {
            lastStaffByVoice[voice] = explicitStaff;
            lastStaff = explicitStaff;
          }
          if (!chord) {
            lastOnset = onset;
            lastDuration = duration;
            cursor += duration;
            measureEnd = math.max(measureEnd, cursor);
          } else {
            lastDuration = math.max(lastDuration, duration);
          }
        }
      }
      final measureStop = math.max(
        math.max(measureEnd, cursor),
        measureStart + lastDuration,
      );
      measures.add(
        MeasureInfo(
          number: measureNumber,
          index: measureIndex,
          startTick: measureStart,
          endTick: measureStop,
          width: measureWidth,
        ),
      );
      scoreMeasures.add(
        ScoreMeasure(
          number: measureNumber,
          index: measureIndex,
          startTick: measureStart,
          endTick: measureStop,
          divisions: measureDivisions,
          fifths: measureFifths,
          timeSignature: measureTimeSignature,
          showTimeSignature: showTimeSignature,
          showEndBarline: !measure
              .findElements('barline')
              .any(
                (bar) =>
                    (bar.getAttribute('location') ?? 'right') == 'right' &&
                    bar.getElement('bar-style')?.innerText.trim() == 'none',
              ),
          elements: scoreElements,
          playbackGraces: playbackGraces,
          repeatStart: repeats.any(
            (r) => r.getAttribute('direction') == 'forward',
          ),
          repeatTimes: backward == null
              ? 0
              : (int.tryParse(backward.getAttribute('times') ?? '') ?? 2).clamp(
                  1,
                  32,
                ),
          endingNumbers: measureEndings,
        ),
      );
      if (endings.any(
        (e) =>
            e.getAttribute('type') == 'stop' ||
            e.getAttribute('type') == 'discontinue',
      )) {
        activeEndings = {};
      }
      measureStart = measureStop;
      measureIndex++;
    }

    if (tempoChanges.isEmpty && chosenPartIndex != 0) {
      tempoChanges.addAll(
        _extractFallbackTempos(partElements.first, measures),
      );
    }

    final timeline = ScoreTimeline.build(scoreMeasures, tempoChanges);

    return Piece(
      title: title,
      composer: composer,
      rawXml: xmlText,
      divisions: divisions,
      fifths: scoreMeasures.firstOrNull?.fifths ?? fifths,
      timeSignature:
          scoreMeasures.firstOrNull?.timeSignature ?? '$beats/$beatType',
      tempo: timeline.tempos.firstOrNull?.bpm,
      tempoChanges: timeline.tempos,
      totalTicks: timeline.totalTicks,
      events: timeline.events,
      gracesByStepTick: timeline.gracesByStepTick,
      measures: measures,
      scoreMeasures: scoreMeasures,
      availableParts: availableParts,
      selectedPartId: chosenPartId,
    );
  }

  static int? _performanceOffset(XmlElement note, String attribute, int scale) {
    final value = double.tryParse(note.getAttribute(attribute) ?? '');
    final scaled = value == null ? null : value * scale;
    return scaled != null && scaled.isFinite ? scaled.round() : null;
  }

  static Set<int> _endingNumbers(String text) {
    final result = <int>{};
    for (final token in text.split(',')) {
      final range = token.trim().split('-');
      final start = int.tryParse(range.first);
      final end = int.tryParse(range.last);
      if (start != null && end != null && start > 0 && end <= 32) {
        for (var i = start; i <= end; i++) {
          result.add(i);
        }
      }
    }
    return result;
  }

  static String _extractXml(Uint8List bytes) {
    // Only plain XML may bypass ZIP decoding; do not hide corrupt archives by
    // feeding their binary bytes to the XML parser.
    final isZip = bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4b;
    if (!isZip) return _decodeXml(bytes);
    final entries = readMxlArchive(bytes);
    final container = entries['META-INF/container.xml'];
    String? scorePath;
    if (container != null) {
      final containerXml = XmlDocument.parse(_decodeXml(container.readBytes()));
      final roots = containerXml.findAllElements('rootfile').toList();
      final root =
          roots
              .where(
                (element) =>
                    element.getAttribute('media-type') ==
                    'application/vnd.recordare.musicxml+xml',
              )
              .firstOrNull ??
          roots.where((element) {
            final path = element.getAttribute('full-path')?.toLowerCase() ?? '';
            return path.endsWith('.xml') || path.endsWith('.musicxml');
          }).firstOrNull;
      scorePath = root?.getAttribute('full-path');
    } else {
      scorePath = entries.keys.where((path) {
        final name = path.toLowerCase();
        return !name.startsWith('meta-inf/') &&
            (name.endsWith('.xml') || name.endsWith('.musicxml'));
      }).firstOrNull;
    }
    final score = scorePath == null
        ? null
        : _findArchiveEntry(entries, scorePath);
    if (score == null) {
      throw FormatException(L10n.noMusicXmlInMxl());
    }
    return _decodeXml(score.readBytes());
  }

  static MxlZipEntry? _findArchiveEntry(
    Map<String, MxlZipEntry> entries,
    String rawPath,
  ) {
    final direct = entries[rawPath];
    if (direct != null) return direct;
    final normalized = rawPath
        .replaceAll(r'\', '/')
        .replaceFirst(RegExp(r'^\.?/+'), '');
    final byNormalized = entries[normalized];
    if (byNormalized != null) return byNormalized;
    final lower = normalized.toLowerCase();
    return entries.values
        .where(
          (file) =>
              file.filename
                  .replaceAll(r'\', '/')
                  .replaceFirst(RegExp(r'^\.?/+'), '')
                  .toLowerCase() ==
              lower,
        )
        .firstOrNull;
  }

  static String _decodeXml(List<int> bytes) {
    // XML supports both UTF-8 and UTF-16. Decode each ZIP entry separately;
    // the container and score need not use the same encoding.
    final littleEndianBom =
        bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xfe;
    final bigEndianBom =
        bytes.length >= 2 && bytes[0] == 0xfe && bytes[1] == 0xff;
    final littleEndianDeclaration =
        bytes.length >= 4 &&
        bytes[0] == 0x3c &&
        bytes[1] == 0 &&
        bytes[2] == 0x3f &&
        bytes[3] == 0;
    final bigEndianDeclaration =
        bytes.length >= 4 &&
        bytes[0] == 0 &&
        bytes[1] == 0x3c &&
        bytes[2] == 0 &&
        bytes[3] == 0x3f;
    if (!littleEndianBom &&
        !bigEndianBom &&
        !littleEndianDeclaration &&
        !bigEndianDeclaration) {
      return utf8.decode(bytes);
    }
    if (bytes.length.isOdd) {
      throw const FormatException('Incomplete UTF-16 XML character');
    }
    final littleEndian = littleEndianBom || littleEndianDeclaration;
    int unitAt(int index) => littleEndian
        ? bytes[index] | (bytes[index + 1] << 8)
        : (bytes[index] << 8) | bytes[index + 1];
    final result = StringBuffer();
    for (
      var i = littleEndianBom || bigEndianBom ? 2 : 0;
      i < bytes.length;
      i += 2
    ) {
      final unit = unitAt(i);
      if (unit >= 0xd800 && unit <= 0xdbff) {
        i += 2;
        if (i >= bytes.length) {
          throw const FormatException('Incomplete UTF-16 XML character');
        }
        final low = unitAt(i);
        if (low < 0xdc00 || low > 0xdfff) {
          throw const FormatException('Invalid UTF-16 XML character');
        }
        result.writeCharCode(0x10000 + ((unit - 0xd800) << 10) + low - 0xdc00);
      } else if (unit >= 0xdc00 && unit <= 0xdfff) {
        throw const FormatException('Invalid UTF-16 XML character');
      } else {
        result.writeCharCode(unit);
      }
    }
    return result.toString();
  }

  static String? _credit(XmlDocument document, String type) {
    for (final credit in document.findAllElements('credit')) {
      final creditType = credit
          .findElements('credit-type')
          .firstOrNull
          ?.innerText
          .trim();
      if (creditType == type) {
        final text = credit
            .findElements('credit-words')
            .map((e) => e.innerText.trim())
            .where((e) => e.isNotEmpty)
            .join(' ');
        if (text.isNotEmpty) return text;
      }
    }
    return null;
  }

  static String? _metadataText(XmlDocument document, String name) {
    return document
        .findAllElements(name)
        .map((element) => element.innerText.trim())
        .where((text) => text.isNotEmpty)
        .firstOrNull;
  }

  static int? _intText(XmlElement element, String name) {
    return int.tryParse(
      element.findAllElements(name).firstOrNull?.innerText.trim() ?? '',
    );
  }

  static int? _soundTempo(XmlElement element) {
    for (final sound in [
      if (element.name.local == 'sound') element,
      ...element.findAllElements('sound'),
    ]) {
      final value = sound.getAttribute('tempo');
      final parsed = double.tryParse(value ?? '');
      if (parsed != null && parsed.isFinite && parsed > 0) {
        return math.max(1, parsed.round());
      }
    }
    return null;
  }

  static int? _metronomeTempo(XmlElement element) {
    const quarterLengths = {
      'maxima': 32.0,
      'long': 16.0,
      'breve': 8.0,
      'whole': 4.0,
      'half': 2.0,
      'quarter': 1.0,
      'eighth': 0.5,
      '16th': 0.25,
      '32nd': 0.125,
      '64th': 0.0625,
      '128th': 0.03125,
      '256th': 0.015625,
      '512th': 0.0078125,
      '1024th': 0.00390625,
    };
    double? beatLength(XmlElement beat) {
      final unit = beat.findElements('beat-unit').firstOrNull?.innerText.trim();
      final length = quarterLengths[unit];
      if (length == null) return null;
      final dots = beat.findElements('beat-unit-dot').length;
      return length * (2 - math.pow(0.5, dots));
    }

    for (final metronome in element.findAllElements('metronome')) {
      final perMinute = double.tryParse(
        metronome.findElements('per-minute').firstOrNull?.innerText.trim() ??
            '',
      );
      var length = beatLength(metronome);
      if (perMinute == null ||
          !perMinute.isFinite ||
          perMinute <= 0 ||
          length == null) {
        continue;
      }
      for (final tied in metronome.findElements('beat-unit-tied')) {
        final tiedLength = beatLength(tied);
        if (tiedLength == null) {
          length = null;
          break;
        }
        length = length! + tiedLength;
      }
      if (length != null) {
        // The playback timeline always stores quarter notes per minute.
        final bpm = perMinute * length;
        if (bpm.isFinite) return math.max(1, bpm.round());
      }
    }
    return null;
  }

  static Set<String> _tieTypes(XmlElement note) {
    return {
      ...note
          .findElements('tie')
          .map((tie) => tie.getAttribute('type'))
          .whereType<String>(),
      ...note
          .findAllElements('tied')
          .map((tie) => tie.getAttribute('type'))
          .whereType<String>(),
    };
  }

  static int _midiFromPitch(XmlElement pitch) {
    const steps = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
    final step = pitch
        .findElements('step')
        .firstOrNull
        ?.innerText
        .trim()
        .toUpperCase();
    final stepSemitone = step == null ? null : steps[step];
    final octave = _intText(pitch, 'octave');
    if (stepSemitone == null || octave == null) {
      throw FormatException(L10n.unsupportedPitch);
    }
    final alter = _pitchAlter(pitch);
    final midi = (octave + 1) * 12 + stepSemitone + alter;
    // The screen keyboard and practice controller accept the 88 piano keys.
    // Reject unreachable targets during import instead of trapping practice.
    if (midi < 21 || midi > 108) {
      throw FormatException(L10n.unsupportedPitch);
    }
    return midi;
  }

  static int _pitchAlter(XmlElement pitch) {
    final text = pitch.findElements('alter').firstOrNull?.innerText.trim();
    if (text == null) return 0;
    // MusicXML semitones are decimals: -1.0 is a flat, while -0.5 requires
    // microtonal playback and cannot be mapped to an ordinary MIDI piano key.
    final value = double.tryParse(text);
    if (value == null ||
        !value.isFinite ||
        value != value.truncateToDouble() ||
        value < -2 ||
        value > 2) {
      throw FormatException(L10n.unsupportedPitch);
    }
    return value.toInt();
  }

  static int _staffOffset(XmlElement pitch, int staff) {
    const steps = {'C': 0, 'D': 1, 'E': 2, 'F': 3, 'G': 4, 'A': 5, 'B': 6};
    final step = pitch
        .findElements('step')
        .firstOrNull
        ?.innerText
        .trim()
        .toUpperCase();
    final stepIndex = step == null ? null : steps[step];
    final octave = _intText(pitch, 'octave');
    if (stepIndex == null || octave == null) {
      throw FormatException(L10n.unsupportedPitch);
    }
    final diatonic = octave * 7 + stepIndex;
    final middleLine = staff == 2 ? 3 * 7 + steps['D']! : 4 * 7 + steps['B']!;
    return diatonic - middleLine;
  }

  static String? _accidentalFor(XmlElement note, XmlElement pitch) {
    final explicit = note
        .findElements('accidental')
        .firstOrNull
        ?.innerText
        .trim();
    if (explicit != null && explicit.isNotEmpty) {
      return switch (explicit) {
        'sharp' => '♯',
        'flat' => '♭',
        'natural' => '♮',
        'double-sharp' => '𝄪',
        'flat-flat' => '𝄫',
        _ => null,
      };
    }
    final alter = _pitchAlter(pitch);
    return switch (alter) {
      1 => '♯',
      -1 => '♭',
      2 => '𝄪',
      -2 => '𝄫',
      _ => null,
    };
  }

  static String? _fingeringFor(XmlElement note) {
    final values = note
        .findAllElements('fingering')
        .map((el) => el.innerText.trim())
        .where((text) => text.isNotEmpty)
        .toList();
    if (values.isEmpty) return null;
    final joined = values.join('-');
    return joined.length <= 7 ? joined : values.first.substring(0, 6);
  }

  static (List<ScorePartSummary>, int) _selectPart(
    XmlDocument document,
    List<XmlElement> partElements, {
    String? selectedPartId,
  }) {
    final scorePartById = <String, XmlElement>{};
    for (final sp in document.findAllElements('score-part')) {
      final id = sp.getAttribute('id')?.trim();
      if (id != null && id.isNotEmpty) {
        scorePartById[id] = sp;
      }
    }

    final summaries = <ScorePartSummary>[];
    final affinities = <int>[];

    for (var idx = 0; idx < partElements.length; idx++) {
      final partEl = partElements[idx];
      final rawId = partEl.getAttribute('id')?.trim();
      final id = (rawId != null && rawId.isNotEmpty) ? rawId : 'P${idx + 1}';
      final meta = rawId == null ? null : scorePartById[rawId];
      final partName = meta
          ?.findElements('part-name')
          .firstOrNull
          ?.innerText
          .trim();
      final abbrev = meta
          ?.findElements('part-abbreviation')
          .firstOrNull
          ?.innerText
          .trim();
      final instName = meta
          ?.findAllElements('instrument-name')
          .firstOrNull
          ?.innerText
          .trim();
      final midiProgram = meta == null ? null : _intText(meta, 'midi-program');
      final midiChannel = meta == null ? null : _intText(meta, 'midi-channel');

      final displayName = [partName, instName, abbrev]
              .whereType<String>()
              .firstWhere((s) => s.isNotEmpty, orElse: () => 'Part ${idx + 1}');

      var maxStaves = 1;
      var playableNotes = 0;
      var unplayableNotes = 0;
      for (final st in partEl.findAllElements('staves')) {
        final parsed = int.tryParse(st.innerText.trim());
        if (parsed != null && parsed > maxStaves) maxStaves = parsed;
      }
      for (final note in partEl.findAllElements('note')) {
        final staffNum = _intText(note, 'staff');
        if (staffNum != null && staffNum > maxStaves) maxStaves = staffNum;
        if (note.findElements('unpitched').isNotEmpty) {
          unplayableNotes++;
          continue;
        }
        final pitch = note.findElements('pitch').firstOrNull;
        if (pitch == null) continue;
        final safeMidi = _trySafeMidiFromPitch(pitch);
        if (safeMidi != null && safeMidi >= 21 && safeMidi <= 108) {
          playableNotes++;
        } else {
          unplayableNotes++;
        }
      }

      final summary = ScorePartSummary(
        id: id,
        name: displayName,
        instrumentName: (instName != null && instName.isNotEmpty)
            ? instName
            : null,
        midiProgram: midiProgram,
        staves: maxStaves,
        noteCount: playableNotes,
      );
      summaries.add(summary);
      affinities.add(
        _partPianoAffinity(
          summary: summary,
          midiChannel: midiChannel,
          unplayableNotes: unplayableNotes,
        ),
      );
    }

    if (selectedPartId != null && selectedPartId.isNotEmpty) {
      final explicitIdx = summaries.indexWhere((s) => s.id == selectedPartId);
      if (explicitIdx != -1) return (summaries, explicitIdx);
    }

    var bestIdx = 0;
    for (var i = 1; i < affinities.length; i++) {
      if (affinities[i] > affinities[bestIdx]) {
        bestIdx = i;
      }
    }
    return (summaries, bestIdx);
  }

  static int _partPianoAffinity({
    required ScorePartSummary summary,
    required int? midiChannel,
    required int unplayableNotes,
  }) {
    var score = 0;
    if (summary.noteCount == 0 || unplayableNotes > 0) score -= 500;
    if (midiChannel == 10) score -= 200;
    if (summary.staves >= 2) score += 60;

    final label = '${summary.name} ${summary.instrumentName ?? ''}'
        .toLowerCase();
    final hasPianoKeyword = RegExp(
      r'(piano|pno|pianoforte|klavier|clavier|фортепиано|рояль|пианино)',
    ).hasMatch(label);
    final hasKeysKeyword = RegExp(
      r'(keyboard|keys|rhodes|wurlitzer|epiano|e\.piano|harpsichord|cembalo|clavinet|celesta|organ|орган|клавиш|клавесин|synth)',
    ).hasMatch(label);
    if (hasPianoKeyword) {
      score += 70;
    } else if (hasKeysKeyword) {
      score += 40;
    } else if (RegExp(
      r'(drum|perc|ударн|vocal|voice|вокал|голос|choir|хор|soprano|alto|tenor|\bbass\b|violin|скрипк|viola|cello|flute|флейт|guitar|гитар|trumpet|труб|sax)',
    ).hasMatch(label)) {
      score -= 25;
    }

    final prog = summary.midiProgram;
    if (prog != null) {
      if (prog >= 1 && prog <= 8) {
        score += 55;
      } else if (prog >= 17 && prog <= 24) {
        score += 25;
      } else if (prog >= 9 && prog <= 16) {
        score += 15;
      }
    }
    score += math.min(20, summary.noteCount ~/ 16);
    return score;
  }

  static int? _trySafeMidiFromPitch(XmlElement pitch) {
    const steps = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
    final step = pitch
        .findElements('step')
        .firstOrNull
        ?.innerText
        .trim()
        .toUpperCase();
    final stepSemitone = step == null ? null : steps[step];
    final octave = _intText(pitch, 'octave');
    if (stepSemitone == null || octave == null) return null;
    final alterText = pitch.findElements('alter').firstOrNull?.innerText.trim();
    var alter = 0;
    if (alterText != null) {
      final parsed = double.tryParse(alterText);
      if (parsed == null ||
          !parsed.isFinite ||
          parsed != parsed.truncateToDouble() ||
          parsed < -2 ||
          parsed > 2) {
        return null;
      }
      alter = parsed.toInt();
    }
    return (octave + 1) * 12 + stepSemitone + alter;
  }

  static List<TempoChange> _extractFallbackTempos(
    XmlElement topPart,
    List<MeasureInfo> targetMeasures,
  ) {
    final result = <TempoChange>[];
    final topMeasures = topPart.findElements('measure').toList();
    final count = math.min(topMeasures.length, targetMeasures.length);
    for (var i = 0; i < count; i++) {
      for (final child in topMeasures[i].children.whereType<XmlElement>()) {
        if (child.name.local == 'direction' || child.name.local == 'sound') {
          final bpm = _soundTempo(child) ?? _metronomeTempo(child);
          if (bpm != null) {
            result.add(TempoChange(targetMeasures[i].startTick, bpm));
          }
        }
      }
    }
    return result;
  }
}
