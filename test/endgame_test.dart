// Endgame drills: attempts are judged rightly.
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/training/endgame_catalog.dart';
import 'package:ply/training/endgames.dart';

NormalMove mv(String u) => Move.parse(u)! as NormalMove;

EndgameGame game(
  String fen,
  EndgameGoal goal, {
  EndgameFinish finish = EndgameFinish.convert,
  int holdMoves = 25,
}) => EndgameGame(
  EndgameDrill(
    id: 't',
    title: 't',
    goal: goal,
    fen: fen,
    hint: '',
    finish: finish,
    holdMoves: holdMoves,
  ),
);

void main() {
  test('mate wins, stalemate and a thrown win lose', () {
    const fen = '7k/8/5K2/8/8/8/6Q1/8 w - - 0 1';
    final mate = game(fen, EndgameGoal.win, finish: EndgameFinish.mate)
      ..play(mv('g2g7'));
    expect(mate.result, EndgameResult.success);

    final stale = game(fen, EndgameGoal.win, finish: EndgameFinish.mate)
      ..play(mv('g2g6'));
    expect(stale.result, EndgameResult.failure);
    expect(stale.reason, startsWith('Stalemate'));

    final slip = game(
      '4k3/8/8/8/8/8/8/3QK3 w - - 0 1',
      EndgameGoal.win,
      finish: EndgameFinish.mate,
    )..play(mv('d1d7'));
    slip.judge(const Eval.cp(0));
    expect(slip.result, EndgameResult.failure);
  });

  test('a queen that survives the reply completes a promotion', () {
    final g = game('7k/4P3/8/8/8/8/8/K7 w - - 0 1', EndgameGoal.win)
      ..play(
        const NormalMove(from: Square.e7, to: Square.e8, promotion: Role.queen),
      );
    // Checkmate is not needed: the queen only has to outlive the reply.
    if (!g.over) g.play(mv('h8g7'));
    expect(g.result, EndgameResult.success);
  });

  test('a mating drill is not won by queening alone', () {
    final g =
        game(
          '7k/4P3/8/8/8/8/8/K7 w - - 0 1',
          EndgameGoal.win,
          finish: EndgameFinish.mate,
        )..play(
          const NormalMove(
            from: Square.e7,
            to: Square.e8,
            promotion: Role.queen,
          ),
        );
    if (!g.over) g.play(mv('h8g7'));
    expect(g.result, EndgameResult.playing);
  });

  test('capturing the last enemy piece converts a won ending', () {
    final g = game('7k/8/8/8/8/8/6r1/K5R1 w - - 0 1', EndgameGoal.win)
      ..play(mv('g1g2'));
    expect(g.result, EndgameResult.success);
    expect(g.reason, startsWith('Every enemy piece'));
  });

  test('a bare enemy king at the start is not a captured army', () {
    final g = game('4k3/8/8/8/8/8/P6R/4K3 w - - 0 1', EndgameGoal.win)
      ..play(mv('h2h3'));
    expect(g.over, isFalse);
  });

  test('a defender who loses the draw is told at once', () {
    final g = EndgameGame(
      endgameDrills.firstWhere((d) => d.id == 'king-pawn-draw-1'),
    )..play(mv('e8d8'));
    g.judge(Eval.mate(12, whiteMates: true));
    expect(g.result, EndgameResult.failure);
  });

  test('a draw is held after the set number of moves', () {
    final g = game(
      '4k3/8/8/8/8/8/8/4K2R b - - 0 1',
      EndgameGoal.draw,
      holdMoves: 2,
    )..play(mv('e8d8'));
    expect(g.over, isFalse);
    g
      ..play(mv('h1h2'))
      ..play(mv('d8e8'))
      ..play(mv('h2h3'));
    expect(g.result, EndgameResult.success);
    expect(g.reason, startsWith('You held'));
  });

  test('a draw drill with no enemy pawn is not won by the pawn rule', () {
    final g = game('4k3/8/8/8/8/8/8/4K2R b - - 0 1', EndgameGoal.draw)
      ..play(mv('e8d8'));
    expect(g.over, isFalse);
  });
  test('take back restores the position and costs a clean solve', () {
    const fen = '4k3/8/8/8/8/8/8/R3K3 w - - 0 1';
    final g = game(fen, EndgameGoal.win, finish: EndgameFinish.mate)
      ..play(mv('a1a7'))
      ..play(mv('e8d8'));
    expect(g.canTakeBack, isTrue);
    expect(g.clean, isTrue);
    expect(g.takeBack(), isTrue);
    expect(g.position.fen, startsWith('4k3/8/8/8/8/8/8/R3K3 w'));
    expect(g.moves, isEmpty);
    expect(g.playerMoves, 0);
    expect(g.canTakeBack, isFalse);
    expect(g.takeBack(), isFalse);
    expect(g.clean, isFalse);
    expect(g.revision, 1);
  });

  test('a take back after a lost game reopens it', () {
    final g = game('4k3/8/4K3/8/8/8/8/R7 w - - 0 1', EndgameGoal.win)
      ..play(mv('a1a2'));
    g.judge(const Eval.cp(0));
    expect(g.result, EndgameResult.failure);
    g.takeBack();
    expect(g.result, EndgameResult.playing);
    expect(g.reason, isNull);
  });

  test('a hint also costs a clean solve', () {
    final g = game('4k3/8/8/8/8/8/8/R3K3 w - - 0 1', EndgameGoal.win);
    expect(g.clean, isTrue);
    g.hints++;
    expect(g.clean, isFalse);
  });

  test('the other side is practised, and only mate or a draw ends it', () {
    final drill = EndgameDrill(
      id: 't',
      title: 't',
      goal: EndgameGoal.draw,
      fen: '7k/8/6K1/8/8/8/8/R7 b - - 0 1',
      hint: '',
      holdMoves: 1,
    );
    final g = EndgameGame(drill, player: Side.white);
    expect(g.practice, isTrue);
    expect(g.clean, isFalse);
    g
      ..play(mv('h8g8'))
      ..play(mv('a1a8'));
    expect(g.result, EndgameResult.success);
    expect(g.reason, 'Checkmate!');
    // Neither the hold rule nor the engine's verdict applies.
    final h = EndgameGame(drill, player: Side.white)..play(mv('h8g8'));
    h.judge(const Eval.cp(-900));
    expect(h.over, isFalse);
  });

  test('a win drill tolerates a modest edge but not a thrown win', () {
    const fen = '4k3/8/8/8/8/8/8/R3K3 w - - 0 1';
    // +2.1 is about 68%: still a win.
    final ok = game(fen, EndgameGoal.win)..play(mv('a1a7'));
    ok.judge(const Eval.cp(210));
    expect(ok.over, isFalse);
    // Level is not.
    final slip = game(fen, EndgameGoal.win)..play(mv('a1a7'));
    slip.judge(const Eval.cp(0));
    expect(slip.result, EndgameResult.failure);
  });
}
