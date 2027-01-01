/// The recorded sounds: all of Piano, Strings, Stone and Clockwork, and the
/// draw and puzzle cues of Board. They are finished WAV files in
/// assets/sounds, cut from real CC0 recordings (see SOURCES.md). Nothing here makes sound: a missing file means silence.
library;

import 'dart:typed_data';

import 'sounds.dart';
import 'synth.dart' show mixPair, wavBytes;

/// Whether [sfx] of [theme] is a recording in assets/sounds. Only Board's
/// piece sounds are not: they come from synth.dart.
bool isRecorded(SoundTheme theme, Sfx sfx) =>
    theme != SoundTheme.board ||
    sfx == Sfx.draw ||
    sfx.category == SoundCategory.puzzles;

/// How many takes of [sfx] a theme has, so a long game does not repeat one
/// sample. Signals have one, and so has Board, which varies the speed of its
/// piece sounds instead.
int takesOf(SoundTheme theme, Sfx sfx) => switch (sfx) {
  _ when theme == SoundTheme.board => 1,
  Sfx.move => 4,
  Sfx.capture => 3,
  Sfx.castle => 2,
  _ => 1,
};

/// The asset with recording [take] (from 0) of [sfx] in [theme].
String soundAsset(SoundTheme theme, Sfx sfx, int take) =>
    'assets/sounds/${theme.name}/${sfx.name}_${take + 1}.wav';

/// [wav] followed by [verdict], the sound of [sfx], as one WAV file: the
/// piece landing, then what it led to.
Uint8List joinWavs(Uint8List wav, Uint8List verdict, Sfx sfx) =>
    wavBytes(mixPair(samplesOf(wav), samplesOf(verdict), sfx));

/// The samples of one of kiv's own WAV files (16-bit mono, 44-byte header),
/// each between −1 and 1.
Float64List samplesOf(Uint8List wav) {
  final data = ByteData.sublistView(wav, 44);
  return Float64List.fromList([
    for (var i = 0; i + 1 < data.lengthInBytes; i += 2)
      data.getInt16(i, Endian.little) / 32767,
  ]);
}
