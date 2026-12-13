// Endgame drills: every position is legal and attempts are judged rightly.
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/training/endgames.dart';

NormalMove mv(String u) => Move.parse(u)! as NormalMove;

EndgameGame game(String fen, EndgameGoal goal) =>
    EndgameGame(EndgameDrill('t', goal, fen, ''));

void main() {
  test('every drill is a legal, unfinished position', () {
    for (final d in endgameDrills) {
      final g = EndgameGame(d);
      expect(g.position.isGameOver, isFalse, reason: d.title);
      expect(g.playersTurn, isTrue, reason: d.title);
    }
  });

  test('mate wins, stalemate and a thrown win lose', () {
    final mate = game('7k/8/5K2/8/8/8/6Q1/8 w - - 0 1', EndgameGoal.mate)
      ..play(mv('g2g7'));
    expect(mate.result, EndgameResult.success);

    final stale = game('7k/8/5K2/8/8/8/6Q1/8 w - - 0 1', EndgameGoal.mate)
      ..play(mv('g2g6'));
    expect(stale.result, EndgameResult.failure);
    expect(stale.reason, startsWith('Stalemate'));

    final slip = game('4k3/8/8/8/8/8/8/3QK3 w - - 0 1', EndgameGoal.mate)
      ..play(mv('d1d7'));
    slip.judge(const Eval.cp(0));
    expect(slip.result, EndgameResult.failure);
  });

  test('a queen that survives the reply completes a promotion', () {
    final g = game('7k/4P3/8/8/8/8/8/K7 w - - 0 1', EndgameGoal.promote)
      ..play(
        const NormalMove(from: Square.e7, to: Square.e8, promotion: Role.queen),
      );
    // Checkmate is not needed: the queen only has to outlive the reply.
    if (!g.over) g.play(mv('h8g7'));
    expect(g.result, EndgameResult.success);
  });

  test('a defender who loses the draw is told at once', () {
    final g = EndgameGame(
      endgameDrills.firstWhere((d) => d.title == 'King and pawn: draw'),
    )..play(mv('e8d8'));
    g.judge(Eval.mate(12, whiteMates: true));
    expect(g.result, EndgameResult.failure);
  });
}
