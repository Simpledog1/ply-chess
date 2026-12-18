import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/training/move_explainer.dart';

Position pos(String fen) => Chess.fromSetup(Setup.parseFen(fen));
Move mv(String uci) => Move.parse(uci)!;

Explanation wrong(
  String fen,
  String played,
  List<String> pv, {
  HabitId? habit,
  String? escape,
}) {
  final before = pos(fen);
  final line = parseLine(before.play(mv(played)), pv);
  expect(line, hasLength(pv.length), reason: 'the test line must be legal');
  return explainWrongMove(
    before,
    mv(played),
    line,
    habit: habit,
    escapeTarget: escape == null ? null : Square.fromName(escape),
  );
}

void main() {
  test(
    'mate in 2 is named and shows three plies (opponent, you, opponent)',
    () {
      final e = wrong(Chess.initial.fen, 'f2f3', ['e7e5', 'g2g4', 'd8h4']);
      expect(e.kind, ExplKind.mate);
      expect(e.text, 'Allows checkmate in 2.');
      expect(e.plies, 3);
      expect(e.decisive, Square.fromName('e1')); // the mated king
    },
  );

  test('mate in 1 shows one ply', () {
    final e = wrong('r5k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1', 'd1a1', ['a8a1']);
    expect(e.kind, ExplKind.mate);
    expect(e.text, 'Allows checkmate in 1.');
    expect(e.plies, 1);
  });

  test('a fork wins its name before "piece lost" can claim the rook', () {
    final e = wrong('6k1/8/8/8/1n6/8/7P/R3K3 w - - 0 1', 'h2h3', [
      'b4c2',
      'e1d1',
      'c2a1',
    ]);
    expect(e.kind, ExplKind.fork);
    expect(e.text, 'Walks into a fork winning your Rook.');
    expect(e.plies, 3);
    expect(e.involved, contains(Square.fromName('a1')));
    expect(e.involved, contains(Square.fromName('c2')));
  });

  test('a check that wins a piece elsewhere is not a fork', () {
    final e = wrong('2q3k1/8/8/2B1n3/8/8/6PP/6K1 w - - 0 1', 'h2h3', [
      'e5f3',
      'g1f1',
      'c8c5',
    ]);
    expect(e.kind, ExplKind.checkWins);
    expect(e.text, 'Allows a check that wins your Bishop.');
  });

  test('an undefended piece is said to hang, and one ply is enough', () {
    final e = wrong('6k1/8/8/8/6b1/8/8/3Q3K w - - 0 1', 'h1g1', ['g4d1']);
    expect(e.kind, ExplKind.pieceLost);
    expect(e.text, 'Leaves your Queen undefended — Black captures it.');
    expect(e.plies, 1);
    expect(e.decisive, Square.fromName('d1'));
  });

  test('a defended piece is just lost, with the trade shown', () {
    final e = wrong('6k1/8/8/4p3/3R4/8/P7/3Q2K1 w - - 0 1', 'a2a3', [
      'e5d4',
      'd1d4',
      'g8f8',
    ]);
    expect(e.kind, ExplKind.pieceLost);
    expect(e.text, 'Loses your Rook.');
    expect(e.plies, 3);
  });

  test('a recapture on the last ply is not counted as a loss', () {
    // Black takes a defended pawn with a pawn; White can take back.
    final e = wrong('6k1/8/8/8/3p4/4P3/8/4K3 w - - 0 1', 'e1d1', ['d4e3']);
    expect(e.kind, ExplKind.tradeLoss);
    expect(e.text, anyOf('Loses a pawn.', 'Loses material after the trades.'));
  });

  test('a lost pawn is named a pawn', () {
    final e = wrong('6k1/8/8/8/3p4/4P3/8/6K1 w - - 0 1', 'g1f1', ['d4e3']);
    expect(e.text, 'Loses a pawn.');
  });

  test('when nothing is lost a tactic target escapes', () {
    final e = wrong('r5k1/5ppp/8/8/8/8/5PPP/6K1 w - - 0 1', 'g1h1', [
      'a8b8',
    ], escape: 'a8');
    expect(e.kind, ExplKind.escape);
    expect(e.text, 'Lets Black\'s rook escape.');
    expect(e.plies, 1);
    expect(e.decisive, Square.fromName('b8'));
  });

  test('a quiet loss falls back to the habit, then to a general line', () {
    const fen = 'r5k1/5ppp/8/8/8/8/5PPP/6K1 w - - 0 1';
    final habit = wrong(fen, 'g1h1', ['g8h8'], habit: HabitId.reflexiveTrade);
    expect(habit.kind, ExplKind.habit);
    expect(habit.text, contains('Trades away a strong piece'));
    final none = wrong(fen, 'g1h1', ['g8h8']);
    expect(none.kind, ExplKind.generic);
    // No engine line at all (engine busy) still gives a sentence.
    final before = pos(fen);
    final offline = explainWrongMove(
      before,
      mv('g1h1'),
      const [],
      habit: HabitId.passiveKing,
    );
    expect(offline.text, contains('king passive'));
  });

  group('explainBest', () {
    test('delivers checkmate', () {
      final before = pos('6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1');
      final e = explainBest(before, parseLine(before, ['d1d8']));
      expect(e.kind, ExplKind.mate);
      expect(e.text, 'Delivers checkmate.');
    });

    test('names the piece it wins', () {
      final before = pos('6k1/8/8/3q4/8/8/8/3R2K1 w - - 0 1');
      final e = explainBest(before, parseLine(before, ['d1d5']));
      expect(e.kind, ExplKind.win);
      expect(e.text, 'Wins Black\'s queen.');
    });
  });
}
