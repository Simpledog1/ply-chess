import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../chess/chess_game.dart';
import 'insights.dart' show Evidence, minGamesForInsights, openingName;
import 'lessons.dart' show hangingCapture;
import 'openings.dart';
import 'review.dart';
import 'stats.dart';

/// Subtle habits kiv can measure from engine output, board geometry and the
/// PGN clock. Each one compares moves that show the habit (the trigger) with
/// comparable moves that do not, using one definition of a "hit" for both.
enum HabitId {
  impulse(
    'Rushing critical moves',
    'Errors on critical positions (the engine\'s best move is at least '
        '10 points better than its second choice) played within 5 seconds.',
    needsClocks: true,
    minExposed: 10,
    minComparison: 3,
  ),
  timeTrouble(
    'Time-trouble errors',
    'Mistakes and blunders with under 60 seconds (or 15% of the starting '
        'time) left.',
    needsClocks: true,
    minExposed: 20,
  ),
  domino(
    'Second mistakes',
    'A mistake or blunder within your next three moves after losing 10 '
        'points or more.',
  ),
  reflexiveTrade(
    'Releasing tension early',
    'Starting an equal trade in a balanced quiet position and losing at '
        'least 5 points when the engine preferred a non-capturing move.',
  ),
  shieldPush(
    'Pushing pawns in front of your king',
    'Quiet pawn moves in front of a castled king that lost at least 5 '
        'points.',
  ),
  delayedKing(
    'King left in the centre',
    'Mistakes after move 10 with the king still on the d, e or f file, '
        'answered by a check or a move on a central file.',
    minExposed: 15,
  ),
  passiveKing(
    'Passive king in endgames',
    'Queenless endgames where the engine wanted a king move and you moved '
        'another piece, losing at least 5 points.',
  ),
  missedSimplify(
    'Not simplifying when ahead',
    'With 75% winning chances or more, the engine\'s best move was an equal '
        'trade, you played something else and lost at least 8 points.',
    minExposed: 8,
  ),
  missedPunish(
    'Not punishing blunders',
    'The move right after an opponent error of 12 points or more, played '
        'with a loss of 10 points or more.',
    minExposed: 8,
  ),
  ignoredThreat(
    'Ignoring threats',
    'The opponent was threatening a hanging piece, your move did not '
        'address it and the engine\'s reply won it.',
    minExposed: 8,
  ),
  pieceBlindSpot(
    'Piece blind spot',
    'Which enemy piece makes the capture or check that punishes your '
        'serious errors, compared with how often that piece does so '
        'otherwise.',
    minExposed: 8,
    multi: true,
  ),
  outOfBook(
    'First moves out of theory',
    'Moves that lost 12 points or more among your first three after '
        'leaving the opening book, per colour and opening.',
    minExposed: 9,
    multi: true,
  ),
  colourGap(
    'White and Black gap',
    'Your mistake and blunder rate with one colour against the other.',
    minExposed: 100,
    minComparison: 100,
    multi: true,
  );

  const HabitId(
    this.label,
    this.description, {
    this.needsClocks = false,
    this.minExposed = 10,
    this.minComparison = 20,
    this.multi = false,
  });

  final String label;
  final String description;

  /// Only measured in games whose PGN has clock times.
  final bool needsClocks;

  /// Moves that must show the trigger before anything is claimed, and
  /// comparison moves needed to judge it against.
  final int minExposed;
  final int minComparison;

  /// One habit with several buckets (a piece, an opening, a colour).
  final bool multi;

  /// Hits needed, and games they must come from.
  static const minHits = 3;
  static const minGames = 3;
  static const ratio = 1.4;
}

/// One move looked at by a habit detector. A [trigger] move is one that shows
/// the habit's situation; the others are comparison moves. [hit] says whether
/// the bad outcome happened. [key] names the bucket of a trigger move and
/// [pool] the comparison pool its rate is judged against.
class Obs {
  const Obs(this.ply, this.trigger, this.hit, {this.key = '', this.pool = ''});
  final int ply;
  final bool trigger;
  final bool hit;
  final String key;
  final String pool;
}

typedef GameHabits = Map<HabitId, List<Obs>>;

class _Tc {
  _Tc(this.base, this.inc);
  final int base, inc;

  /// `600`, `180+2`, `600+5`. Daily (`1/86400`), `-` and others are null.
  static _Tc? parse(String? tc) {
    final m = tc == null ? null : RegExp(r'^(\d+)(?:\+(\d+))?$').firstMatch(tc);
    return m == null ? null : _Tc(int.parse(m[1]!), int.parse(m[2] ?? '0'));
  }

  /// Same bucket rule as [SavedGame.speed]: under 3 minutes estimated.
  bool get bullet => base + 40 * inc < 180;
}

const _value = {
  Role.pawn: 1,
  Role.knight: 3,
  Role.bishop: 3,
  Role.rook: 5,
  Role.queen: 9,
};

/// The mover takes a piece of equal value that the opponent can retake.
bool equalTrade(Position pos, Move move) {
  if (move is! NormalMove || !pos.isLegal(move)) return false;
  final mover = pos.board.pieceAt(move.from);
  final target = pos.board.pieceAt(move.to);
  if (mover == null || target == null || target.color == mover.color) {
    return false;
  }
  final v = _value[mover.role];
  if (v == null || v != _value[target.role]) return false;
  return pos.play(move).legalMoves.values.any((s) => s.has(move.to));
}

/// The opponent's side to move on the same board, or null when that is not a
/// valid position (never throws; callers also skip positions in check).
Position? nullMove(Position pos) {
  if (pos.isCheck) return null;
  try {
    return Chess.fromSetup(
      Setup(
        board: pos.board,
        turn: pos.turn.opposite,
        castlingRights: pos.castles.castlingRights,
        halfmoves: 0,
        fullmoves: pos.fullmoves,
      ),
    );
  } on Object {
    return null;
  }
}

/// Squares of [side]'s pieces (not pawns or the king) that the opponent
/// could win right now: undefended, or attacked by a cheaper piece.
Set<String> threatenedPieces(Position pos, Side side) {
  final flipped = nullMove(pos);
  if (flipped == null) return const {};
  final out = <String>{};
  for (final e in flipped.legalMoves.entries) {
    final attacker = flipped.board.pieceAt(e.key);
    if (attacker == null) continue;
    for (final to in e.value.squares) {
      final target = flipped.board.pieceAt(to);
      if (target == null ||
          target.color != side ||
          target.role == Role.pawn ||
          target.role == Role.king) {
        continue;
      }
      final defended = flipped.kingAttackers(to, side).isNotEmpty;
      final cheaper =
          (_value[attacker.role] ?? 100) < (_value[target.role] ?? 0);
      if (!defended || cheaper) out.add(to.name);
    }
  }
  return out;
}

/// Whether [move] pushes a pawn in front of [me]'s castled king (f/g/h after
/// short castling, a/b/c after long). Null when the king is not castled, so
/// the move is outside this habit's situation.
bool? shieldPushOf(Position pos, Side me, Move move) {
  final king = pos.board.kingOf(me);
  if (king == null || move is! NormalMove) return null;
  final back = me == Side.white ? '1' : '8';
  final file = king.name[0];
  if (king.name[1] != back) return null;
  final short = file == 'g' || file == 'h';
  final long = file == 'a' || file == 'b' || file == 'c';
  if (!short && !long) return null;
  return pos.board.pieceAt(move.from)?.role == Role.pawn &&
      pos.board.pieceAt(move.to) == null &&
      move.from.file == move.to.file &&
      (short ? 'fgh' : 'abc').contains(move.from.name[0]);
}

/// Whether [move] is the move this habit warns about, given the engine's
/// [bestUci]. Habits that are not about one kind of move never "repeat".
bool repeatsHabit(
  HabitId h,
  Position pos,
  Side me,
  Move move,
  String? bestUci,
) {
  final best = bestUci == null ? null : Move.parse(bestUci);
  final king = pos.board.kingOf(me);
  switch (h) {
    case HabitId.reflexiveTrade:
      return equalTrade(pos, move);
    case HabitId.shieldPush:
      return shieldPushOf(pos, me, move) ?? false;
    case HabitId.passiveKing:
      return king != null &&
          best is NormalMove &&
          best.from == king &&
          move is NormalMove &&
          move.from != king;
    case HabitId.missedSimplify:
      return best != null && equalTrade(pos, best) && !equalTrade(pos, move);
    default:
      return false;
  }
}

/// Seconds the mover of ply [i] spent on it, from the PGN clocks; null for
/// the first move of each side, without clocks, or in games with no usable
/// time control (bullet and daily are left out like in the detectors).
double? secondsSpent(ChessGame game, int i) {
  final tc = _Tc.parse(game.headers['TimeControl']);
  if (tc == null || tc.bullet || i < 2 || game.clocks.length != game.length) {
    return null;
  }
  final before = game.clocks[i - 2], after = game.clocks[i];
  if (before == null || after == null) return null;
  return math.max(0.0, (before - after).inMilliseconds / 1000 + tc.inc);
}

bool _isRecapture(ChessGame game, int i, NormalMove m) {
  if (i == 0) return false;
  final prev = game.plies[i - 1].uci;
  final to = prev.substring(2, 4);
  return to == m.to.name &&
      game.positionAt(i - 1).board.pieceAt(Square.fromName(to)) != null;
}

/// Detects every habit in one reviewed game from [me]'s point of view.
/// [reviews] covers both sides (opponent moves feed "punish" and the like).
GameHabits detectHabits({
  required ChessGame game,
  required GameReview data,
  required List<MoveReview?> reviews,
  required Side me,
  OpeningBook? book,
}) {
  final out = <HabitId, List<Obs>>{for (final h in HabitId.values) h: []};
  void add(
    HabitId h,
    int ply,
    bool trigger,
    bool hit, {
    String key = '',
    String pool = '',
  }) => out[h]!.add(Obs(ply, trigger, hit, key: key, pool: pool));

  final tc = _Tc.parse(game.headers['TimeControl']);
  final clocked = tc != null && !tc.bullet && game.clocks.length == game.length;
  double? seconds(Duration? d) => d == null ? null : d.inMilliseconds / 1000;

  // Own serious errors, for "second mistakes".
  final errPlies = [
    for (final r in reviews)
      if (r != null && r.mover == me && !r.cls.isRoutine && r.loss >= 10) r.ply,
  ];
  final colour = me.name[0].toUpperCase() + me.name.substring(1);
  final other = me == Side.white ? 'Black' : 'White';
  final back = me == Side.white ? '1' : '8';

  // First ply after which the game is out of the opening book.
  var exit = -1;
  if (book != null && game.startsFromStandard) {
    for (var i = 0; i < game.length; i++) {
      if (!book.contains(game.plies[i].after)) {
        exit = i;
        break;
      }
    }
  }
  final family = exit < 0
      ? null
      : (openingName(game, book: book)?.split(':').first.trim() ??
            'Unnamed opening');
  var nonBook = 0;

  for (var i = 0; i < game.length; i++) {
    final r = reviews[i];
    final a = data.positions[i];
    final b = data.positions[i + 1];
    if (r == null || a == null || b == null || r.mover != me) continue;
    if (r.cls == MoveClass.forced) continue;
    final pos = game.positionAt(i);
    final ply = game.plies[i];
    final move = Move.parse(ply.uci);
    final loss = r.loss;
    final wb = r.winBefore;
    final decision = !r.cls.isRoutine;
    // The engine's reply to the move played, when it is a usable move.
    final first = b.pv.isEmpty ? null : Move.parse(b.pv.first);
    final NormalMove? rm = first is NormalMove && ply.after.isLegal(first)
        ? first
        : null;

    // Outside the book: the first three own moves, then the rest to move 20.
    if (exit >= 0 && i >= exit) {
      nonBook++;
      // A move back into the book is never a mistake.
      final wrong = loss >= openingMistakeLoss && !book!.contains(ply.after);
      if (nonBook <= 3) {
        add(
          HabitId.outOfBook,
          i,
          true,
          wrong,
          key: '$colour|$family',
          pool: colour,
        );
      } else if (pos.fullmoves <= 20) {
        add(HabitId.outOfBook, i, false, wrong, pool: colour);
      }
    }
    if (!decision) continue;

    // White vs Black.
    add(HabitId.colourGap, i, true, loss >= 10, key: colour, pool: other);
    add(HabitId.colourGap, i, false, loss >= 10, pool: colour);

    // Clock habits.
    if (clocked && i >= 2) {
      final before = seconds(game.clocks[i - 2]);
      final after = seconds(game.clocks[i]);
      if (before != null && after != null) {
        final spent = math.max(0.0, before + tc.inc - after);
        final recapture = move is NormalMove && _isRecapture(game, i, move);
        final gap = r.secondWin == null ? null : wb - r.secondWin!;
        if (gap != null && gap >= 10 && !recapture) {
          final fast = spent <= 5 && spent <= 0.03 * before;
          add(HabitId.impulse, i, fast, loss >= 5);
        }
        if (wb >= 10 && wb <= 90) {
          final low = before < math.min(60, 0.15 * tc.base);
          add(HabitId.timeTrouble, i, low, loss >= 10);
        }
      }
    }

    // Second mistakes: one of the next three own moves after a serious error.
    if (wb >= 15) {
      final after = errPlies.any((e) => i > e && i - e <= 6 && (i - e).isEven);
      add(HabitId.domino, i, after, loss >= 10);
    }

    // Quiet-position habits.
    final king = pos.board.kingOf(me);
    final quiet = r.phase == Phase.middlegame && wb >= 25 && wb <= 75;
    if (quiet && !pos.isCheck && move != null) {
      final trade =
          equalTrade(pos, move) &&
          !(move is NormalMove && _isRecapture(game, i, move));
      add(HabitId.reflexiveTrade, i, trade, loss >= 5 && !r.bestIsForcing);
    }
    if (quiet && !r.bestIsForcing && move != null) {
      final push = shieldPushOf(pos, me, move);
      if (push != null) add(HabitId.shieldPush, i, push, loss >= 5);
    }
    if (pos.fullmoves >= 11 &&
        r.phase != Phase.endgame &&
        wb >= 10 &&
        wb <= 90 &&
        king != null) {
      final file = king.name[0];
      final centre = king.name[1] == back && 'def'.contains(file);
      final castled = king.name[1] == back && 'abcgh'.contains(file);
      if (centre || castled) {
        final refuted =
            loss >= 10 &&
            rm != null &&
            (ply.after.play(rm).isCheck || 'def'.contains(rm.to.name[0]));
        add(HabitId.delayedKing, i, centre, refuted);
      }
    }

    // Endgames: the king should join in.
    if (r.phase == Phase.endgame &&
        pos.board.queens.isEmpty &&
        a.bestMove != null &&
        king != null) {
      final bestKing = a.bestMove!.substring(0, 2) == king.name;
      final moved = ply.uci.substring(0, 2) == king.name;
      add(HabitId.passiveKing, i, bestKing, loss >= 5 && (!bestKing || !moved));
    }

    // Ahead: trade down when the engine says so.
    if (wb >= 75) {
      final best = a.bestMove == null ? null : Move.parse(a.bestMove!);
      final bestTrade = best != null && equalTrade(pos, best);
      final tradedToo = move != null && equalTrade(pos, move);
      add(
        HabitId.missedSimplify,
        i,
        bestTrade,
        loss >= 8 && !(bestTrade && tradedToo),
      );
    }

    // Opponent gifts.
    if (i > 0) {
      final prev = reviews[i - 1];
      final gift =
          prev != null &&
          prev.mover != me &&
          !prev.cls.isRoutine &&
          prev.loss >= 12;
      if (gift) {
        add(HabitId.missedPunish, i, true, loss >= 10);
      } else if (wb >= 60) {
        add(HabitId.missedPunish, i, false, loss >= 10);
      }
    }

    // Threats and the piece that punishes errors.
    final threats = threatenedPieces(pos, me);
    if (threats.isNotEmpty) {
      final hit =
          loss >= 10 &&
          rm != null &&
          threats.contains(rm.to.name) &&
          ply.after.board.pieceAt(rm.to)?.color == me;
      add(HabitId.ignoredThreat, i, true, hit);
    } else if (!pos.isCheck) {
      final hit = loss >= 10 && hangingCapture(ply.after, rm, me) != null;
      add(HabitId.ignoredThreat, i, false, hit);
    }
    if (rm != null &&
        isForcing(ply.after, rm.uci) &&
        (loss >= 10 || loss < 5)) {
      final role = ply.after.board.pieceAt(rm.from)?.role;
      if (role != null) {
        for (final x in const [
          Role.pawn,
          Role.knight,
          Role.bishop,
          Role.rook,
          Role.queen,
        ]) {
          add(
            HabitId.pieceBlindSpot,
            i,
            loss >= 10,
            role == x,
            key: x.name,
            pool: x.name,
          );
        }
      }
    }
  }
  return out;
}

/// A habit (or one bucket of it) summed over every reviewed game.
class HabitStat {
  HabitStat({
    required this.habit,
    this.key = '',
    this.exposed = 0,
    this.hits = 0,
    this.games = 0,
    this.exposedGames = 0,
    this.compN = 0,
    this.compHits = 0,
    this.compGames = 0,
    this.events = const [],
  });

  final HabitId habit;

  /// Bucket (piece, colour|opening, colour); empty for single habits.
  final String key;
  final int exposed, hits, games, exposedGames;
  final int compN, compHits, compGames;

  /// The hits as (game id, ply), newest games last.
  final List<(String, int)> events;

  double get rate => exposed == 0 ? 0 : hits / exposed;
  double get compRate => compN == 0 ? 0 : compHits / compN;

  Evidence evidence(int reviewedGames) {
    if (reviewedGames < minGamesForInsights ||
        exposed < habit.minExposed ||
        compN < habit.minComparison) {
      return Evidence.insufficient;
    }
    if (habit == HabitId.colourGap && (exposedGames < 8 || compGames < 8)) {
      return Evidence.insufficient;
    }
    if (hits == 0) return Evidence.none;
    if (hits >= HabitId.minHits &&
        games >= HabitId.minGames &&
        clearlyHigher(hits, exposed, compHits, compN, ratio: HabitId.ratio)) {
      return Evidence.recurring;
    }
    return Evidence.normal;
  }
}

class _Acc {
  int n = 0, hits = 0;
  final games = <String>{}, hitGames = <String>{};
  final events = <(String, int)>[];
  String pool = '';
}

/// Sums the per-game observations. [games] is (game id, observations) in
/// game order.
List<HabitStat> aggregateHabits(Iterable<(String, GameHabits)> games) {
  final stats = <HabitStat>[];
  for (final h in HabitId.values) {
    final trig = <String, _Acc>{};
    final pools = <String, _Acc>{};
    for (final (id, obs) in games) {
      for (final o in obs[h] ?? const <Obs>[]) {
        if (o.trigger) {
          final a = trig.putIfAbsent(o.key, _Acc.new)..pool = o.pool;
          a.n++;
          a.games.add(id);
          if (o.hit) {
            a.hits++;
            a.hitGames.add(id);
            a.events.add((id, o.ply));
          }
        } else {
          final p = pools.putIfAbsent(o.pool, _Acc.new);
          p.n++;
          p.games.add(id);
          if (o.hit) p.hits++;
        }
      }
    }
    if (trig.isEmpty && !h.multi) trig[''] = _Acc();
    for (final e in trig.entries) {
      final a = e.value;
      final p = pools[a.pool] ?? _Acc();
      stats.add(
        HabitStat(
          habit: h,
          key: e.key,
          exposed: a.n,
          hits: a.hits,
          games: a.hitGames.length,
          exposedGames: a.games.length,
          compN: p.n,
          compHits: p.hits,
          compGames: p.games.length,
          events: a.events,
        ),
      );
    }
  }
  return stats;
}
