import 'package:dartchess/dartchess.dart';

import '../analysis/habits.dart' show secondsSpent;
import '../analysis/review.dart';
import '../storage/game_store.dart';
import 'blunder_store.dart';
import 'remediation.dart';

/// Said when the player tries their game move again.
const repeatedGameMove =
    'That\'s what you played in the game — try a different idea.';

/// What the player should remember about a position from their own game: who
/// it was against, what they played, and how the position came about.
class GameContext {
  const GameContext({
    required this.steps,
    required this.playedSan,
    required this.playedUci,
    this.opponent,
    this.cls,
    this.seconds,
    this.replyPv = const [],
  });

  /// The position to solve first, then the positions up to two half-moves
  /// before it; each with the move (UCI) that led to it.
  final List<(Position position, String? lastMove)> steps;
  final String playedSan, playedUci;
  final String? opponent;

  /// What the move was called, when it was an error.
  final MoveClass? cls;

  /// How long the player took over it, when the game has clocks.
  final double? seconds;

  /// The engine's answer to the game move from the stored review (UCI).
  final List<String> replyPv;

  /// The most half-moves the board can go back.
  int get canGoBack => steps.length - 1;

  /// "vs. Magnus · Move 24 · You played Bxf7+ (Blunder) · 12 s".
  String get title {
    final c = cls;
    return [
      if (opponent != null) 'vs. $opponent',
      'Move ${steps.first.$1.fullmoves}',
      'You played $playedSan'
          '${c != null && c.isError ? ' (${c.label})' : ''}',
      if (seconds != null) '${seconds!.round()} s',
    ].join(' · ');
  }
}

/// The context of the position [fen], where [playedSan] was played. The game
/// is looked up in [games], by [gameId] and [ply] when they are known and else
/// by the position itself. Without the game, [prevFen] and [prevUci] (the
/// opponent's last move) still allow one step back. Null when [playedSan] is
/// not a move of the position.
GameContext? gameContext({
  required String fen,
  required String playedSan,
  required Iterable<SavedGame> games,
  required Thresholds thresholds,
  String? gameId,
  int? ply,
  String? prevFen,
  String? prevUci,
  double? loss,
  double? seconds,
  List<String> replyPv = const [],
}) {
  final Position pos;
  try {
    pos = Chess.fromSetup(Setup.parseFen(fen));
  } on Object {
    return null;
  }
  final played = pos.parseSan(playedSan);
  if (played == null) return null;

  final found = _find(pos, playedSan, games, gameId, ply);
  final steps = <(Position, String?)>[];
  if (found case (final g, final i)?) {
    for (var k = i; k >= 0 && k >= i - 2; k--) {
      steps.add((
        g.game.positionAt(k),
        k == 0 ? null : g.game.plies[k - 1].uci,
      ));
    }
    final r = g.review;
    if (r != null && r.matches(g.game) && i + 1 < r.positions.length) {
      final a = r.positions[i], b = r.positions[i + 1];
      if (a != null && b != null) {
        loss ??=
            a.eval.winPercentFor(pos.turn) - b.eval.winPercentFor(pos.turn);
        if (replyPv.isEmpty) replyPv = b.pv;
      }
    }
    seconds ??= secondsSpent(g.game, i);
  } else {
    steps.add((pos, prevUci));
    if (prevFen != null && prevUci != null) {
      try {
        steps.add((Chess.fromSetup(Setup.parseFen(prevFen)), null));
      } on Object {
        // No step back then.
      }
    }
  }
  return GameContext(
    steps: steps,
    playedSan: playedSan,
    playedUci: played.uci,
    opponent: found?.$1.opponent,
    cls: loss == null ? null : thresholds.classify(loss),
    seconds: seconds,
    replyPv: replyPv,
  );
}

/// The game and the move index where [san] was played in [pos].
(SavedGame, int)? _find(
  Position pos,
  String san,
  Iterable<SavedGame> games,
  String? gameId,
  int? ply,
) {
  bool at(SavedGame g, int i) =>
      i >= 0 &&
      i < g.game.length &&
      g.game.plies[i].san == san &&
      g.game.positionAt(i).fen == pos.fen;

  if (gameId != null && gameId.isNotEmpty && ply != null) {
    for (final g in games) {
      if (g.id == gameId) return at(g, ply) ? (g, ply) : null;
    }
  }
  final bare = san.replaceAll(RegExp(r'[+#]'), '');
  for (final g in games) {
    // Reading a game takes time; its text says whether it can be the one.
    if (!g.pgn.contains(bare)) continue;
    final start = g.game.initial;
    final i =
        (pos.fullmoves - start.fullmoves) * 2 +
        (pos.turn == Side.black ? 1 : 0) -
        (start.turn == Side.black ? 1 : 0);
    if (at(g, i)) return (g, i);
  }
  return null;
}

GameContext? blunderContext(
  Blunder b,
  Iterable<SavedGame> games,
  Thresholds thresholds,
) {
  try {
    final before = Chess.fromSetup(Setup.parseFen(b.puzzle.fen));
    return gameContext(
      fen: before.play(Move.parse(b.puzzle.moves.first)!).fen,
      playedSan: b.played,
      games: games,
      thresholds: thresholds,
      gameId: b.gameId,
      ply: b.ply,
      prevFen: b.puzzle.fen,
      prevUci: b.puzzle.moves.first,
      loss: b.loss,
    );
  } on Object {
    return null;
  }
}

GameContext? habitContext(
  HabitPosition p,
  Iterable<SavedGame> games,
  Thresholds thresholds,
) => gameContext(
  fen: p.fen,
  playedSan: p.playedSan,
  games: games,
  thresholds: thresholds,
  gameId: p.gameId,
  ply: p.ply,
  prevFen: p.prevFen,
  prevUci: p.prevUci,
  loss: p.loss,
  seconds: p.seconds,
  replyPv: p.replyPv,
);
