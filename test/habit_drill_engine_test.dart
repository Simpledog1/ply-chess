// The habit drill graded by a real Stockfish. Skipped unless STOCKFISH_PATH is
// set:  STOCKFISH_PATH=/path/to/stockfish flutter test test/habit_drill_engine_test.dart
import 'dart:io';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/engine/uci.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/remediation.dart';

/// White (to move) mates with the queen from anywhere safe.
const queenFen = '8/8/8/4k3/8/8/Q7/4K3 w - - 0 1';

/// White has two rooks against a lone king: nearly every move wins.
const rooksFen = '8/8/8/8/3k4/8/8/R3K2R w - - 0 1';

NormalMove mv(String uci) => Move.parse(uci)! as NormalMove;

void main() {
  final path = Platform.environment['STOCKFISH_PATH'];
  final skip = path == null ? 'STOCKFISH_PATH not set' : null;
  late UciEngine engine;
  late MoveEvaluator evaluate;
  var searches = 0;

  setUpAll(() async {
    if (path == null) return;
    engine = UciEngine(await ProcessTransport.start(path));
    await engine.init(threads: 1, hashMb: 16);
    final real = engineEvaluator(engine, depth: 14);
    evaluate = (fen, mover) {
      searches++;
      return real(fen, mover);
    };
  });
  tearDownAll(() async {
    if (path != null) await engine.dispose();
  });

  /// A position whose "best" move is [best] (the engine's own score for it).
  Future<HabitPosition> item(
    String fen,
    String best,
    String played, {
    HabitId habit = HabitId.reflexiveTrade,
  }) async {
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    final win = await evaluate(pos.play(mv(best)).fen, pos.turn);
    return HabitPosition(
      habit: habit,
      gameId: 'g',
      ply: 30,
      fen: fen,
      playedSan: 'x',
      playedUci: played,
      bestUci: best,
      bestSan: pos.makeSan(mv(best)).$2,
      bestWin: win!.win,
      loss: 10,
      beforeLabel: '+9.00',
      afterLabel: '0.00',
    );
  }

  test(
    'the best move passes and the game move fails, without a search',
    () async {
      final it = await item(queenFen, 'a2a3', 'a2e6');
      final d = HabitDrill([it, it], evaluate: evaluate);
      searches = 0;
      await d.play(mv('a2a3'));
      expect(d.passed, isTrue);
      d.next();
      await d.play(mv('a2e6'));
      expect(d.passed, isFalse);
      expect(d.message, contains('move from your game'));
      expect(searches, 0);
    },
    skip: skip,
  );

  test(
    'another winning move is within 3 points; a hung queen is not',
    () async {
      final it = await item(queenFen, 'a2a3', 'a2a4');
      final ok = HabitDrill([it], evaluate: evaluate);
      await ok.play(mv('a2b3'));
      expect(ok.passed, isTrue, reason: ok.message);
      expect(ok.message, contains('holds'));

      final bad = HabitDrill([it], evaluate: evaluate);
      await bad.play(mv('a2e6')); // the king takes the queen: a draw
      expect(bad.passed, isFalse);
      expect(bad.message, contains('gives up'));
      expect(bad.wrong, 1);
    },
    skip: skip,
  );

  test('a fine move that is the habit gets a free retry', () async {
    // The engine would play the king; a rook move wins just as surely.
    final it = await item(rooksFen, 'e1e2', 'h1h2', habit: HabitId.passiveKing);
    final d = HabitDrill([it], evaluate: evaluate);
    await d.play(mv('a1a2'));
    expect(d.state, DrillState.asking, reason: d.message);
    expect(d.message, contains('habit'));
    expect(d.wrong, 0);
    await d.play(mv('e1e2'));
    expect(d.passed, isTrue);
    expect(d.right, 1);
  }, skip: skip);

  test('a check that is reset does not leak into the next answer', () async {
    final it = await item(queenFen, 'a2a3', 'a2a4');
    var stops = 0;
    final d = HabitDrill(
      [it],
      evaluate: evaluate,
      cancelSearch: () {
        stops++;
        engine.stop();
      },
    );
    final pending = d.play(mv('a2b3'));
    expect(d.checking, isTrue);
    d.reset();
    await pending;
    expect(stops, 1);
    expect(d.state, DrillState.asking);
    expect(d.passed, isFalse);
    // The engine is free again and answers the next try.
    await d.play(mv('a2b3'));
    expect(d.passed, isTrue, reason: d.message);
  }, skip: skip);
}
