import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/analysis/insights.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/chess/chess_game.dart';

/// A Closed Ruy Lopez middlegame, White to move on move 11, king on g1.
const quiet =
    'r1bq1rk1/2pnbppp/p2p1n2/1p2p3/3PP3/1BP2N1P/PP3PP1/RNBQR1K1 w - - 1 11';

ChessGame fromFen(String fen, String moves, {String tc = ''}) =>
    ChessGame.fromPgn(
      '${tc.isEmpty ? '' : '[TimeControl "$tc"]\n'}'
      '[SetUp "1"]\n[FEN "$fen"]\n\n$moves *',
    );

/// A review whose evaluations (White's side, centipawns) and best moves are
/// chosen by the test. By default the engine agrees with every move played.
GameReview fake(
  ChessGame g,
  List<int> cp, {
  Map<int, String> best = const {},
  Map<int, int> second = const {},
  Map<int, List<String>> pv = const {},
}) {
  assert(cp.length == g.length + 1);
  return GameReview(
    depth: 14,
    engine: 'test',
    moves: [for (final p in g.plies) p.uci],
    positions: [
      for (var i = 0; i <= g.length; i++)
        PositionAnalysis(
          eval: Eval.cp(cp[i]),
          depth: 14,
          bestMove: best[i] ?? (i < g.length ? g.plies[i].uci : null),
          pv: pv[i] ?? const [],
          second: second[i] == null ? null : Eval.cp(second[i]!),
        ),
    ],
  );
}

List<Obs> observe(
  HabitId h,
  ChessGame g,
  GameReview data, {
  Side me = Side.white,
  OpeningBook? book,
}) {
  final rs = reviewMoves(g, data, const Thresholds(), book: book);
  return detectHabits(game: g, data: data, reviews: rs, me: me, book: book)[h]!;
}

void main() {
  group('clock habits', () {
    // 11. Nbd2 Bb7 12. Bc2 Re8 with a 600+5 clock. White's own clock before
    // move 12 is 0:10:02; spending 2 s leaves 0:10:05 (increment added).
    String moves(String whiteClock12, String whiteClock11) =>
        '11. Nbd2 {[%clk $whiteClock11]} 11... Bb7 {[%clk 0:10:04]} '
        '12. Bc2 {[%clk $whiteClock12]} 12... Re8 {[%clk 0:10:06]}';
    final cp = [30, 30, 30, -150, -150];
    final critical = {2: -150}; // second best is 17 points worse

    test('a fast error on a critical position is an impulse hit', () {
      final g = fromFen(quiet, moves('0:10:05', '0:10:02'), tc: '600+5');
      final o = observe(
        HabitId.impulse,
        g,
        fake(g, cp, best: {2: 'd2f1'}, second: critical),
      );
      expect(o, hasLength(1)); // move 1 of each side is skipped
      expect(o.single.trigger, isTrue);
      expect(o.single.hit, isTrue);
    });

    test('the same error after real thought is only comparison', () {
      final g = fromFen(quiet, moves('0:09:47', '0:10:02'), tc: '600+5');
      final o = observe(
        HabitId.impulse,
        g,
        fake(g, cp, best: {2: 'd2f1'}, second: critical),
      );
      expect(o.single.trigger, isFalse);
      expect(o.single.hit, isTrue);
    });

    test('premove clocks never give a negative time', () {
      // Clock rose by more than the increment: clamp to 0, still "fast".
      final g = fromFen(quiet, moves('0:10:30', '0:10:02'), tc: '600+5');
      final o = observe(
        HabitId.impulse,
        g,
        fake(g, cp, best: {2: 'd2f1'}, second: critical),
      );
      expect(o.single.trigger, isTrue);
    });

    test('bullet, daily and clockless games bypass clock detectors', () {
      for (final tc in ['60+0', '1/86400', '']) {
        final g = fromFen(quiet, moves('0:10:05', '0:10:02'), tc: tc);
        final data = fake(g, cp, best: {2: 'd2f1'}, second: critical);
        expect(observe(HabitId.impulse, g, data), isEmpty, reason: tc);
        expect(observe(HabitId.timeTrouble, g, data), isEmpty, reason: tc);
      }
      final bare = fromFen(quiet, '11. Nbd2 11... Bb7 12. Bc2 12... Re8');
      expect(
        observe(HabitId.impulse, bare, fake(bare, cp, second: critical)),
        isEmpty,
      );
    });

    test('low clock marks time trouble and a serious error is its hit', () {
      final g = fromFen(quiet, moves('0:00:40', '0:00:50'), tc: '600+5');
      final o = observe(HabitId.timeTrouble, g, fake(g, cp, best: {2: 'd2f1'}));
      expect(o.single.trigger, isTrue); // 50 s before the move
      expect(o.single.hit, isTrue);
    });

    test('plenty of time is the comparison group', () {
      final g = fromFen(quiet, moves('0:09:00', '0:10:02'), tc: '600+5');
      final o = observe(HabitId.timeTrouble, g, fake(g, cp, best: {2: 'd2f1'}));
      expect(o.single.trigger, isFalse);
    });
  });

  test('a second serious error soon after the first is a domino hit', () {
    final g = fromFen(quiet, '11. Nbd2 11... Bb7 12. Bc2 12... Re8');
    final o = observe(
      HabitId.domino,
      g,
      fake(g, [30, -150, -150, -350, -350], best: {0: 'b3c2', 2: 'd2f1'}),
    );
    final first = o.firstWhere((x) => x.ply == 0);
    final second = o.firstWhere((x) => x.ply == 2);
    expect(first.trigger, isFalse); // nothing before it
    expect(first.hit, isTrue);
    expect(second.trigger, isTrue);
    expect(second.hit, isTrue);
  });

  group('quiet-position habits', () {
    test('starting an equal trade that loses tension is a hit', () {
      final g = fromFen(quiet, '11. dxe5 dxe5 12. Nbd2 Re8');
      final data = fake(g, [30, -50, -50, -50, -50], best: {0: 'b1d2'});
      final o = observe(HabitId.reflexiveTrade, g, data);
      expect(o.first.ply, 0);
      expect(o.first.trigger, isTrue);
      expect(o.first.hit, isTrue);
      expect(o.last.trigger, isFalse); // 12. Nbd2 is no trade
    });

    test('missing a stronger capture is not counted as releasing tension', () {
      final g = fromFen(quiet, '11. dxe5 dxe5 12. Nbd2 Re8');
      final data = fake(g, [30, -50, -50, -50, -50], best: {0: 'f3e5'});
      final o = observe(HabitId.reflexiveTrade, g, data);
      expect(o.first.trigger, isTrue);
      expect(o.first.hit, isFalse);
    });

    test('a shield pawn push in front of the castled king', () {
      final g = fromFen(quiet, '11. g4 Bb7');
      final data = fake(g, [30, -60, -60], best: {0: 'b1d2'});
      final o = observe(HabitId.shieldPush, g, data);
      expect(o.single.trigger, isTrue);
      expect(o.single.hit, isTrue);
    });

    test('a piece move with the castled king is the comparison', () {
      final g = fromFen(quiet, '11. Nbd2 Bb7');
      final o = observe(HabitId.shieldPush, g, fake(g, [30, 30, 30]));
      expect(o.single.trigger, isFalse);
    });

    test('an error with the king still in the centre after move 10', () {
      const centre =
          'r1bqk2r/pp3ppp/2n1pn2/2bp4/3P4/2N1PN2/PP3PPP/R1BQKB1R w KQkq - 0 11';
      final g = fromFen(centre, '11. h3 Ne4');
      final data = fake(
        g,
        [0, -150, -150],
        best: {0: 'd1d2'},
        pv: {
          1: ['f6e4'],
        },
      );
      final o = observe(HabitId.delayedKing, g, data);
      expect(o.single.trigger, isTrue);
      expect(o.single.hit, isTrue);
      // A harmless move is exposure without a hit.
      final calm = fake(
        g,
        [0, -10, -10],
        best: {0: 'd1d2'},
        pv: {
          1: ['f6e4'],
        },
      );
      expect(observe(HabitId.delayedKing, g, calm).single.hit, isFalse);
    });
  });

  group('endgame and conversion habits', () {
    test('moving a rook when the engine wanted the king', () {
      const fen = '8/5pk1/6p1/8/8/5P2/5KP1/4R3 w - - 0 40';
      final g = fromFen(fen, '40. Re2 Kf6');
      final data = fake(g, [60, -10, -10], best: {0: 'f2e3'});
      final o = observe(HabitId.passiveKing, g, data);
      expect(o.single.trigger, isTrue);
      expect(o.single.hit, isTrue);
      final fine = fake(g, [60, 60, 60], best: {0: 'f2e3'});
      expect(observe(HabitId.passiveKing, g, fine).single.hit, isFalse);
    });

    test('declining the trade that the engine wanted while winning', () {
      const fen = '3r2k1/pp3ppp/2n5/3q4/3Q4/2N5/PP3PPP/R3R1K1 w - - 0 20';
      final g = fromFen(fen, '20. a3 Qxd4');
      final data = fake(g, [350, 100, 100], best: {0: 'd4d5'});
      final o = observe(HabitId.missedSimplify, g, data);
      expect(o.single.trigger, isTrue);
      expect(o.single.hit, isTrue);
      // Making the trade is no hit.
      final g2 = fromFen(fen, '20. Qxd5 Rxd5');
      final ok = observe(
        HabitId.missedSimplify,
        g2,
        fake(g2, [350, 350, 350], best: {0: 'd4d5'}),
      );
      expect(ok.first.trigger, isTrue);
      expect(ok.first.hit, isFalse);
    });

    test('missing the refutation of an opponent blunder', () {
      const black =
          'r1bq1rk1/2pnbppp/p2p1n2/1p2p3/3PP3/1BP2N1P/PP3PP1/RNBQR1K1 b - - 1 10';
      final g = fromFen(black, '10... exd4 11. cxd4');
      final data = fake(g, [0, 200, -10], best: {0: 'h7h6', 1: 'f3d4'});
      final o = observe(HabitId.missedPunish, g, data);
      expect(o.single.trigger, isTrue);
      expect(o.single.hit, isTrue);
    });
  });

  group('threats and piece geometry', () {
    // The white knight on c3 is attacked by the c8 rook and undefended.
    const threat = '2r1k3/8/8/8/8/2N5/8/4K3 w - - 0 30';

    test('a move that ignores the threat, punished on that square', () {
      final g = fromFen(threat, '30. Kf2 Rxc3');
      final data = fake(
        g,
        [0, -300, -300],
        best: {0: 'c3b5'},
        pv: {
          1: ['c8c3'],
        },
      );
      final o = observe(HabitId.ignoredThreat, g, data);
      expect(o.single.trigger, isTrue);
      expect(o.single.hit, isTrue);
    });

    test('moving the knight away addresses the threat', () {
      final g = fromFen(threat, '30. Nb5 Kd7');
      final data = fake(
        g,
        [0, 0, 0],
        pv: {
          1: ['c8c3'],
        },
      );
      final o = observe(HabitId.ignoredThreat, g, data);
      expect(o.single.trigger, isTrue);
      expect(o.single.hit, isFalse);
    });

    test('a position in check never throws and has no threat check', () {
      const inCheck = '4k3/8/8/8/8/8/4r3/4K3 w - - 0 30';
      final pos = Chess.fromSetup(Setup.parseFen(inCheck));
      expect(pos.isCheck, isTrue);
      expect(nullMove(pos), isNull);
      expect(threatenedPieces(pos, Side.white), isEmpty);
    });

    test('the piece that punishes is recorded per role', () {
      final g = fromFen(threat, '30. Kf2 Rxc3');
      final data = fake(
        g,
        [0, -300, -300],
        best: {0: 'c3b5'},
        pv: {
          1: ['c8c3'],
        },
      );
      final o = observe(HabitId.pieceBlindSpot, g, data);
      final rook = o.firstWhere((x) => x.key == 'rook');
      final knight = o.firstWhere((x) => x.key == 'knight');
      expect(rook.trigger, isTrue);
      expect(rook.hit, isTrue);
      expect(knight.hit, isFalse);
    });
  });

  group('openings and colour', () {
    final book = OpeningBook.parse([
      'eco\tname\tpgn\nC60\tRuy Lopez: Closed\t1. e4 e5 2. Nf3 Nc6 3. Bb5 a6\n',
    ]);
    const line =
        '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Ba4 Nf6 5. O-O Be7 6. Re1 b5 7. Bb3 d6';

    test('the first three own moves out of the book form one bucket', () {
      final g = ChessGame.fromPgn('$line *');
      final cp = List.filled(g.length + 1, 30);
      cp[7] = -40; // 4. Ba4 loses 7 points: a matter of taste
      cp[9] = -150; // 5. O-O loses 16
      final data = fake(g, cp, best: {8: 'd2d4'});
      final o = observe(HabitId.outOfBook, g, data, book: book);
      final first = o.where((x) => x.trigger).toList();
      expect(first.map((x) => x.ply), [6, 8, 10]);
      expect(first.map((x) => x.key).toSet(), {'White|Ruy Lopez'});
      expect(first.where((x) => x.hit).map((x) => x.ply), [8]);
      // Later non-book moves are the comparison, under the colour pool.
      final rest = o.where((x) => !x.trigger).toList();
      expect(rest.map((x) => x.ply), [12]);
      expect(rest.single.pool, 'White');
    });

    test('no book, no opening observations', () {
      final g = ChessGame.fromPgn('$line *');
      final data = fake(g, List.filled(g.length + 1, 30));
      expect(observe(HabitId.outOfBook, g, data), isEmpty);
    });

    test('colour gap observations are pooled against the other colour', () {
      final g = ChessGame.fromPgn('$line *');
      final data = fake(g, List.filled(g.length + 1, 30));
      final o = observe(HabitId.colourGap, g, data);
      expect(o.where((x) => x.trigger).every((x) => x.key == 'White'), isTrue);
      expect(o.where((x) => x.trigger).first.pool, 'Black');
      expect(o.where((x) => !x.trigger).first.pool, 'White');
    });
  });

  group('aggregation and evidence', () {
    GameHabits game(List<Obs> impulse) => {HabitId.impulse: impulse};
    List<Obs> obs(int trig, int trigHits, int comp, int compHits) => [
      for (var i = 0; i < trig; i++) Obs(i, true, i < trigHits),
      for (var i = 0; i < comp; i++) Obs(i, false, i < compHits),
    ];

    HabitStat impulse(List<(String, GameHabits)> games) =>
        aggregateHabits(games).firstWhere((s) => s.habit == HabitId.impulse);

    test('a habit clearly above its comparison is recurring', () {
      final games = [
        for (var g = 0; g < 4; g++) ('g$g', game(obs(5, 2, 5, 0))),
        for (var g = 4; g < 8; g++) ('g$g', game(obs(0, 0, 5, 1))),
      ];
      final s = impulse(games);
      expect((s.exposed, s.hits, s.games), (20, 8, 4));
      expect((s.compN, s.compHits), (40, 4));
      expect(s.evidence(8), Evidence.recurring); // 40% against 10%
      expect(s.events, hasLength(8));
    });

    test('too few moves, games or a similar rate is not recurring', () {
      expect(
        impulse([('a', game(obs(6, 3, 10, 1)))]).evidence(8),
        Evidence.insufficient,
      );
      final similar = [
        for (var g = 0; g < 4; g++) ('g$g', game(obs(5, 1, 5, 1))),
      ];
      expect(impulse(similar).evidence(8), Evidence.normal);
      final oneGame = [('a', game(obs(20, 8, 20, 1)))];
      expect(impulse(oneGame).evidence(8), Evidence.normal); // 1 game only
      expect(impulse(similar).evidence(4), Evidence.insufficient);
    });

    test('a habit with no observations still reports, as not enough data', () {
      final s = impulse(const []);
      expect(s.exposed, 0);
      expect(s.evidence(10), Evidence.insufficient);
    });

    test('buckets keep their own exposure but share their pool', () {
      final games = [
        (
          'a',
          <HabitId, List<Obs>>{
            HabitId.outOfBook: [
              const Obs(0, true, true, key: 'White|Sicilian', pool: 'White'),
              const Obs(1, false, false, pool: 'White'),
            ],
          },
        ),
      ];
      final s = aggregateHabits(games)
          .where((x) => x.habit == HabitId.outOfBook)
          .single;
      expect((s.key, s.exposed, s.compN), ('White|Sicilian', 1, 1));
    });
  });
}
