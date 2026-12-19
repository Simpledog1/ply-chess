// What Habit Drill shows and plays after each answer: the move stays on the
// board, the right sound, a plain-English reason, and a line to demonstrate.
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/audio/sounds.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/puzzle.dart';
import 'package:ply/training/remediation.dart';
import 'package:ply/training/training_controller.dart' show MoveFeedback;

import 'habit_drill_test.dart' show item, mv, prevFen, quiet;

/// The game position with the stored review lines filled in.
HabitPosition withPv({List<String> reply = const ['c8b7']}) {
  final base = item();
  return HabitPosition(
    habit: base.habit,
    gameId: base.gameId,
    ply: base.ply,
    fen: base.fen,
    playedSan: base.playedSan,
    playedUci: base.playedUci,
    bestUci: base.bestUci,
    bestSan: base.bestSan,
    bestWin: base.bestWin,
    loss: base.loss,
    beforeLabel: base.beforeLabel,
    afterLabel: base.afterLabel,
    prevFen: prevFen,
    prevUci: 'b8d7',
    bestPv: const ['b1d2', 'c8b7', 'd2f1'],
    replyPv: reply,
  );
}

MoveEvaluator answering(double win, [List<String> pv = const ['c8b7']]) =>
    (fen, mover) async => (win: win, pv: pv);

void main() {
  late List<Sfx> heard;
  setUp(() => heard = []);

  HabitDrill drill(List<HabitPosition> items, {MoveEvaluator? evaluate}) =>
      HabitDrill(
        items,
        evaluate: evaluate,
        sound: (x, {after}) => heard.add(x),
      );

  test('the best move stays on the board, green, with the correct sound', () async {
    final d = drill([withPv(), withPv()]);
    await d.play(mv('b1d2'));
    expect(d.passed, isTrue);
    expect(d.feedback, MoveFeedback.correct);
    expect(heard, [Sfx.correct]);
    expect(d.headline, 'Great move!');
    expect(d.shownUci, 'b1d2');
    expect(d.boardPosition.board.pieceAt(Square.fromName('d2')), isNotNull);
    // "See follow-up": the opponent's reply and the next move, as a green demo.
    expect(d.demo!.good, isTrue);
    expect(d.demo!.moves, hasLength(2));
  });

  test('the last position plays the solved sound', () async {
    final d = drill([withPv()]);
    await d.play(mv('b1d2'));
    expect(d.feedback, MoveFeedback.solved);
    expect(heard, [Sfx.solved]);
  });

  test(
    'your game move fails: wrong sound, red, and the stored refutation',
    () async {
      final d = drill([withPv()]);
      await d.play(mv('g2g3'));
      expect(d.passed, isFalse);
      expect(d.feedback, MoveFeedback.wrong);
      expect(heard, [Sfx.wrong]);
      expect(d.shownUci, 'g2g3');
      expect(d.demo, isNotNull); // no search was needed
      expect(d.demo!.good, isFalse);
      expect(d.reason, isNotEmpty);
      expect(d.reason, isNot(contains('Stockfish')));
    },
  );

  test(
    'try again puts the position back; it stays missed and earns no credit',
    () async {
      final d = drill([withPv()]);
      await d.play(mv('g2g3'));
      d.tryAgain();
      expect(d.state, DrillState.asking);
      expect(d.shown, isNull);
      expect(d.demo, isNull);
      expect(d.wrong, 1);
      await d.play(mv('b1d2'));
      expect(d.passed, isTrue);
      expect(d.right, 0);
      expect(d.wrong, 1);
    },
  );

  test(
    'a wrong quiet move is punished with the line from its own check',
    () async {
      final d = drill([withPv()], evaluate: answering(40));
      await d.play(mv('a2a3'));
      expect(d.checking, isFalse);
      expect(d.passed, isFalse);
      expect(d.demo!.moves.map((m) => (m as NormalMove).uci), ['c8b7']);
      expect(d.message, contains('gives up 13 points'));
    },
  );

  test(
    'without a free engine a wrong move still gets a plain sentence',
    () async {
      final d = drill([withPv()]);
      await d.play(mv('a2a3'));
      expect(d.passed, isFalse);
      expect(d.demo, isNull);
      expect(d.reason, isNotEmpty);
    },
  );

  test('the move stays on the board while the engine checks', () async {
    final d = drill([withPv()], evaluate: answering(53));
    final pending = d.play(mv('a2a3'));
    expect(d.checking, isTrue);
    expect(d.shown, isNotNull);
    await pending;
    expect(d.shown, isNotNull); // and it passed
    expect(d.headline, 'Solid choice');
    expect(heard, [Sfx.solved]);
  });

  test(
    'a fine move that repeats the habit is amber, with the quiet sound',
    () async {
      final d = drill([withPv(), withPv()], evaluate: answering(52));
      await d.play(mv('d4e5')); // an equal trade: the habit again
      expect(d.state, DrillState.asking);
      expect(d.feedback, MoveFeedback.retry);
      expect(heard, [Sfx.hint]);
      expect(d.shown, isNull); // back on the start position for the retry
      expect(d.shownUci, 'd4e5'); // its squares are marked amber
      expect(d.headline, contains('habit'));
      expect(d.wrong, 0);
    },
  );

  test('a stale check makes no sound', () async {
    final d = drill([withPv()], evaluate: answering(53));
    final pending = d.play(mv('a2a3'));
    d.reset();
    await pending;
    expect(heard, isEmpty);
    expect(d.feedback, MoveFeedback.none);
  });

  test('a hint costs first-try credit', () async {
    final d = drill([withPv(), withPv()]);
    d.hint();
    expect(d.hintFrom, Square.fromName('b1'));
    expect(d.hintMove, isNull);
    d.hint();
    expect((d.hintMove as NormalMove).to, Square.fromName('d2'));
    expect(heard, [Sfx.hint, Sfx.hint]);
    await d.play(mv('b1d2'));
    expect(d.passed, isTrue);
    expect(d.right, 0);
  });

  test(
    'giving up shows the better move as a green demo and counts as missed',
    () {
      final d = drill([withPv()]);
      d.giveUp();
      expect(d.state, DrillState.answered);
      expect(d.passed, isFalse);
      expect(d.wrong, 1);
      expect(d.feedback, MoveFeedback.solution);
      expect(d.demo!.good, isTrue);
      expect(d.demo!.moves.first, mv('b1d2'));
    },
  );

  test('the stored lines survive the blunder queue', () {
    final it = withPv();
    final back = HabitPosition.fromBlunder(
      Puzzle(
        id: it.blunderId,
        source: 'own',
        fen: prevFen,
        moves: const ['b8d7', 'b1d2'],
        rating: 0,
        themes: const [],
        importedAt: DateTime(2026),
      ),
      it.playedSan,
      it.toMeta(),
    )!;
    expect(back.fen, quiet);
    expect(back.bestPv, it.bestPv);
    expect(back.replyPv, it.replyPv);
    // Positions saved before the lines existed still load.
    final old = it.toMeta()
      ..remove('bpv')
      ..remove('rpv');
    expect(
      HabitPosition.fromBlunder(
        Puzzle(
          id: it.blunderId,
          source: 'own',
          fen: prevFen,
          moves: const ['b8d7', 'b1d2'],
          rating: 0,
          themes: const [],
          importedAt: DateTime(2026),
        ),
        it.playedSan,
        old,
      )!.replyPv,
      isEmpty,
    );
  });

  test('the habit repeat check really is the habit', () {
    expect(
      repeatsHabit(
        HabitId.reflexiveTrade,
        Chess.fromSetup(Setup.parseFen(quiet)),
        Side.white,
        mv('d4e5'),
        'b1d2',
      ),
      isTrue,
    );
  });
}
