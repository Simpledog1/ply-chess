import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../analysis/openings.dart';
import '../analysis/review.dart' show GameReview, bookKey;
import '../chess/chess_game.dart';
import 'habit_drill.dart' show MoveCheck, MoveEvaluator;
import 'opening_judge.dart';

/// A mistake the player makes in an opening: a move outside the book that
/// loses [openingMistakeLoss] points or more, and how often they played it.
class OpeningMistake {
  OpeningMistake(
    this.game,
    this.ply, {
    required this.eco,
    required this.opening,
    required this.best,
    required this.loss,
    required this.replyPv,
  });

  /// One of the games it happened in, and the index of the move there.
  final ChessGame game;
  final int ply;

  /// The opening as far as it was known when the move was played.
  final String? eco;
  final String opening;

  /// What the review found in [before]: the winning chances and the line.
  final MoveCheck best;

  /// The points it cost (the most, when it was played more than once).
  double loss;

  /// The opponent's best answer from the review (UCI).
  final List<String> replyPv;
  int count = 0;

  Position get before => game.positionAt(ply);
  Side get side => before.turn;
  String get san => game.plies[ply].san;
  Move get played => Move.parse(game.plies[ply].uci)!;

  /// The position and the move: what progress is saved under.
  String get key => '${bookKey(before)} ${game.plies[ply].uci}';

  /// "Italian Game" for "Italian Game: Two Knights Defense".
  String get family => opening.split(':').first.trim();
}

/// The mistakes in one opening with one colour.
class OpeningMistakes {
  OpeningMistakes(this.name, this.side, this.items);
  final String name;
  final Side side;

  /// The most frequent first.
  final List<OpeningMistake> items;

  int get count => items.fold(0, (n, m) => n + m.count);

  /// ECO codes of the lines, e.g. "C50, C55".
  String get eco =>
      ({for (final m in items) ?m.eco}.toList()..sort()).join(', ');
}

const _unnamed = 'Unnamed opening';

/// The opening mistakes [side] made in the reviewed [games], by opening; the
/// ones that keep coming back first. Games without a review say nothing.
List<OpeningMistakes> findOpeningMistakes(
  Iterable<(ChessGame, GameReview?)> games,
  Side side,
  OpeningBook book,
) {
  final found = <String, OpeningMistake>{};
  for (final (g, review) in games) {
    if (review == null || !g.startsFromStandard || !review.matches(g)) continue;
    (String, String)? name;
    for (var i = 0; i < math.min(g.length, Repertoire.depth); i++) {
      final before = g.positionAt(i);
      final after = g.plies[i].after;
      if (book.contains(after)) {
        name = book.nameOf(after) ?? name;
        continue;
      }
      if (before.turn != side) continue;
      final a = review.positions[i], b = review.positions[i + 1];
      final best = a?.bestMove;
      if (a == null || b == null || best == null) continue;
      if (best == g.plies[i].uci) continue;
      final win = a.eval.winPercentFor(side);
      final loss = win - b.eval.winPercentFor(side);
      if (loss < openingMistakeLoss) continue;
      final m = OpeningMistake(
        g,
        i,
        eco: name?.$1,
        opening: name?.$2 ?? _unnamed,
        best: (win: win, pv: a.pv.isEmpty ? [best] : a.pv),
        loss: loss,
        replyPv: b.pv,
      );
      final kept = found.putIfAbsent(m.key, () => m);
      kept.count++;
      kept.loss = math.max(kept.loss, loss);
    }
  }
  final groups = <String, List<OpeningMistake>>{};
  for (final m in found.values) {
    (groups[m.family] ??= []).add(m);
  }
  int worse(OpeningMistake a, OpeningMistake b) =>
      a.count != b.count ? b.count - a.count : b.loss.compareTo(a.loss);
  return [
    for (final e in groups.entries)
      OpeningMistakes(e.key, side, e.value..sort(worse)),
  ]..sort(
    (a, b) => a.count != b.count
        ? b.count - a.count
        : worse(a.items.first, b.items.first),
  );
}

/// The opening moves of the player's own games with one colour.
class Repertoire {
  Repertoire(Iterable<ChessGame> games, this.side, this.book) {
    for (final g in games) {
      if (!g.startsFromStandard) continue;
      count++;
      for (var i = 0; i < math.min(g.length, depth); i++) {
        final before = g.positionAt(i);
        final at = _moves.putIfAbsent(bookKey(before), () => {});
        at[g.plies[i].uci] = (at[g.plies[i].uci] ?? 0) + 1;
      }
    }
  }

  /// Plies of each game that are looked at (ten moves each side).
  static const depth = 20;

  final Side side;
  final OpeningBook book;
  int count = 0;
  final _moves = <String, Map<String, int>>{};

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
/// did, and the player finds sound moves of their own.
class OpeningDrill {
  OpeningDrill(this.repertoire, {this.evaluate, math.Random? random})
    : position = Chess.initial,
      _random = random ?? math.Random() {
    _opponent();
  }

  final Repertoire repertoire;

  /// Judges moves outside the book; without it only book moves pass.
  final MoveEvaluator? evaluate;
  final math.Random _random;
  Position position;
  Move? lastMove;
  String? message;

  /// Why the line is over; null while it goes on.
  String? finished;

  /// The last move, when it was a mistake: what to show for "why".
  (Position, NormalMove, OpeningJudgement)? mistake;
  bool checking = false;

  String? get openingName {
    final n = repertoire.book.nameOf(position);
    return n == null ? null : '${n.$1} ${n.$2}';
  }

  /// The player's move. Book moves and sound ones go on; null when the move
  /// was not taken at all.
  Future<OpeningVerdict?> play(NormalMove move) async {
    if (finished != null ||
        checking ||
        position.turn != repertoire.side ||
        !position.isLegal(move)) {
      return null;
    }
    final before = position;
    final usual = repertoire.usualMove(before);
    mistake = null;
    checking = true;
    final j = await judgeOpeningMove(
      before: before,
      move: move,
      book: repertoire.book,
      evaluate: evaluate,
    );
    checking = false;
    switch (j.verdict) {
      case OpeningVerdict.mistake:
        mistake = (before, move, j);
        message =
            '${j.san} loses ${j.loss.round()} points of winning chances. '
            'Try another move.';
        return j.verdict;
      case OpeningVerdict.playable:
        message =
            '${j.san} is playable, but there is something better. Try again.';
        return j.verdict;
      case OpeningVerdict.unknown:
        message =
            '${j.san} is not in the book, and the engine is busy, so it '
            'cannot be judged now. Try a book move.';
        return j.verdict;
      case OpeningVerdict.book:
        message = usual != null && usual != j.san
            ? '${j.san} is theory. In your games you usually play $usual.'
            : '${j.san} is theory.';
      case OpeningVerdict.best || OpeningVerdict.sound:
        message = j.passText;
    }
    position = before.play(move);
    lastMove = move;
    _opponent();
    return j.verdict;
  }

  /// Names the book moves here, when the player asks for them.
  void showMoves() {
    final moves = repertoire.bookMoves(position).take(4).join(', ');
    if (moves.isNotEmpty) message = 'Book moves here: $moves.';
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

/// Repeating the line up to a mistake until the player finds a better move
/// there. The moves before it play by themselves, so the move order sinks in.
/// A run is clean when no try was a mistake; a playable move costs nothing.
class OpeningFix {
  OpeningFix(this.mistake, {required this.book, this.evaluate}) {
    restart();
  }

  static const runsToLearn = 3;

  final OpeningMistake mistake;
  final OpeningBook? book;
  final MoveEvaluator? evaluate;

  late Position position;
  Move? lastMove;
  bool clean = true;
  bool done = false;
  bool checking = false;

  /// The player asked for the answer.
  bool gaveUp = false;

  /// The moves played in this run, in SAN.
  final line = <String>[];

  /// The last try; [again] when it was the move from the game.
  OpeningJudgement? answer;
  NormalMove? tried;
  bool again = false;

  int _run = 0;

  /// The line has reached the move that went wrong.
  bool get ready => line.length >= mistake.ply;

  Move get best => Move.parse(mistake.best.pv.first)!;
  String get bestSan => mistake.before.makeSan(best).$2;

  void restart() {
    _run++;
    position = Chess.initial;
    lastMove = null;
    clean = true;
    done = checking = gaveUp = again = false;
    answer = null;
    tried = null;
    line.clear();
  }

  /// Plays the next move of the game's line; false once it is the player's
  /// turn to choose.
  bool step() {
    if (ready) return false;
    _apply(Move.parse(mistake.game.plies[line.length].uci)!);
    return !ready;
  }

  /// The player's move where the game went wrong; null when it was not taken.
  Future<OpeningVerdict?> play(NormalMove move) async {
    if (done || checking || !ready || !position.isLegal(move)) return null;
    final run = _run;
    tried = move;
    // Compared by the result: castling has two spellings.
    again = position.play(move).fen == position.play(mistake.played).fen;
    if (again) {
      clean = false;
      answer = OpeningJudgement(
        OpeningVerdict.mistake,
        mistake.san,
        loss: mistake.loss,
        replyPv: mistake.replyPv,
      );
      return OpeningVerdict.mistake;
    }
    checking = true;
    final j = await judgeOpeningMove(
      before: position,
      move: move,
      book: book,
      evaluate: evaluate,
      best: mistake.best,
    );
    if (run != _run) return null; // started over meanwhile
    checking = false;
    answer = j;
    if (j.verdict == OpeningVerdict.mistake) clean = false;
    if (j.verdict.passes) {
      done = true;
      _apply(move);
    }
    return j.verdict;
  }

  /// Shows the engine's move; the run does not count.
  void giveUp() {
    if (done || !ready) return;
    _run++;
    checking = clean = again = false;
    gaveUp = done = true;
    answer = null;
    tried = null;
    _apply(best);
  }

  void _apply(Move move) {
    line.add(position.makeSan(move).$2);
    position = position.play(move);
    lastMove = move;
  }
}
