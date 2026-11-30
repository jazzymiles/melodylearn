import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melodylearn/app/l10n.dart';
import 'package:melodylearn/models/piece.dart';
import 'package:melodylearn/services/mxl_parser.dart';

Piece parseFixture(String filename) {
  final bytes = File('test/fixtures/mxl/$filename').readAsBytesSync();
  return MxlParser.parse(bytes, filename);
}

void main() {
  test('MXL imports a stored score through a deflated container', () {
    final piece = parseFixture('stored-score.mxl');

    expect(piece.title, 'Test Etude');
    expect(piece.events.single.notes, [64]);
  });

  // Both archives open with the test password "fixture". The first was
  // encrypted with libarchive's WinZip AES-256 writer. Info-ZIP encrypted
  // only notes.txt in the second, leaving the score and manifest readable.
  for (final filename in ['aes-score.mxl', 'zipcrypto-attachment.mxl']) {
    test('MXL rejects encryption in $filename', () {
      expect(
        () => parseFixture(filename),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            L10n.encryptedMxl,
          ),
        ),
      );
    });
  }
}
