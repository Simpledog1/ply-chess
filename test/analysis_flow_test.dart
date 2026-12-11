// Analysis board behaviour: sounds while stepping through a game, the board
// following a running review, and retrying your own mistakes as puzzles.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/audio/sound_service.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/ui/analysis_controller.dart';

import 'move_feedback_test.dart' show FakeEngine;
import 'sound_test.dart' show FakeAudio;

void main() {
  late Directory dir;
  late FakeAudio audio;
  late AnalysisController a;

  /// Lets timers, the scripted engine and async sound loading run.
  Future<void> settle([int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ply_flow');
    audio = FakeAudio();
    var t = DateTime(2026);
    final fake = FakeEngine({
      '': ('cp 20', 'e2e4'),
      'e2e4': ('cp -30', 'e7e5'),
      'e2e4 e7e5': ('cp 30', 'g1f3'),
      'e2e4 e7e5 f2f3': ('cp 250', 'd8h4'), // Black to move and much better
    });
    final settings = Settings(dir);
    a = AnalysisController(
      engine: EngineService(connect: () async => fake),
      store: GameStore(dir),
      settings: settings,
      // A clock that always moves on, so the same sound twice is not
      // taken for one event reported twice.
      sound: SoundService(
        settings,
        audio,
        clock: () => t = t.add(const Duration(seconds: 1)),
      ),
    );
  });
  tearDown(() {
    a.dispose();
    dir.deleteSync(recursive: true);
  });

  test('stepping through a game plays the sound of each move', () async {
    a.load(ChessGame.fromPgn('1. e4 d5 2. exd5'));
    a.goTo(3);
    await settle(2);
    a.goTo(1);
    await settle(2);
    a.goTo(0); // the start position has no move to sound
    await settle(2);
    expect(audio.names, ['capture', 'move']);
  });

  test('the board follows the position being analysed', () async {
    a.load(ChessGame.fromPgn('1. e4 e5 2. f3'));
    final seen = <int>[];
    a.addListener(() {
      if (seen.isEmpty || seen.last != a.ply) seen.add(a.ply);
    });
    await a.startReview(depth: 14);
    expect(a.ply, 3);
    expect(seen, containsAllInOrder([0, 1, 2, 3]));
  });

  test('navigating by hand stops the board from following', () async {
    a.load(ChessGame.fromPgn('1. e4 e5 2. f3'));
    var jumped = false;
    a.addListener(() {
      if (!jumped && a.ply == 1) {
        jumped = true;
        a.goTo(0);
      }
    });
    await a.startReview(depth: 14);
    expect(a.ply, 0);
  });
}
