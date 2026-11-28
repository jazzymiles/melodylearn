import 'package:flutter/material.dart';
import 'app/app.dart';

export 'app/app.dart';
export 'app/l10n.dart';
export 'models/piece.dart';
export 'models/music_helpers.dart';
export 'services/mxl_parser.dart';
export 'services/midi_decoder.dart';
export 'features/practice/practice_screen.dart';
export 'features/piano/piano_keyboard.dart';
export 'features/score/score_view.dart';
export 'features/trainer/sight_reading_controller.dart';
export 'features/trainer/sight_reading_models.dart';
export 'features/trainer/sight_reading_view.dart';

void main() => runApp(const MelodyLearnApp());
