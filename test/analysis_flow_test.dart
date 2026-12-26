// Analysis board behaviour: sounds while stepping through a game, the board
// following a running review, and retrying your own mistakes as puzzles.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/audio/sound_service.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/ui/analysis_controller.dart';

import 'move_feedback_test.dart' show FakeEngine, mv;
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
    a.goTo(0); // taking moves back only sounds a piece returning
    await settle(2);
    expect(audio.names, ['capture', 'move', 'move']);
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

  test('a review asked for while another is stopping runs after it', () async {
    a.load(ChessGame.fromPgn('1. d4 d5 2. c4'));
    final first = a.startReview(depth: 14);
    final next = ChessGame.fromPgn('1. e4 e5');
    a.load(next);
    await a.startReview(depth: 14);
    await first;
    await settle();
    expect(a.game, same(next));
    expect(a.reviewing, isFalse);
    expect(a.review!.matches(next), isTrue);
    expect(a.review!.complete, isTrue);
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

  test('the threat is the opponent\'s move if it were their turn', () async {
    // Black to move: ask what White would do. The scripted engine says e4.
    a.load(
      ChessGame.fromFen(
        'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1',
      ),
    );
    await a.toggleThreat();
    expect(a.threat!.san, 'e4');
    await a.toggleThreat();
    expect(a.threat, isNull);
    a.load(ChessGame.fromFen('4k3/8/8/8/8/8/4r3/4K3 w - - 0 1'));
    expect(a.canShowThreat, isFalse); // in check
  });

  group('learn from your mistakes', () {
    setUp(() async {
      a.load(ChessGame.fromPgn('1. e4 e5 2. f3'));
      await a.startReview(depth: 14);
      audio.played.clear();
    });

    test('the blunder becomes a puzzle at the position before it', () {
      expect(a.canRetry, isTrue);
      a.startRetry();
      final r = a.retry!;
      expect(r.moves.single.san, 'f3');
      expect(r.phase, RetryPhase.asking);
      expect(a.ply, 2);
      expect(a.orientation, Side.white);
      expect(a.hidesAnswer, isTrue);
    });

    test('a wrong move is refused, the right one solves it', () async {
      a.startRetry();
      a.userMove(mv('a2a3'));
      expect(a.retry!.phase, RetryPhase.wrong);
      expect(a.retry!.wrongSan, 'a3');
      expect(a.ply, 2);
      expect(a.variation, isNull); // the board did not take the move
      await settle(2);
      a.userMove(mv('g1f3'));
      expect(a.retry!.phase, RetryPhase.solved);
      expect(a.retry!.found, 1);
      expect(a.hidesAnswer, isFalse);
      expect(a.ply, 3);
      await settle(2);
      expect(audio.names, ['wrong', 'move+correct']);
      a.retryNext();
      expect(a.retry!.finished, isTrue);
      a.exitRetry();
      expect(a.retry, isNull);
    });

    test('showing the solution plays it without counting it', () {
      a.startRetry();
      a.retryShowSolution();
      expect(a.retry!.phase, RetryPhase.shown);
      expect(a.retry!.found, 0);
      expect(a.variation!.plies.last.san, 'Nf3');
    });
  });
}
