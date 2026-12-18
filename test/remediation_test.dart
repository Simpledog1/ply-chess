import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/training/endgame_progress.dart';
import 'package:ply/training/remediation.dart';
import 'package:ply/training/training_store.dart';

import 'habits_test.dart' show fake, fromFen;
import 'training_test.dart' show pack;

/// The white knight on c3 is attacked by the rook and undefended.
const threat = '2r1k3/8/8/8/8/2N5/8/4K3 w - - 0 30';

SavedGame ignoredThreatGame() {
  final g = fromFen(threat, '30. Kf2 Rxc3');
  return SavedGame(
    id: 'g1',
    pgn: g.toPgn(),
    addedAt: DateTime(2026, 12, 1),
    myColor: Side.white,
    review: fake(
      g,
      [0, -300, -300],
      best: {0: 'c3b5'},
      pv: {
        1: ['c8c3'],
      },
    ),
  );
}

HabitStat stat(
  HabitId h, {
  String key = '',
  int exposed = 40,
  int hits = 20,
  int compN = 200,
  int compHits = 10,
  List<(String, int)> events = const [],
}) => HabitStat(
  habit: h,
  key: key,
  exposed: exposed,
  hits: hits,
  games: 6,
  exposedGames: 8,
  compN: compN,
  compHits: compHits,
  compGames: 8,
  events: events,
);

void main() {
  group('own positions', () {
    test('a habit event becomes a position with what the review said', () {
      final g = ignoredThreatGame();
      final list = habitPositions(
        stat(HabitId.ignoredThreat, events: [('g1', 0)]),
        [g],
      );
      final p = list.single;
      expect(p.fen, g.game.positionAt(0).fen);
      expect(p.playedSan, 'Kf2');
      expect(p.bestSan, 'Nb5');
      expect(p.bestUci, 'c3b5');
      expect(p.bestWin, closeTo(50, 0.01));
      expect(p.loss, closeTo(25.1, 0.2));
      expect(p.prevFen, isNull); // a first move cannot join the blunder queue
      expect(p.side, Side.white);
      expect(p.thinkFirst, isFalse);
      expect(p.comparison, contains('Your game move Kf2 lost 25 points'));
    });

    test('newest game first, then the costliest, up to the limit', () {
      final a = ignoredThreatGame();
      final b = SavedGame(
        id: 'g2',
        pgn: a.pgn.replaceFirst('[SetUp', '[UTCDate "2026.12.09"]\n[SetUp'),
        addedAt: a.addedAt,
        myColor: Side.white,
        review: a.review,
      );
      final list = habitPositions(
        stat(HabitId.ignoredThreat, events: [('g1', 0), ('g2', 0)]),
        [a, b],
      );
      expect(list.map((p) => p.gameId), ['g2', 'g1']);
      expect(
        habitPositions(
          stat(HabitId.ignoredThreat, events: [('g1', 0), ('g2', 0)]),
          [a, b],
          limit: 1,
        ),
        hasLength(1),
      );
    });

    test('an event whose game or review is gone is skipped', () {
      expect(
        habitPositions(stat(HabitId.domino, events: [('nope', 3)]), const []),
        isEmpty,
      );
    });
  });

  group('where each habit sends the player', () {
    Set<RemedyKind> kinds(HabitId h) => {
      for (final r in remediesFor(h)) r.kind,
    };

    test('every habit can drill the player\'s own positions', () {
      for (final h in HabitId.values) {
        expect(kinds(h), contains(RemedyKind.ownDrill), reason: h.name);
      }
    });

    test('the trainers match the habit', () {
      expect(kinds(HabitId.outOfBook), contains(RemedyKind.openingTrainer));
      expect(kinds(HabitId.passiveKing), contains(RemedyKind.endgameDrill));
      expect(kinds(HabitId.missedPunish), contains(RemedyKind.quickFix));
      expect(kinds(HabitId.ignoredThreat), contains(RemedyKind.quickFix));
      expect(kinds(HabitId.pieceBlindSpot), contains(RemedyKind.quickFix));
      expect(kinds(HabitId.impulse), {RemedyKind.ownDrill});
    });
  });

  group('quick fix puzzles', () {
    test('12 puzzles with a matching theme, near the rating', () {
      final list = quickFixPuzzles(pack, HabitId.ignoredThreat, rating: 1500);
      expect(list, hasLength(12));
      const themes = {
        'hangingPiece',
        'defensiveMove',
        'escape',
        'trappedPiece',
      };
      for (final p in list) {
        expect(p.themes.any(themes.contains), isTrue);
        expect((p.rating - 1500).abs(), lessThanOrEqualTo(800));
      }
      expect(list.map((p) => p.id).toSet(), hasLength(12));
    });

    test('the same seed gives the same puzzles; excluded ones stay out', () {
      final a = quickFixPuzzles(pack, HabitId.missedPunish, rating: 1200);
      final b = quickFixPuzzles(pack, HabitId.missedPunish, rating: 1200);
      expect(a.map((p) => p.id), b.map((p) => p.id));
      final c = quickFixPuzzles(
        pack,
        HabitId.missedPunish,
        rating: 1200,
        exclude: {for (final p in a) p.id},
      );
      expect(
        c.map((p) => p.id).toSet().intersection({...a.map((p) => p.id)}),
        isEmpty,
      );
    });

    test('a blind spot piece gets puzzles that piece wins', () {
      final list = quickFixPuzzles(
        pack,
        HabitId.pieceBlindSpot,
        key: 'knight',
        rating: 1500,
      );
      expect(list, isNotEmpty);
      for (final p in list) {
        final pos = Chess.fromSetup(Setup.parseFen(p.fen))
            .play(Move.parse(p.moves[0])!);
        final m = Move.parse(p.moves[1])! as NormalMove;
        expect(pos.board.pieceAt(m.from)!.role, Role.knight, reason: p.id);
      }
    });

    test('habits with no tactic to practise offer nothing', () {
      expect(quickFixPuzzles(pack, HabitId.timeTrouble, rating: 1500), isEmpty);
    });

    test('a thin library returns what it has, not an error', () {
      final few = [
        for (final p
            in pack.where((p) => p.themes.contains('hangingPiece')).take(3))
          p,
      ];
      expect(
        quickFixPuzzles(few, HabitId.ignoredThreat, rating: 1500),
        hasLength(3),
      );
    });
  });

  group('rating for a quick fix', () {
    SavedGame game(String white, String black, Side me, int day) => SavedGame(
      id: 'x$day',
      pgn:
          '[WhiteElo "$white"]\n[BlackElo "$black"]\n[UTCDate "2026.12.$day"]'
          '\n\n1. e4 *',
      addedAt: DateTime(2026, 12, day),
      myColor: me,
    );

    test('a calibrated player uses the estimate', () {
      final p = TrainingProfile(
        ratingSource: RatingSource.lichess,
        estimate: 1634,
        deviation: 80,
        calibrated: true,
      );
      expect(quickFixRating(p, [game('900', '900', Side.white, 1)]), 1634);
    });

    test('uncalibrated: the median of the player\'s own recent ratings', () {
      final p = TrainingProfile(
        ratingSource: RatingSource.lichess,
        estimate: 1500,
        deviation: 350,
      );
      final games = [
        game('1400', '1900', Side.white, 1),
        game('1000', '1500', Side.black, 2),
        game('1600', '1200', Side.white, 3),
      ];
      expect(quickFixRating(p, games), 1500); // 1400, 1500, 1600
      expect(quickFixRating(null, games), 1500);
    });

    test('nothing known: 1200', () {
      expect(quickFixRating(null, const []), 1200);
    });
  });

  group('deep links', () {
    test('the endgame category follows the material', () {
      Position p(String fen) => Chess.fromSetup(Setup.parseFen(fen));
      expect(
        endgameCategoryOf(p('8/5pk1/6p1/8/8/5P2/5KP1/4R3 w - - 0 40')),
        'rook',
      );
      expect(
        endgameCategoryOf(p('8/5pk1/6p1/8/8/5P2/5KP1/8 w - - 0 40')),
        'pawn',
      );
      expect(
        endgameCategoryOf(p('8/5pk1/6p1/8/8/5P2/5KP1/4B3 w - - 0 40')),
        'minor-piece',
      );
      expect(
        endgameCategoryOf(p('8/5pk1/6p1/8/8/5P2/5KP1/4Q3 w - - 0 40')),
        'queen',
      );
      expect(
        endgameCategoryOf(p('8/5pk1/6p1/8/8/5P2/5KP1/3RB3 w - - 0 40')),
        'imbalances',
      );
    });

    test('the first drill not yet solved in that category', () async {
      final pos = Chess.fromSetup(
        Setup.parseFen('8/5pk1/6p1/8/8/5P2/5KP1/4R3 w - - 0 40'),
      );
      final progress = EndgameProgress();
      final first = endgameDrillFor(pos, progress)!;
      await progress.record(first.id, clean: true);
      final next = endgameDrillFor(pos, progress)!;
      expect(next.id, isNot(first.id));
      expect(endgameCategoryOf(pos), 'rook');
    });

    test('an out-of-book bucket names a colour and an opening', () {
      final f = OpeningFocus.fromKey('Black|Sicilian Defense')!;
      expect(f.side, Side.black);
      expect(f.family, 'Sicilian Defense');
      expect(OpeningFocus.fromKey('White|Unnamed opening')!.family, isNull);
      expect(OpeningFocus.fromKey('nonsense'), isNull);
    });
  });

  group('choosing a focus', () {
    test('the recurring habit with the most excess errors', () {
      final a = stat(HabitId.reflexiveTrade, hits: 14); // 14 vs 2 expected
      final b = stat(HabitId.shieldPush, hits: 25); // 25 vs 2 expected
      final calm = stat(HabitId.domino, hits: 2, compHits: 10);
      expect(suggestFocus([a, calm, b], 10)!.habit, HabitId.shieldPush);
      expect(
        suggestFocus([a, b], 10, skip: {'shieldPush|'})!.habit,
        HabitId.reflexiveTrade,
      );
      expect(suggestFocus([calm], 10), isNull);
      expect(suggestFocus([a, b], 3), isNull); // too few games for anything
    });
  });
}
