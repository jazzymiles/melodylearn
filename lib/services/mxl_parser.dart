import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import '../models/piece.dart';
import '../app/l10n.dart';
import 'score_timeline.dart';

class MxlParser {
  static Piece parse(Uint8List bytes, String fallbackName) {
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
    final part = document.findAllElements('part').firstOrNull;
    if (part == null) {
      throw FormatException(L10n.noMusicXmlInMxl());
    }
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
      for (final child in measure.children.whereType<XmlElement>()) {
        if (child.name.local == 'attributes') {
          sourceDivisions = _intText(child, 'divisions') ?? sourceDivisions;
          fifths = _intText(child, 'fifths') ?? fifths;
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
          final isGrace = child.findElements('grace').isNotEmpty;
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
            );
            ScoreElement? chordElement;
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
          elements: scoreElements,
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
      measures: measures,
      scoreMeasures: scoreMeasures,
    );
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
    final archive = ZipDecoder().decodeBytes(bytes);
    final container = archive.findFile('META-INF/container.xml');
    String? scorePath;
    if (container != null) {
      final containerXml = XmlDocument.parse(
        _decodeXml(container.content as List<int>),
      );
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
      scorePath = archive.files
          .where((file) {
            final name = file.name.toLowerCase();
            return file.isFile &&
                !name.startsWith('meta-inf/') &&
                (name.endsWith('.xml') || name.endsWith('.musicxml'));
          })
          .firstOrNull
          ?.name;
    }
    final score = scorePath == null ? null : _findArchiveEntry(archive, scorePath);
    if (score == null || !score.isFile) {
      throw FormatException(L10n.noMusicXmlInMxl());
    }
    return _decodeXml(score.content as List<int>);
  }

  static ArchiveFile? _findArchiveEntry(Archive archive, String rawPath) {
    final direct = archive.findFile(rawPath);
    if (direct != null) return direct;
    final normalized = rawPath
        .replaceAll(r'\', '/')
        .replaceFirst(RegExp(r'^\.?/+'), '');
    final byNormalized = archive.findFile(normalized);
    if (byNormalized != null) return byNormalized;
    final lower = normalized.toLowerCase();
    return archive.files
        .where(
          (file) =>
              file.isFile &&
              file.name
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
}
