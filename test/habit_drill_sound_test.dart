// Habit Drill answers make the puzzle sounds through the real SoundService,
// so the Sound settings (master switch, "Puzzle feedback") are respected.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/audio/sound_service.dart';
import 'package:ply/audio/sounds.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/habit_drill.dart';

import 'habit_drill_feedback_test.dart' show withPv;
import 'habit_drill_test.dart' show mv;
import 'sound_test.dart' show FakeAudio, DiskAssets;

void main() {
  late Directory dir;
  late Settings settings;
  late FakeAudio audio;
  late SoundService sound;
  var now = DateTime(2026);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ply_hd_sound');
    settings = Settings(dir);
    audio = FakeAudio();
    sound = SoundService(
      settings,
      audio,
      clock: () => now = now.add(const Duration(seconds: 1)),
      assets: DiskAssets(),
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  HabitDrill drill(int positions) => HabitDrill([
    for (var i = 0; i < positions; i++) withPv(),
  ], sound: (x, {after}) => unawaited(sound.play(x, after: after)));

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  /// Until [sounds] have played: each loads from a file, which takes longer on
  /// a busy machine, and a newer sound replaces one that is still loading.
  Future<void> heard(int sounds) async {
    final limit = Stopwatch()..start();
    do {
      await settle();
    } while (audio.names.length < sounds && limit.elapsed.inSeconds < 10);
  }

  test('right, solved, wrong and hint each play their own sound', () async {
    final d = drill(2);
    d.hint();
    await heard(1);
    await d.play(mv('g2g3'));
    await heard(2);
    d.tryAgain();
    await d.play(mv('b1d2'));
    await heard(3);
    d.next();
    await d.play(mv('b1d2'));
    await heard(4);
    expect(audio.names, ['hint', 'move+wrong', 'move+correct', 'move+solved']);
  });

  test(
    'muting Puzzle feedback silences them; piece sounds are untouched',
    () async {
      settings.mutedSounds.add(SoundCategory.puzzles);
      final d = drill(1);
      await d.play(mv('b1d2'));
      await settle();
      expect(audio.names, ['move']);
      audio.played.clear();
      // The master switch silences everything.
      settings.mutedSounds.clear();
      settings.soundOn = false;
      final e = drill(1);
      await e.play(mv('b1d2'));
      await settle();
      expect(audio.played, isEmpty);
    },
  );
}
