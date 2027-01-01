import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../analysis/habits.dart';
import '../analysis/insights.dart' show Evidence;
import '../analysis/review.dart';
import '../chess/chess_game.dart';
import '../storage/game_store.dart';
import 'endgame_catalog.dart';
import 'endgame_progress.dart';
import 'endgames.dart';
import 'puzzle.dart';
import 'training_store.dart';

/// Win-percentage points a drill answer may be worse than Stockfish's best
/// and still pass.
const habitTolerance = 3.0;

/// Seconds of the "Think first" lock on rushed positions: the usual wait, and
/// the ones to choose from (0 is off).
const defaultThinkSeconds = 10;
const thinkChoices = [0, 5, 10, 15];

/// One position of the player's own game where a habit fired, ready to be
/// played again. Everything shown about it comes from the stored review.
class HabitPosition {
  HabitPosition({
    required this.habit,
    required this.gameId,
    required this.ply,
    required this.fen,
    required this.playedSan,
    required this.playedUci,
    required this.bestUci,
    required this.bestSan,
    required this.bestWin,
    required this.loss,
    required this.beforeLabel,
    required this.afterLabel,
    this.prevFen,
    this.prevUci,
    this.seconds,
    this.bestPv = const [],
    this.replyPv = const [],
    this.name,
  });

  /// Heads the position instead of the habit's name (not saved).
  final String? name;

  /// The engine's line from the best move, and from the opponent's reply to
  /// the move played in the game (both UCI, from the stored review; may be
  /// empty). The second is the refutation of the game move.
  final List<String> bestPv, replyPv;

  /// The habit this position belongs to; null for a missed tactic that is
  /// not tied to one.
  final HabitId? habit;
  final String gameId;
  final int ply;

  /// The position to solve (the player to move).
  final String fen;
  final String playedSan, playedUci;
  final String bestUci, bestSan;

  /// The mover's winning chances after the engine's best move, in percent.
  final double bestWin;

  /// Win-percentage points the game move lost.
  final double loss;

  /// Engine scores before the move and after the game move.
  final String beforeLabel, afterLabel;

  /// The position before the opponent's last move and that move, so a failed
  /// position can join the blunder queue (null on the first move).
  final String? prevFen, prevUci;

  /// How long the player took in the game, when the PGN has clocks.
  final double? seconds;

  Side get side => Setup.parseFen(fen).turn;

  String get label => name ?? habit?.label ?? 'Missed tactic';

  /// Where it is kept in the blunder queue.
  String get blunderId => 'habit:${habit?.name ?? 'tactic'}:$fen';

  /// Rushed positions get the "Think first" lock.
  bool get thinkFirst =>
      habit == HabitId.impulse || habit == HabitId.timeTrouble;

  /// The one-line comparison shown after an answer, built from engine output.
  String get comparison =>
      'Your game move $playedSan lost ${loss.round()} points '
      '($beforeLabel to $afterLabel). Stockfish preferred $bestSan '
      '($beforeLabel).';

  Map<String, dynamic> toMeta() => {
    'id': habit?.name ?? 'tactic',
    'g': gameId,
    'ply': ply,
    'pl': playedUci,
    'bs': bestSan,
    'bw': bestWin,
    'loss': loss,
    'b4': beforeLabel,
    'af': afterLabel,
    'sec': ?seconds,
    if (bestPv.isNotEmpty) 'bpv': bestPv,
    if (replyPv.isNotEmpty) 'rpv': replyPv,
  };

  /// Rebuilds a position saved in the blunder queue ([puzzle] is the
  /// opponent's move followed by the best reply, [meta] from [toMeta]).
  static HabitPosition? fromBlunder(
    Puzzle puzzle,
    String playedSan,
    Map<String, dynamic> meta,
  ) {
    try {
      final id = meta['id'] as String;
      final habit = id == 'tactic' ? null : HabitId.values.byName(id);
      final before = Chess.fromSetup(Setup.parseFen(puzzle.fen));
      final opp = Move.parse(puzzle.moves.first)!;
      return HabitPosition(
        habit: habit,
        gameId: meta['g'] as String,
        ply: meta['ply'] as int,
        fen: before.play(opp).fen,
        playedSan: playedSan,
        playedUci: meta['pl'] as String,
        bestUci: puzzle.moves[1],
        bestSan: meta['bs'] as String,
        bestWin: (meta['bw'] as num).toDouble(),
        loss: (meta['loss'] as num).toDouble(),
        beforeLabel: meta['b4'] as String,
        afterLabel: meta['af'] as String,
        prevFen: puzzle.fen,
        prevUci: puzzle.moves.first,
        seconds: (meta['sec'] as num?)?.toDouble(),
        bestPv: (meta['bpv'] as List?)?.cast<String>() ?? const [],
        replyPv: (meta['rpv'] as List?)?.cast<String>() ?? const [],
      );
    } on Object {
      return null;
    }
  }
}

/// Up to [limit] positions where [stat] fired, newest game first and, within
/// a game, the costliest first. [games] must contain the games of its events.
List<HabitPosition> habitPositions(
  HabitStat stat,
  Iterable<SavedGame> games, {
  int limit = 12,
}) {
  final byId = {for (final g in games) g.id: g};
  return _newestFirst([
    for (final (id, ply) in stat.events)
      ?_positionAt(byId[id], ply, stat.habit),
  ], limit);
}

/// The player's missed tactics (see [Insights.missedTactics]) as drill
/// positions, newest game first.
List<HabitPosition> missedTacticPositions(
  Iterable<(SavedGame, int)> moves, {
  int limit = 12,
}) => _newestFirst([
  for (final (g, ply) in moves) ?_positionAt(g, ply, null),
], limit);

List<HabitPosition> _newestFirst(
  List<(DateTime, HabitPosition)?> found,
  int n,
) {
  final list = found.nonNulls.toList()
    ..sort((x, y) {
      final d = y.$1.compareTo(x.$1);
      return d != 0 ? d : y.$2.loss.compareTo(x.$2.loss);
    });
  return [for (final f in list.take(n)) f.$2];
}

/// The player's [mistakes] in a reviewed [game] as drill positions, in the
/// order given.
List<HabitPosition> mistakePositions(
  ChessGame game,
  GameReview data,
  Iterable<MoveReview> mistakes,
) => [
  for (final m in mistakes)
    ?habitPositionAt(
      game,
      data,
      m.ply,
      gameId: '',
      name:
          '${game.positionAt(m.ply).fullmoves}'
          '${m.mover == Side.white ? '.' : '…'} ${m.san} was '
          '${m.cls == MoveClass.blunder ? 'a blunder' : 'a mistake'}',
    ),
];

/// The position before move [ply] of [g], with what its review says; null
/// when the review has no usable best move there.
(DateTime, HabitPosition)? _positionAt(SavedGame? g, int ply, HabitId? habit) {
  final data = g?.review;
  if (g == null || data == null) return null;
  final p = habitPositionAt(g.game, data, ply, gameId: g.id, habit: habit);
  return p == null ? null : (g.date, p);
}

/// The position before move [ply] of [game] as a drill position; null when
/// [data] has no usable best move there.
HabitPosition? habitPositionAt(
  ChessGame game,
  GameReview data,
  int ply, {
  required String gameId,
  HabitId? habit,
  String? name,
}) {
  if (ply >= data.positions.length - 1) return null;
  final a = data.positions[ply], b = data.positions[ply + 1];
  final best = a?.bestMove;
  if (a == null || b == null || best == null) return null;
  final pos = game.positionAt(ply);
  final played = game.plies[ply];
  final bestMove = Move.parse(best);
  if (best == played.uci || bestMove == null || !pos.isLegal(bestMove)) {
    return null;
  }
  final mover = pos.turn;
  final wb = a.eval.winPercentFor(mover), wa = b.eval.winPercentFor(mover);
  return HabitPosition(
    habit: habit,
    name: name,
    gameId: gameId,
    ply: ply,
    fen: pos.fen,
    playedSan: played.san,
    playedUci: played.uci,
    bestUci: best,
    bestSan: pos.makeSan(bestMove).$2,
    bestWin: wb,
    loss: math.max(0, wb - wa),
    beforeLabel: a.eval.label,
    afterLabel: b.eval.label,
    prevFen: ply == 0 ? null : game.positionAt(ply - 1).fen,
    prevUci: ply == 0 ? null : game.plies[ply - 1].uci,
    seconds: secondsSpent(game, ply),
    bestPv: a.pv,
    replyPv: b.pv,
  );
}

// --- where each habit sends the player -------------------------------------

enum RemedyKind { ownDrill, quickFix, openingTrainer, endgameDrill }

class Remedy {
  const Remedy(this.kind, this.label);
  final RemedyKind kind;
  final String label;
}

const _own = Remedy(RemedyKind.ownDrill, 'Drill my positions');

/// The trainings that fit a habit. Every habit can be drilled on the
/// player's own positions; the others add a matching trainer.
List<Remedy> remediesFor(HabitId h) => switch (h) {
  HabitId.outOfBook || HabitId.colourGap => const [
    Remedy(RemedyKind.openingTrainer, 'Open the Opening Trainer'),
    _own,
  ],
  HabitId.passiveKing || HabitId.missedSimplify => const [
    _own,
    Remedy(RemedyKind.endgameDrill, 'Open the matching endgame drill'),
  ],
  HabitId.missedPunish || HabitId.ignoredThreat || HabitId.pieceBlindSpot =>
    const [_own, Remedy(RemedyKind.quickFix, 'Quick fix: 12 puzzles')],
  _ => const [_own],
};

// --- quick fix puzzles ----------------------------------------------------

const _quickThemes = {
  HabitId.missedPunish: {'advantage', 'crushing', 'hangingPiece'},
  HabitId.ignoredThreat: {
    'hangingPiece',
    'defensiveMove',
    'escape',
    'trappedPiece',
  },
  HabitId.pieceBlindSpot: {
    'fork',
    'pin',
    'skewer',
    'discoveredAttack',
    'hangingPiece',
    'doubleCheck',
  },
};

/// The role of the piece that plays the first move the solver must find.
Role? _solverRole(Puzzle p) {
  try {
    final pos = Chess.fromSetup(Setup.parseFen(p.fen))
        .play(Move.parse(p.moves[0])!);
    final m = Move.parse(p.moves[1]);
    return m is NormalMove ? pos.board.pieceAt(m.from)?.role : null;
  } on Object {
    return null;
  }
}

/// [count] puzzles for [habit], near [rating] and shuffled with [seed]. For
/// the piece blind spot ([key] is the piece's name, e.g. `knight`) only
/// puzzles won by that piece. Fewer are returned when the library has fewer.
List<Puzzle> quickFixPuzzles(
  Iterable<Puzzle> catalogue,
  HabitId habit, {
  String key = '',
  required int rating,
  int count = 12,
  int seed = 1,
  Set<String> exclude = const {},
}) {
  final themes = _quickThemes[habit];
  if (themes == null) return const [];
  final role = habit == HabitId.pieceBlindSpot && key.isNotEmpty
      ? Role.values.where((r) => r.name == key).firstOrNull
      : null;
  final pool = [
    for (final p in catalogue)
      if (!exclude.contains(p.id) &&
          p.moves.length >= 2 &&
          p.themes.any(themes.contains))
        p,
  ];
  final roles = <String, Role?>{};
  bool fits(Puzzle p, int width) =>
      (p.rating - rating).abs() <= width &&
      (role == null || (roles[p.id] ??= _solverRole(p)) == role);
  // Widen the rating window until there are enough puzzles.
  for (final width in const [250, 500, 800, 5000]) {
    final hits = pool.where((p) => fits(p, width)).toList();
    if (hits.length >= count || width == 5000) {
      hits.shuffle(math.Random(seed));
      return hits.take(count).toList();
    }
  }
  return const [];
}

/// The puzzle rating to aim a quick fix at: the calibrated estimate, else the
/// median of the player's own ratings in recent games, else 1200.
int quickFixRating(TrainingProfile? profile, Iterable<SavedGame> games) {
  if (profile != null && profile.calibrated) return profile.estimate.round();
  return recentRating(games) ?? 1200;
}

/// The median of the player's own ratings in their latest 20 games; null when
/// none of these has one.
int? recentRating(Iterable<SavedGame> games) {
  final recent = games.toList()..sort((a, b) => b.date.compareTo(a.date));
  final elos = <int>[];
  for (final g in recent.take(20)) {
    final side = g.myColor;
    if (side == null) continue;
    final e = int.tryParse(
      g.headers[side == Side.white ? 'WhiteElo' : 'BlackElo'] ?? '',
    );
    if (e != null) elos.add(e);
  }
  if (elos.isEmpty) return null;
  elos.sort();
  return elos[elos.length ~/ 2];
}

// --- deep links -------------------------------------------------------------

/// Which endgame category a position belongs to, from the material left.
String endgameCategoryOf(Position pos) {
  final b = pos.board;
  final queens = b.queens.size, rooks = b.rooks.size;
  final minors = b.knights.size + b.bishops.size;
  if (queens > 0 && rooks + minors == 0) return 'queen';
  if (rooks > 0 && queens + minors == 0) return 'rook';
  if (minors > 0 && queens + rooks == 0) return 'minor-piece';
  if (queens + rooks + minors == 0) return 'pawn';
  return 'imbalances';
}

/// The first drill of [pos]'s category the player has not solved yet (else
/// the first one of it).
EndgameDrill? endgameDrillFor(Position pos, EndgameProgress progress) {
  final cat = endgameCategories
      .where((c) => c.id == endgameCategoryOf(pos))
      .firstOrNull;
  if (cat == null) return null;
  return cat.drills.where((d) => !progress.solved(d.id)).firstOrNull ??
      cat.drills.firstOrNull;
}

/// An opening to practise: a colour and, when known, the opening's family
/// (the part of its name before a colon).
class OpeningFocus {
  const OpeningFocus(this.side, [this.family]);
  final Side side;
  final String? family;

  /// From an out-of-book bucket key such as `White|Sicilian Defense`.
  static OpeningFocus? fromKey(String key) {
    final i = key.indexOf('|');
    if (i < 0) return null;
    final side = key.substring(0, i) == 'White' ? Side.white : Side.black;
    final name = key.substring(i + 1);
    return OpeningFocus(side, name == 'Unnamed opening' ? null : name);
  }
}

// --- choosing a focus -------------------------------------------------------

/// The recurring habit that costs the most: the errors beyond what the
/// comparison rate would give. Habits in [skip] (ids as `habit|key`) are left
/// out. Null when nothing recurs.
HabitStat? suggestFocus(
  Iterable<HabitStat> stats,
  int reviewedGames, {
  Set<String> skip = const {},
}) {
  HabitStat? best;
  var bestExcess = 0.0;
  for (final s in stats) {
    if (s.evidence(reviewedGames) != Evidence.recurring) continue;
    if (skip.contains('${s.habit.name}|${s.key}')) continue;
    final excess = s.hits - s.exposed * s.compRate;
    if (excess > bestExcess) {
      best = s;
      bestExcess = excess;
    }
  }
  return best;
}
