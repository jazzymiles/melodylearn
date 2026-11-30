/// Real-time chord and slash-inversion detector for held MIDI notes.
class ChordDetector {
  static const List<(Set<int> intervals, String suffix, int baseScore)>
  _templates = [
    ({0, 4, 7}, '', 30),
    ({0, 3, 7}, 'm', 30),
    ({0, 3, 6}, 'dim', 28),
    ({0, 4, 8}, 'aug', 27),
    ({0, 2, 7}, 'sus2', 25),
    ({0, 5, 7}, 'sus4', 26),
    ({0, 4, 7, 11}, 'maj7', 36),
    ({0, 3, 7, 10}, 'm7', 36),
    ({0, 4, 7, 10}, '7', 36),
    ({0, 3, 6, 10}, 'm7♭5', 35),
    ({0, 3, 6, 9}, 'dim7', 35),
    ({0, 3, 7, 11}, 'm(maj7)', 34),
    ({0, 5, 7, 10}, '7sus4', 33),
    ({0, 4, 7, 9}, '6', 31),
    ({0, 3, 7, 9}, 'm6', 31),
    ({0, 2, 4, 7}, 'add9', 33),
    ({0, 2, 3, 7}, 'm(add9)', 33),
    ({0, 2, 4, 7, 11}, 'maj9', 38),
    ({0, 2, 3, 7, 10}, 'm9', 38),
    ({0, 2, 4, 7, 10}, '9', 38),
    ({0, 2, 4, 7, 9}, '6/9', 36),
    // Common shell voicings (omitted 5th)
    ({0, 4, 11}, 'maj7', 22),
    ({0, 4, 10}, '7', 22),
    ({0, 3, 10}, 'm7', 21),
    ({0, 2, 4, 11}, 'maj9', 29),
    ({0, 2, 3, 10}, 'm9', 29),
    ({0, 2, 4, 10}, '9', 29),
  ];

  static String? detect(Iterable<int> midiNotes, {int fifths = 0}) {
    final sorted = midiNotes.where((m) => m >= 0 && m <= 127).toList()..sort();
    if (sorted.length < 2) return null;

    final bassPc = sorted.first % 12;
    final pcs = <int>{for (final m in sorted) m % 12};
    if (pcs.length < 2) return null;

    // 2-pitch-class power chord (root + perfect 5th).
    if (pcs.length == 2) {
      for (final root in pcs) {
        final other = pcs.firstWhere((p) => p != root);
        if ((other - root + 12) % 12 == 7 && root == bassPc) {
          return '${_pitchClassName(root, fifths)}5';
        }
      }
      return null;
    }

    int? bestRoot;
    String? bestSuffix;
    var bestScore = -1;

    for (final root in pcs) {
      final rel = <int>{for (final pc in pcs) (pc - root + 12) % 12};
      for (final (template, suffix, baseScore) in _templates) {
        if (rel.length == template.length && rel.containsAll(template)) {
          // Prefer root-position interpretation when ambiguous (e.g. Am7 vs C6).
          final rootBonus = root == bassPc ? 10 : 0;
          final score = baseScore + rootBonus;
          if (score > bestScore) {
            bestScore = score;
            bestRoot = root;
            bestSuffix = suffix;
          }
        }
      }
    }

    if (bestRoot == null || bestSuffix == null) return null;
    final rootName = _pitchClassName(bestRoot, fifths);
    if (bassPc == bestRoot) {
      return '$rootName$bestSuffix';
    }
    final bassName = _pitchClassName(bassPc, fifths);
    return '$rootName$bestSuffix/$bassName';
  }

  static String _pitchClassName(int pc, int fifths) {
    final normalized = (pc % 12 + 12) % 12;
    if (fifths < 0) {
      const flats = [
        'C',
        'D♭',
        'D',
        'E♭',
        'E',
        'F',
        'G♭',
        'G',
        'A♭',
        'A',
        'B♭',
        'B',
      ];
      return flats[normalized];
    }
    if (fifths >= 4) {
      const sharps = [
        'C',
        'C♯',
        'D',
        'D♯',
        'E',
        'F',
        'F♯',
        'G',
        'G♯',
        'A',
        'A♯',
        'B',
      ];
      return sharps[normalized];
    }
    // Standard readable chord symbols for neutral/moderate sharp keys.
    const readable = [
      'C',
      'C♯',
      'D',
      'E♭',
      'E',
      'F',
      'F♯',
      'G',
      'G♯',
      'A',
      'B♭',
      'B',
    ];
    return readable[normalized];
  }
}
