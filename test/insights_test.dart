import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/analysis/insights.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/storage/game_store.dart';

/// A reviewed game where Black (the user) blunders into 4. Qxf7#.
SavedGame scholarsMate(String id, {Side me = Side.black}) {
  final g = ChessGame.fromPgn(
    '[Opening "Scholar"]\n\n1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qxf7# 1-0',
  );
  PositionAnalysis pa(Eval e, String? b) =>
      PositionAnalysis(eval: e, depth: 12, bestMove: b);
  return SavedGame(
    id: id,
    pgn: g.toPgn(),
    addedAt: DateTime(2026, 1, int.parse(id) + 1),
    myColor: me,
    review: GameReview(
      depth: 12,
      engine: 't',
      moves: [for (final p in g.plies) p.uci],
      positions: [
        pa(const Eval.cp(30), 'e2e4'),
        pa(const Eval.cp(30), 'e7e5'),
        pa(const Eval.cp(30), 'g1f3'),
        pa(const Eval.cp(0), 'b8c6'),
        pa(const Eval.cp(0), 'f1c4'),
        pa(const Eval.cp(20), 'g7g6'),
        pa(const Eval.mate(1, whiteMates: true), 'h5f7'),
        pa(const Eval.mate(0, whiteMates: true), null),
      ],
    ),
  );
}

void main() {
  test('few games: no weakness is claimed', () {
    final ins = Insights.compute([
      scholarsMate('0'),
      scholarsMate('1'),
    ], const Thresholds());
    expect(ins.reviewedGames, 2);
    for (final w in ins.weaknesses) {
      expect(w.evidence(ins.reviewedGames), Evidence.insufficient);
    }
  });

  test('games without a known colour or full review are ignored', () {
    final g = scholarsMate('0');
    final noColor = SavedGame(
      id: 'x',
      pgn: g.pgn,
      addedAt: g.addedAt,
      review: g.review,
    );
    final noReview = g.copyWith(clearReview: true);
    expect(
      Insights.compute([noColor, noReview], const Thresholds()).reviewedGames,
      0,
    );
  });

  test('only the user\'s moves are counted', () {
    final ins = Insights.compute([
      scholarsMate('0', me: Side.white),
    ], const Thresholds());
    expect(ins.count(MoveClass.blunder), 0);
    expect(ins.moves.every((m) => m.review.mover == Side.white), isTrue);
    expect(ins.results['win'], 1);
  });

  test('aggregates over many games', () {
    final games = [for (var i = 0; i < 12; i++) scholarsMate('$i')];
    final ins = Insights.compute(games, const Thresholds());
    expect(ins.reviewedGames, 12);
    expect(ins.count(MoveClass.blunder), 12);
    expect(ins.results['loss'], 12);
    expect(ins.trend.length, 12);
    expect(ins.openingProblems.single.opening, 'Scholar');
    final defence = ins.weaknesses.firstWhere((w) => w.title == 'Defence');
    expect(defence.occurrences, 12);
    expect(defence.games, 12);
    // Only 12 moves were played while worse: too small a sample to judge.
    expect(defence.sample, 12);
    expect(defence.compN, 12 * 2); // the rest of the user's moves
    expect(defence.evidence(ins.reviewedGames), Evidence.insufficient);
    final tactics = ins.weaknesses.firstWhere((w) => w.title == 'Tactics');
    // The engine never wanted a capture or check here: no tactical exposure.
    expect(tactics.sample, 0);
    expect(tactics.evidence(ins.reviewedGames), Evidence.insufficient);
  });

  test('recurring needs several games and a clearly higher rate', () {
    // sample 100, comparison 1000 moves with [comp] of the same error.
    WeaknessStat w(int occ, int games, int comp) => WeaknessStat(
      title: 't',
      description: 'd',
      occurrences: occ,
      games: games,
      sample: 100,
      compHits: comp,
      compN: 1000,
    );
    expect(w(10, 5, 50).evidence(10), Evidence.recurring); // 10% vs 5%
    expect(w(10, 2, 50).evidence(10), Evidence.normal); // one or two games only
    expect(w(5, 5, 50).evidence(10), Evidence.normal); // not above average
    expect(w(10, 5, 50).evidence(4), Evidence.insufficient); // too few games
    // 7 hits in 100 against 5%: above, but could easily be chance.
    expect(w(7, 5, 50).evidence(10), Evidence.normal);
  });

  test('a narrow category is compared with your other moves, not all', () {
    // 8 of 40 narrow moves go wrong (20%) against 40 of 800 elsewhere (5%).
    // Judged against a share of all moves that includes the narrow ones the
    // old way, a subset of the errors could never exceed the baseline.
    final w = WeaknessStat(
      title: 'Tactics',
      description: '',
      occurrences: 8,
      games: 5,
      sample: 40,
      compHits: 40,
      compN: 800,
    );
    expect(w.rate, closeTo(0.2, 1e-9));
    expect(w.baselineRate, closeTo(0.05, 1e-9));
    expect(w.evidence(10), Evidence.recurring);
  });

  test('habits are reported with the weaknesses and cached per game', () {
    final games = [for (var i = 0; i < 6; i++) scholarsMate('$i')];
    final cache = InsightsCache();
    var calls = 0;
    final ins = Insights.compute(
      games,
      const Thresholds(),
      analyse: (g) {
        calls++;
        return cache.get(g, const Thresholds(), const ClassOptions(), null);
      },
    );
    expect(calls, 6);
    expect(ins.habits.map((h) => h.habit).toSet(), contains(HabitId.domino));
    expect(ins.clockGames, 0);
    // A second pass finds every game analysed already.
    expect(
      games.every(
        (g) =>
            cache.peek(g, const Thresholds(), const ClassOptions(), null) !=
            null,
      ),
      isTrue,
    );
    // A different setting is a different analysis.
    expect(
      cache.peek(
        games.first,
        const Thresholds(mistake: 12),
        const ClassOptions(),
        null,
      ),
      isNull,
    );
  });
}
