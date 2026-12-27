import 'dart:convert';

import 'package:dartchess/dartchess.dart';

import '../chess/chess_game.dart';
import '../storage/game_store.dart';
import 'habits.dart';
import 'lessons.dart';
import 'openings.dart';
import 'review.dart';
import 'stats.dart';

/// Evidence needed before Ply calls something a pattern.
const minGamesForInsights = 5;
const minGamesForPattern = 3;
const minSampleMoves = 30;

enum Evidence {
  insufficient('Not enough data'),
  none('Not observed'),
  normal('In line with your average'),
  recurring('Recurring');

  const Evidence(this.label);
  final String label;
}

class WeaknessStat {
  WeaknessStat({
    required this.title,
    required this.description,
    required this.occurrences,
    required this.games,
    required this.sample,
    required this.compHits,
    required this.compN,
  });

  final String title;
  final String description;

  /// Number of qualifying errors.
  final int occurrences;

  /// Distinct games with at least one qualifying error.
  final int games;

  /// Moves in the situations this category looks at.
  final int sample;

  /// The same kind of error in your other moves (outside this category):
  /// how many, out of how many.
  final int compHits;
  final int compN;

  /// Your error rate of the same severity in comparable other moves.
  double get baselineRate => compN == 0 ? 0 : compHits / compN;

  double get rate => sample == 0 ? 0 : occurrences / sample;

  Evidence evidence(int reviewedGames) {
    if (reviewedGames < minGamesForInsights || sample < minSampleMoves) {
      return Evidence.insufficient;
    }
    if (occurrences == 0) return Evidence.none;
    if (games >= minGamesForPattern &&
        clearlyHigher(occurrences, sample, compHits, compN, ratio: 1.25)) {
      return Evidence.recurring;
    }
    return Evidence.normal;
  }
}

class MyMove {
  MyMove(this.game, this.review);
  final SavedGame game;
  final MoveReview review;
}

class OpeningProblem {
  OpeningProblem(this.opening, this.errors, this.games, this.side);
  final String opening;

  /// The colour the player had most often in these games.
  final Side side;
  final int errors;
  final int games;
}

class Insights {
  Insights._({
    required this.reviewedGames,
    required this.moves,
    required this.trend,
    required this.phaseAccuracy,
    required this.phaseMoves,
    required this.weaknesses,
    required this.missedTactics,
    required this.openingProblems,
    required this.results,
    required this.lessons,
    required this.habits,
    required this.clockGames,
    required this.gameHabits,
    required this.byColour,
  });

  /// Results and accuracy of the games played with each colour.
  final Map<Side, ColourStat> byColour;

  /// Every analysed game with its habit observations, oldest first (for
  /// measuring a focus on the games played since it started).
  final List<(SavedGame, GameHabits)> gameHabits;

  /// Habit statistics (see habits.dart), one per habit or bucket.
  final List<HabitStat> habits;

  /// Reviewed games whose PGN has clock times.
  final int clockGames;

  /// Games with a complete review and a known colour for the user.
  final int reviewedGames;
  final List<MyMove> moves;

  /// (game date, the user's accuracy in that game, the opponent), oldest
  /// first.
  final List<(DateTime, double, String?)> trend;
  final Map<Phase, double?> phaseAccuracy;
  final Map<Phase, int> phaseMoves;
  final List<WeaknessStat> weaknesses;
  final List<MyMove> missedTactics;
  final List<OpeningProblem> openingProblems;
  final Map<String, int> results;

  /// Learning points across reviewed games: kind -> (occurrences, games).
  final Map<LessonKind, (int, int)> lessons;

  /// A learning point is called recurring only with enough evidence.
  bool isRecurring(LessonKind k) {
    final v = lessons[k];
    return v != null &&
        reviewedGames >= minGamesForInsights &&
        v.$2 >= minGamesForPattern;
  }

  /// Titles of the recurring [weaknesses], furthest above your own rate first.
  List<String> get recurringWeaknesses {
    double excess(WeaknessStat w) =>
        w.baselineRate == 0 ? double.infinity : w.rate / w.baselineRate;
    final found = [
      for (final w in weaknesses)
        if (w.evidence(reviewedGames) == Evidence.recurring) w,
    ]..sort((a, b) => excess(b).compareTo(excess(a)));
    return [for (final w in found) w.title];
  }

  double? get averageAccuracy => _mean(trend.map((t) => t.$2));

  /// Mean accuracy of the last 10 games and of the 10 before them.
  (double?, double?) get recentVsPrevious {
    final acc = trend.map((t) => t.$2).toList();
    final recent = acc.length > 10 ? acc.sublist(acc.length - 10) : acc;
    final prev = acc.length > 10
        ? acc.sublist(acc.length > 20 ? acc.length - 20 : 0, acc.length - 10)
        : <double>[];
    return (_mean(recent), _mean(prev));
  }

  int count(MoveClass c) => moves.where((m) => m.review.cls == c).length;

  static Insights compute(
    List<SavedGame> games,
    Thresholds t, {
    ClassOptions options = const ClassOptions(),
    OpeningLookup? book,
    GameAnalysis Function(SavedGame)? analyse,
  }) {
    analyse ??= (g) => analyseGame(g, t, options: options, book: book);
    final used = [
      for (final g in games)
        if (g.myColor != null &&
            g.review != null &&
            g.review!.complete &&
            g.review!.matches(g.game))
          g,
    ]..sort((a, b) => a.date.compareTo(b.date));

    final moves = <MyMove>[];
    final trend = <(DateTime, double, String?)>[];
    final results = <String, int>{'win': 0, 'loss': 0, 'draw': 0};
    final lessonCounts = <LessonKind, (int, int)>{};
    final lessonGames = <LessonKind, Set<String>>{};
    final habitGames = <(String, GameHabits)>[];
    final gameHabits = <(SavedGame, GameHabits)>[];
    var clockGames = 0;
    final byColour = {Side.white: ColourStat(), Side.black: ColourStat()};
    for (final g in used) {
      final ga = analyse(g);
      final rs = ga.reviews;
      habitGames.add((g.id, ga.habits));
      gameHabits.add((g, ga.habits));
      if (g.game.clocks.isNotEmpty) clockGames++;
      final mine = [
        for (final r in rs)
          if (r != null && r.mover == g.myColor && !r.cls.isRoutine)
            MyMove(g, r),
      ];
      moves.addAll(mine);
      for (final l in ga.lessons) {
        final (n, games) = lessonCounts[l.kind] ?? (0, 0);
        final seen = lessonGames.putIfAbsent(l.kind, () => <String>{});
        lessonCounts[l.kind] = (n + 1, seen.add(g.id) ? games + 1 : games);
      }
      final acc = summarize(rs, g.myColor!).accuracy;
      if (acc != null) trend.add((g.date, acc, g.opponent));
      final res = g.myResult;
      if (res != null) results[res] = results[res]! + 1;
      byColour[g.myColor!]!.add(res, acc);
    }

    bool err(MyMove m) => m.review.cls.isError;
    bool serious(MyMove m) => m.review.cls.isSerious;

    // Each weakness compares the moves in its situation with your moves
    // outside it, counting the same severity of error on both sides, so a
    // narrow category is never judged against a broader or milder baseline.
    WeaknessStat stat(
      String title,
      String desc,
      bool Function(MyMove) inScope,
      bool Function(MyMove) isHit, {
      bool Function(MyMove)? compScope,
      bool Function(MyMove)? compHit,
    }) {
      final scope = moves.where(inScope).toList();
      final hits = scope.where(isHit).toList();
      final comp = moves
          .where((m) => !inScope(m) && (compScope?.call(m) ?? true))
          .toList();
      return WeaknessStat(
        title: title,
        description: desc,
        occurrences: hits.length,
        games: hits.map((m) => m.game.id).toSet().length,
        sample: scope.length,
        compHits: comp.where(compHit ?? isHit).length,
        compN: comp.length,
      );
    }

    bool hasTag(MyMove m, MoveTag t) => m.review.tags.contains(t);
    final weaknesses = [
      stat(
        'Tactics',
        'Mistakes or blunders in positions where Stockfish\'s move was a '
            'capture, check or promotion, or where a forced mate was missed, '
            'compared with your other moves.',
        (m) => m.review.bestIsForcing || hasTag(m, MoveTag.missedMate),
        (m) => serious(m) || hasTag(m, MoveTag.missedMate),
        compHit: serious,
      ),
      stat(
        'Defence',
        'Mistakes or blunders while holdable but worse (20% to 40% winning '
            'chances), or moves that allowed a forced mate, compared with '
            'your moves from 40% up.',
        (m) =>
            (m.review.winBefore >= 20 && m.review.winBefore < 40) ||
            hasTag(m, MoveTag.allowedMate),
        (m) => serious(m) || hasTag(m, MoveTag.allowedMate),
        compScope: (m) => m.review.winBefore >= 40,
        compHit: serious,
      ),
      stat(
        'Converting advantages',
        'Mistakes or blunders while you had at least 70% winning chances, '
            'compared with your moves from 10% to 70%.',
        (m) => m.review.winBefore >= 70,
        serious,
        compScope: (m) => m.review.winBefore >= 10,
      ),
      stat(
        'Opening',
        'Inaccuracies or worse in the first 10 moves, compared with the '
            'rest of the game.',
        (m) => m.review.phase == Phase.opening,
        err,
      ),
      stat(
        'Quiet middlegames',
        'Inaccuracies or worse in roughly balanced middlegame positions where '
            'the best move was not a capture, check or promotion, compared '
            'with your other moves.',
        (m) =>
            m.review.phase == Phase.middlegame &&
            !m.review.bestIsForcing &&
            m.review.winBefore >= 35 &&
            m.review.winBefore <= 65,
        err,
      ),
      stat(
        'Endgame',
        'Inaccuracies or worse once at most six pieces (excluding kings and '
            'pawns) remain, compared with the rest of the game.',
        (m) => m.review.phase == Phase.endgame,
        err,
      ),
    ];

    final phaseAccuracy = <Phase, double?>{};
    final phaseMoves = <Phase, int>{};
    for (final p in Phase.values) {
      final pm = moves.where((m) => m.review.phase == p);
      phaseMoves[p] = pm.length;
      phaseAccuracy[p] = _mean(pm.map((m) => m.review.accuracy));
    }

    final missed = moves
        .where(
          (m) =>
              m.review.tags.contains(MoveTag.tacticalMiss) ||
              m.review.tags.contains(MoveTag.missedMate),
        )
        .toList()
        .reversed
        .toList();

    // Opening errors grouped by the PGN "Opening" (or ECO) header.
    final names = <String, String?>{};
    final byOpening = <String, List<MyMove>>{};
    for (final m in moves) {
      if (m.review.phase != Phase.opening || !err(m)) continue;
      final name = names.putIfAbsent(
        m.game.id,
        () => openingName(m.game.game, book: book is OpeningBook ? book : null),
      );
      if (name == null) continue;
      (byOpening[name] ??= []).add(m);
    }
    final openingProblems = [
      for (final e in byOpening.entries)
        if (e.value.map((m) => m.game.id).toSet().length >= minGamesForPattern)
          OpeningProblem(
            e.key,
            e.value.length,
            e.value.map((m) => m.game.id).toSet().length,
            e.value.where((m) => m.game.myColor == Side.white).length * 2 >=
                    e.value.length
                ? Side.white
                : Side.black,
          ),
    ]..sort((a, b) => b.errors.compareTo(a.errors));

    return Insights._(
      reviewedGames: used.length,
      moves: moves,
      trend: trend,
      phaseAccuracy: phaseAccuracy,
      phaseMoves: phaseMoves,
      weaknesses: weaknesses,
      missedTactics: missed,
      openingProblems: openingProblems,
      results: results,
      lessons: lessonCounts,
      habits: aggregateHabits(habitGames),
      clockGames: clockGames,
      gameHabits: gameHabits,
      byColour: byColour,
    );
  }
}

/// Games, results and mean accuracy with one colour.
class ColourStat {
  int games = 0, wins = 0, draws = 0, losses = 0;
  double _accSum = 0;
  int _accN = 0;

  void add(String? result, double? accuracy) {
    games++;
    switch (result) {
      case 'win':
        wins++;
      case 'draw':
        draws++;
      case 'loss':
        losses++;
    }
    if (accuracy != null) {
      _accSum += accuracy;
      _accN++;
    }
  }

  double? get accuracy => _accN == 0 ? null : _accSum / _accN;

  /// Wins count 1, draws a half; null with no finished game.
  double? get score {
    final played = wins + draws + losses;
    return played == 0 ? null : (wins + draws / 2) / played;
  }
}

/// Everything derived from one reviewed game: both sides' move reviews, the
/// user's learning points and habit observations.
class GameAnalysis {
  GameAnalysis(this.reviews, this.lessons, this.habits);
  final List<MoveReview?> reviews;
  final List<Lesson> lessons;
  final GameHabits habits;
}

/// Analyses one reviewed game ([SavedGame.myColor] and a complete review
/// must be present).
GameAnalysis analyseGame(
  SavedGame g,
  Thresholds t, {
  ClassOptions options = const ClassOptions(),
  OpeningLookup? book,
}) {
  final rs = reviewMoves(g.game, g.review!, t, options: options, book: book);
  return GameAnalysis(
    rs,
    findLessons(g.game, g.review!, rs, side: g.myColor),
    detectHabits(
      game: g.game,
      data: g.review!,
      reviews: rs,
      me: g.myColor!,
      book: book is OpeningBook ? book : null,
    ),
  );
}

/// Remembers each game's analysis, so a new game or a changed setting never
/// re-analyses the games that did not change.
class InsightsCache {
  final _byKey = <String, GameAnalysis>{};

  String keyOf(
    SavedGame g,
    Thresholds t,
    ClassOptions options,
    OpeningLookup? book,
  ) =>
      '${g.id}|${g.pgn.length}|${g.review?.createdAt.microsecondsSinceEpoch}|'
      '${jsonEncode(t.toJson())}|${jsonEncode(options.toJson())}|'
      '${book == null ? 0 : identityHashCode(book)}';

  GameAnalysis? peek(
    SavedGame g,
    Thresholds t,
    ClassOptions options,
    OpeningLookup? book,
  ) => _byKey[keyOf(g, t, options, book)];

  GameAnalysis get(
    SavedGame g,
    Thresholds t,
    ClassOptions options,
    OpeningLookup? book,
  ) => _byKey.putIfAbsent(
    keyOf(g, t, options, book),
    () => analyseGame(g, t, options: options, book: book),
  );

  /// Forgets analyses that no current game uses any more.
  void keepOnly(Set<String> keys) =>
      _byKey.removeWhere((k, _) => !keys.contains(k));
}

/// The opening of [g], so every source groups alike: the PGN `Opening`
/// header (Lichess), else the book's name for the deepest named position
/// reached (what the Opening Trainer shows), else the Chess.com `ECOUrl`
/// (hyphenated name), else the bare `ECO` code.
String? openingName(ChessGame g, {OpeningBook? book}) {
  final h = g.headers;
  final o = h['Opening'];
  if (o != null && o != '?') return o;
  final named = book?.openingOf(g)?.$2;
  if (named != null) return named;
  final seg = Uri.tryParse(h['ECOUrl'] ?? '')?.pathSegments.lastOrNull;
  if (seg != null && seg.isNotEmpty) {
    final n = seg.replaceAll('-', ' ').replaceFirst(RegExp(r'\s\d+\.+.*$'), '');
    if (n.isNotEmpty) return n;
  }
  final eco = h['ECO'];
  return eco == null || eco == '?' ? null : eco;
}

double? _mean(Iterable<double> xs) {
  if (xs.isEmpty) return null;
  return xs.reduce((a, b) => a + b) / xs.length;
}

extension SideName on Side {
  String get label => this == Side.white ? 'White' : 'Black';
}
