// Decodes every generated sound with the real audio engine, at volume 0.
// Opt-in because it needs an audio device:
//   PLY_AUDIO=1 flutter test test/audio_engine_test.dart
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/audio/recorded.dart';
import 'package:ply/audio/sound_service.dart';
import 'package:ply/audio/sounds.dart';
import 'package:ply/audio/synth.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // The engine asks for a temp folder, which has no plugin in tests.
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => Directory.systemTemp.path,
  );
  test(
    'the audio engine loads and plays every sound',
    () async {
      final backend = SoloudBackend();
      for (final theme in SoundTheme.values) {
        for (final sfx in Sfx.values) {
          final board = theme == SoundTheme.board;
          for (var take = 0; take < (board ? 1 : takesOf(sfx)); take++) {
            final s = await backend.load(
              '${theme.name}_${sfx.name}_$take.wav',
              board
                  ? boardWav(sfx)
                  : File(soundAsset(theme, sfx, take)).readAsBytesSync(),
            );
            backend.play(s, 0, speed: 1.02);
          }
        }
      }
    },
    skip: Platform.environment['PLY_AUDIO'] == null
        ? 'PLY_AUDIO not set'
        : null,
  );
}
