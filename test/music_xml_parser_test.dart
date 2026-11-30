import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/main.dart';

void main() {
  Piece parseFixture(String name) {
    final bytes = File('musicfiles/$name').readAsBytesSync();
    return MxlParser.parse(Uint8List.fromList(bytes), name);
  }

  test('engraving measures are preserved separately from practice events', () {
    final piece = parseFixture(
      'Fur_Elise_-_Beethoven_-_for_beginner_piano.mxl',
    );

    expect(piece.scoreMeasures, hasLength(piece.measures.length));
    expect(piece.scoreMeasures, isNotEmpty);
    expect(
      piece.scoreMeasures.expand((measure) => measure.elements),
      contains(predicate<ScoreElement>((element) => element.isRest)),
    );
    expect(piece.events.every((event) => event.noteDetails.isNotEmpty), isTrue);
  });

  test('MusicXML voices, staves, ties, and beams survive parsing', () {
    final gnossienne = parseFixture('Gnossienne_No._1.mxl');
    final details = gnossienne.events.expand((event) => event.noteDetails);

    expect(details.map((detail) => detail.staff).toSet(), containsAll([1, 2]));
    expect(
      details.map((detail) => detail.voice).toSet().length,
      greaterThan(1),
    );
    expect(details.any((detail) => detail.tieStart || detail.tieStop), isTrue);
    expect(details.any((detail) => detail.beams.isNotEmpty), isTrue);
  });

  test('rests remain on their source staff and are not synthesized', () {
    final piece = parseFixture('Gymnopdie_No._1__Satie.mxl');
    final rests = piece.scoreMeasures
        .expand((measure) => measure.elements)
        .where((element) => element.isRest)
        .toList();
    final sourceRestCount = RegExp(
      r'<rest(?:\s|/|>)',
    ).allMatches(piece.rawXml).length;

    expect(rests, hasLength(sourceRestCount));
    expect(rests.every((rest) => rest.notes.isEmpty), isTrue);
    expect(rests.every((rest) => rest.staff == 1 || rest.staff == 2), isTrue);
  });

  test('Mutopia scores retain their playback meter and printed barlines', () {
    final gymnopedie = parseFixture('Gymnopdie_No._1__Satie.mxl');
    expect(gymnopedie.printedTimeSignature, '3/4');
    expect(gymnopedie.scoreMeasures, hasLength(47));
    // The first 31 bars are played twice, with a different ending each time.
    expect(gymnopedie.totalTicks, 78 * 3 * gymnopedie.divisions);

    final gnossienne = parseFixture('Gnossienne_No._1.mxl');
    expect(gnossienne.timeSignature, '4/4');
    expect(gnossienne.printedTimeSignature, isNull);
    expect(gnossienne.scoreMeasures.first.showEndBarline, isFalse);
    expect(gnossienne.scoreMeasures.last.showEndBarline, isTrue);
  });
}
