import 'dart:math';

import 'package:dartchess/dartchess.dart';

import '../analysis/openings.dart';
import '../analysis/review.dart' show bookKey;
import '../chess/chess_game.dart';

/// A move of the player's that left known theory, and how often.
class BookExit {
  BookExit(this.game, this.ply);

  /// One of the games it happened in, and the index of the move there.
  final ChessGame game;
  final int ply;
  int count = 0;

  Position get before => game.positionAt(ply);
  String get san => game.plies[ply].san;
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
                .putIfAbsent(
                  '${bookKey(before)} ${g.plies[i].uci}',
                  () => BookExit(g, i),
                )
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
  OpeningDrill(this.repertoire, {Position? from, Random? random})
    : position = from ?? Chess.initial,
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
