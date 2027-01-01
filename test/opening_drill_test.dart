// Opening mistakes: only real ones are flagged, and sound moves pass.
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/training/habit_drill.dart' show MoveEvaluator;
import 'package:ply/training/opening_drill.dart';
import 'package:ply/training/opening_judge.dart';

NormalMove mv(String u) => Move.parse(u)! as NormalMove;

final book = OpeningBook.parse([
  'eco\tname\tpgn\n'
      'C50\tItalian Game\t1. e4 e5 2. Nf3 Nc6 3. Bc4\n'
      'C55\tItalian Game: Two Knights Defense\t1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6\n'
      'C20\tWayward Queen Attack\t1. e4 e5 2. Qh5\n',
]);

/// A review where every position is worth [cp] (White's view, one entry per
/// position; the last one repeats) and the engine always wants [best].
GameReview review(ChessGame g, List<int> cp, {String best = 'a2a3'}) =>
    GameReview(
      depth: 14,
      engine: 'test',
      moves: [for (final p in g.plies) p.uci],
      positions: [
        for (var i = 0; i <= g.length; i++)
          PositionAnalysis(
            eval: Eval.cp(cp[min(i, cp.length - 1)]),
            depth: 14,
            bestMove: best,
            pv: [best],
          ),
      ],
    );

List<OpeningMistakes> find(
  List<(String, List<int>)> games, {
  Side side = Side.white,
}) => findOpeningMistakes(
  [
    for (final (moves, cp) in games)
      if (ChessGame.fromPgn('$moves *') case final g) (g, review(g, cp)),
  ],
  side,
  book,
);

/// Winning chances for White by the move just played.
MoveEvaluator evals(Position before, Map<String, int> cp, String best) =>
    (fen, mover) async {
      double win(int c) => Eval.cp(c).winPercentFor(mover);
      if (fen == before.fen) return (win: win(cp[best]!), pv: [best]);
      for (final e in cp.entries) {
        if (before.play(mv(e.key)).fen == fen) {
          return (win: win(e.value), pv: ['a7a6']);
        }
      }
      return null;
    };

void main() {
  group('what counts as an opening mistake', () {
    test('a book move never does, whatever the engine says', () {
      // 2. Qh5 is a named line; the engine dislikes it by three pawns.
      expect(
        find([
          ('1. e4 e5 2. Qh5 Nc6', [20, 20, 20, -300]),
        ]),
        isEmpty,
      );
    });

    test('a preference of 0.2 to 0.5 pawns out of the book does not', () {
      for (final drop in [20, 35, 50, 100]) {
        expect(
          find([
            ('1. e4 e5 2. Nf3 Nc6 3. h3', [30, 30, 30, 30, 30, 30 - drop]),
          ]),
          isEmpty,
          reason: '$drop centipawns',
        );
      }
    });

    test('out of the book and 12 points or more does', () {
      final m = find([
        ('1. e4 e5 2. Nf3 Nc6 3. Ng5', [30, 30, 30, 30, 30, -150]),
      ]).single;
      expect((m.name, m.eco, m.side), ('Unnamed opening', '', Side.white));
      expect(m.items.single.san, 'Ng5');
      expect(m.items.single.loss, greaterThan(openingMistakeLoss));
    });

    test('a later mistake counts too, after a harmless own move', () {
      final m = find([
        (
          '1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. a4 a6 5. Bxf7+',
          [30, 30, 30, 30, 30, 30, 30, 20, 20, -250],
        ),
      ]).single;
      expect((m.name, m.eco), ('Italian Game', 'C50'));
      expect(m.items.single.san, 'Bxf7+');
    });

    test('not after the first ten moves, and not without a review', () {
      const quiet =
          '1. e4 e5 2. Nf3 Nc6 3. a3 a6 4. b3 b6 5. c3 h6 6. d3 d6 7. g3 g6 '
          '8. h3 Bg7 9. Bg2 Nge7 10. O-O O-O 11. Nxe5';
      expect(
        find([
          (quiet, [for (var i = 0; i < 21; i++) 0, -400]),
        ]),
        isEmpty,
      );
      final g = ChessGame.fromPgn('1. e4 e5 2. Ba6 *');
      expect(findOpeningMistakes([(g, null)], Side.white, book), isEmpty);
    });

    test('the opponent\'s mistakes are not the player\'s', () {
      expect(
        find([
          ('1. e4 f6 2. d4 g5', [20, 20, 20, 20, 900]),
        ]),
        isEmpty,
      );
    });

    test('they are grouped by opening, the recurring one first', () {
      const bad = [30, 30, 30, 30, 30, 30, 30, -250];
      final groups = find([
        ('1. e4 e5 2. Nf3 Nc6 3. Ng5', [30, 30, 30, 30, 30, -900]),
        ('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. Bxf7+', bad),
        ('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. Bxf7+', bad),
        ('1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6 4. Bxf7+', bad),
      ]);
      expect(groups.map((g) => (g.name, g.count)), [
        ('Italian Game', 3),
        ('Unnamed opening', 1),
      ]);
      expect(groups.first.eco, 'C50, C55');
      expect(groups.first.items.map((m) => m.count), [2, 1]);
    });
  });

  group('judging a move', () {
    final before = ChessGame.fromPgn('1. e4 e5 2. Nf3 Nc6 *').last;
    Future<OpeningJudgement> judge(String uci, int cp, {int best = 40}) =>
        judgeOpeningMove(
          before: before,
          move: mv(uci),
          book: book,
          evaluate: evals(before, {'f1b5': best, uci: cp}, 'f1b5'),
        );

    test(
      'book first, then within half a pawn, then playable, then wrong',
      () async {
        expect((await judge('f1c4', -900)).verdict, OpeningVerdict.book);
        expect((await judge('d2d4', -10)).verdict, OpeningVerdict.sound);
        expect((await judge('d2d3', -15)).verdict, OpeningVerdict.playable);
        expect((await judge('h2h3', -80)).verdict, OpeningVerdict.playable);
        expect((await judge('f3g5', -120)).verdict, OpeningVerdict.mistake);
      },
    );

    test('a sound move names the engine\'s choice', () async {
      expect(
        (await judge('d2d4', 0)).passText,
        'Sound move (playable). Engine\'s top choice was Bb5.',
      );
    });

    test('far ahead, half a pawn less still passes', () async {
      expect(
        (await judge('d2d4', 870, best: 950)).verdict,
        OpeningVerdict.sound,
      );
    });

    test('without the engine only the book is certain', () async {
      final j = await judgeOpeningMove(
        before: before,
        move: mv('d2d4'),
        book: book,
      );
      expect(j.verdict, OpeningVerdict.unknown);
    });
  });

  group('the drill of your openings', () {
    final games = [
      ChessGame.fromPgn('1. e4 e5 2. Qh5 Nc6'),
      ChessGame.fromPgn('1. e4 e5 2. Qh5 Nf6'),
      ChessGame.fromPgn('1. e4 e5 2. Nf3 Nc6'),
    ];

    test('book moves go on', () async {
      final d = OpeningDrill(
        Repertoire(games, Side.white, book),
        random: Random(1),
      );
      expect(await d.play(mv('e2e4')), OpeningVerdict.book);
      expect(d.position.turn, Side.white); // the opponent answered
      expect(await d.play(mv('g1f3')), OpeningVerdict.book);
      expect(d.message, contains('usually play Qh5'));
      expect(await d.play(mv('f1c4')), OpeningVerdict.book);
      expect(d.finished, isNotNull);
      expect(d.openingName, 'C50 Italian Game');
    });

    test('a sound move outside the book passes, a playable one tries again, '
        'and only a mistake is wrong', () async {
      final start = Chess.initial;
      OpeningDrill drill() => OpeningDrill(
        Repertoire(games, Side.white, book),
        evaluate: evals(start, {
          'g1f3': 40,
          'd2d4': 30,
          'a2a4': -30,
          'g2g4': -150,
        }, 'g1f3'),
      );
      final d = drill();
      expect(await d.play(mv('g2g4')), OpeningVerdict.mistake);
      expect(d.message, isNot(contains('Nf3')));
      expect(d.mistake!.$3.replyPv, ['a7a6']);
      expect(await d.play(mv('a2a4')), OpeningVerdict.playable);
      expect(d.mistake, isNull);
      expect(d.position.fen, start.fen);
      expect(await d.play(mv('d2d4')), OpeningVerdict.sound);
      expect(d.message, contains('Engine\'s top choice was Nf3'));
    });
  });
}
