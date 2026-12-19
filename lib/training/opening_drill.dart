import 'dart:math';

import 'package:dartchess/dartchess.dart';

import '../analysis/openings.dart';
import '../analysis/review.dart' show bookKey;
import '../chess/chess_game.dart';
import 'habit_drill.dart' show MoveEvaluator;

/// A move of the player's that left known theory, and how often.
class BookExit {
  BookExit(this.game, this.ply);

  /// One of the games it happened in, and the index of the move there.
  final ChessGame game;
  final int ply;
  int count = 0;

  Position get before => game.positionAt(ply);
  String get san => game.plies[ply].san;

  /// The position and the move: what progress is saved under.
  String get key => '${bookKey(before)} ${game.plies[ply].uci}';
}

/// The opening moves of the player's own games with one colour.
class Repertoire {
  Repertoire(Iterable<ChessGame> games, this.side, this.book) {
    final exits = <String, BookExit>{};
    for (final g in games) {
      if (!g.startsFromStandard) continue;
      count++;
      var known = true;
      for (var i = 0; i < min(g.length, depth); i++) {
        final before = g.positionAt(i);
        final at = _moves.putIfAbsent(bookKey(before), () => {});
        at[g.plies[i].uci] = (at[g.plies[i].uci] ?? 0) + 1;
        if (known && !book.contains(g.plies[i].after)) {
          known = false;
          if (before.turn == side) {
            exits
                .putIfAbsent(BookExit(g, i).key, () => BookExit(g, i))
                .count++;
          }
        }
      }
    }
    leaks = exits.values.toList()..sort((a, b) => b.count.compareTo(a.count));
  }

  /// Plies of each game that are looked at (ten moves each side).
  static const depth = 20;

  final Side side;
  final OpeningBook book;
  int count = 0;
  final _moves = <String, Map<String, int>>{};

  /// Where the player most often left theory first, most frequent first.
  late final List<BookExit> leaks;

  /// What was played from [pos] in these games, with how often.
  Map<String, int> movesAt(Position pos) => _moves[bookKey(pos)] ?? const {};

  /// The legal moves from [pos] that stay in known theory, in SAN.
  List<String> bookMoves(Position pos) => [
    for (final e in pos.legalMoves.entries)
      for (final to in e.value.squares)
        if (NormalMove(from: e.key, to: to) case final m
            when pos.isLegal(m) && book.contains(pos.play(m)))
          pos.makeSan(m).$2,
  ];

  /// The player's most frequent move from [pos], in SAN.
  String? usualMove(Position pos) {
    final moves = movesAt(pos);
    if (moves.isEmpty) return null;
    final top = moves.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    final m = Move.parse(top);
    return m == null || !pos.isLegal(m) ? null : pos.makeSan(m).$2;
  }
}

/// Plays through the openings: the opponent answers as the player's opponents
/// did, and the player has to stay in theory.
class OpeningDrill {
  OpeningDrill(this.repertoire, {Random? random})
    : position = Chess.initial,
      _random = random ?? Random() {
    _opponent();
  }

  final Repertoire repertoire;
  final Random _random;
  Position position;
  Move? lastMove;
  String? message;

  /// Why the line is over; null while it goes on.
  String? finished;
  bool lastWrong = false;

  String? get openingName {
    final n = repertoire.book.nameOf(position);
    return n == null ? null : '${n.$1} ${n.$2}';
  }

  /// The player's move. A move outside theory is refused.
  bool play(NormalMove move) {
    if (finished != null ||
        position.turn != repertoire.side ||
        !position.isLegal(move)) {
      return false;
    }
    final san = position.makeSan(move).$2;
    final usual = repertoire.usualMove(position);
    if (!repertoire.book.contains(position.play(move))) {
      lastWrong = true;
      final others = repertoire.bookMoves(position).take(4).join(', ');
      message = '$san leaves known theory. Try $others.';
      return false;
    }
    lastWrong = false;
    message = usual != null && usual != san
        ? '$san is theory. In your games you usually play $usual.'
        : '$san is theory.';
    position = position.play(move);
    lastMove = move;
    _opponent();
    return true;
  }

  /// Plays the opponent's moves and notices when the line ends.
  void _opponent() {
    if (position.turn != repertoire.side) {
      final moves = repertoire.movesAt(position);
      if (moves.isEmpty) {
        finished = 'That is as far as your games go.';
        return;
      }
      var pick = _random.nextInt(moves.values.fold(0, (a, b) => a + b));
      final uci = moves.entries.firstWhere((e) => (pick -= e.value) < 0).key;
      final m = Move.parse(uci)!;
      position = position.play(m);
      lastMove = m;
    }
    if (repertoire.bookMoves(position).isEmpty) {
      finished = 'No more known theory from here.';
    }
  }
}

/// Repeating one line until the move that went wrong in it is learned: the
/// game's own moves up to it, then [target]. A run is clean when it had no
/// wrong try.
class OpeningFix {
  OpeningFix(this.exit, this.target) {
    restart();
  }

  static const runsToLearn = 3;

  final BookExit exit;

  /// The move to learn instead of the one played in the game.
  final Move target;

  late Position position;
  Move? lastMove;
  bool clean = true;
  bool done = false;

  /// The moves played in this run, in SAN.
  final line = <String>[];

  /// The player's move that is asked for now.
  Move get wanted => line.length == exit.ply
      ? target
      : Move.parse(exit.game.plies[line.length].uci)!;

  void restart() {
    position = Chess.initial;
    lastMove = null;
    clean = true;
    done = false;
    line.clear();
    _opponent();
  }

  /// The player's move; anything but [wanted] is refused.
  bool play(NormalMove move) {
    // Compared by the result: castling has two spellings.
    if (done ||
        !position.isLegal(move) ||
        position.play(move).fen != position.play(wanted).fen) {
      if (!done) clean = false;
      return false;
    }
    done = line.length == exit.ply;
    _apply(move);
    if (!done) _opponent();
    return true;
  }

  void _apply(Move move) {
    line.add(position.makeSan(move).$2);
    position = position.play(move);
    lastMove = move;
  }

  /// The opponent's move as it came in the game.
  void _opponent() {
    if (line.length < exit.ply && position.turn != exit.before.turn) {
      _apply(Move.parse(exit.game.plies[line.length].uci)!);
    }
  }
}

/// What the engine thinks of a move that left theory, for the side that
/// played it.
class FixAdvice {
  const FixAdvice({
    required this.best,
    required this.bestSan,
    required this.bestWin,
    required this.playedWin,
    required this.bestPv,
    required this.replyPv,
    required this.agrees,
  });

  final Move best;
  final String bestSan;

  /// Winning chances (percent) after the best move and after the one played.
  final double bestWin, playedWin;

  /// The engine's line from the position, and after the move played.
  final List<String> bestPv, replyPv;

  /// The move played is the engine's own choice.
  final bool agrees;

  double get cost => max(0, bestWin - playedWin);
}

/// Null when the engine gave no answer.
Future<FixAdvice?> assessExit(BookExit exit, MoveEvaluator evaluate) async {
  final before = exit.before;
  final played = Move.parse(exit.game.plies[exit.ply].uci)!;
  final best = await evaluate(before.fen, before.turn);
  if (best == null || best.pv.isEmpty) return null;
  final move = Move.parse(best.pv.first);
  if (move == null || !before.isLegal(move)) return null;
  final mine = await evaluate(before.play(played).fen, before.turn);
  if (mine == null) return null;
  return FixAdvice(
    best: move,
    bestSan: before.makeSan(move).$2,
    bestWin: best.win,
    playedWin: mine.win,
    bestPv: best.pv,
    replyPv: mine.pv,
    agrees: before.play(move).fen == before.play(played).fen,
  );
}
