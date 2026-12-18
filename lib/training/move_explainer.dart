import 'package:dartchess/dartchess.dart';

import '../analysis/habits.dart' show HabitId;
import '../chess/chess_game.dart' show materialEdge;

/// What a move (or the line after it) does, in words a beginner can read.
enum ExplKind {
  mate,
  fork,
  checkWins,
  pieceLost,
  tradeLoss,
  escape,
  habit,
  generic,
  win,
}

/// One plain sentence about a position, with the squares that carry it and
/// how many plies of the line are worth playing on the board.
class Explanation {
  const Explanation(
    this.text,
    this.kind, {
    this.decisive,
    this.involved = const [],
    this.plies = 1,
  });

  final String text;
  final ExplKind kind;

  /// The square the sentence is about (the captured piece, the mated king).
  final Square? decisive;

  /// Every square worth marking when the line ends (forked pieces).
  final List<Square> involved;

  /// Odd number of plies of the line that show the point.
  final int plies;

  List<Square> get marks => [?decisive, ...involved];
}

const _habitText = {
  HabitId.impulse: 'Rushed a critical turn — take a moment to check threats.',
  HabitId.timeTrouble:
      'Played fast under time pressure — find a safe move first.',
  HabitId.domino: 'Followed an earlier mistake with another — reset and check what changed.',
  HabitId.reflexiveTrade:
      'Trades away a strong piece when keeping pressure was better.',
  HabitId.shieldPush: 'Weakens your king\'s pawn shelter.',
  HabitId.delayedKing: 'Leaves your king in the centre when it needs shelter.',
  HabitId.passiveKing:
      'Leaves your king passive instead of bringing it into the endgame.',
  HabitId.missedSimplify:
      'Keeps things complicated when a simple trade was winning.',
  HabitId.missedPunish: 'Lets the opponent\'s mistake go unpunished.',
  HabitId.ignoredThreat: 'Ignores what the opponent is threatening.',
  HabitId.pieceBlindSpot: 'Overlooks a piece that can capture or give check.',
  HabitId.outOfBook: 'Leaves the known opening ideas too early.',
  HabitId.colourGap: 'Plays this colour less sharply — slow down and check.',
};

const _generic = 'Misses a better move — look for threats before you commit.';

int _value(Role r) => switch (r) {
  Role.pawn => 1,
  Role.knight || Role.bishop => 3,
  Role.rook => 5,
  Role.queen => 9,
  Role.king => 0,
};

String _role(Role r) => r.name[0].toUpperCase() + r.name.substring(1);
String _side(Side s) => s == Side.white ? 'White' : 'Black';

/// Parses UCI [ucis] from [start], stopping at the first move that is not
/// legal (engine lines can run past a game end or be cut short).
List<Move> parseLine(Position start, Iterable<String> ucis, {int max = 10}) {
  final out = <Move>[];
  var p = start;
  for (final u in ucis.take(max)) {
    final m = Move.parse(u);
    if (m == null || !p.isLegal(m) || p.isGameOver) break;
    out.add(m);
    p = p.play(m);
  }
  return out;
}

class _Step {
  _Step(this.before, this.move) : after = before.play(move);
  final Position before, after;
  final Move move;

  Side get mover => before.turn;

  /// The piece this move captured, and the square it stood on.
  (Role, Square)? get captured {
    final m = move;
    if (m is! NormalMove) return null;
    final target = before.board.pieceAt(m.to);
    if (target != null && target.color != mover) return (target.role, m.to);
    final piece = before.board.pieceAt(m.from);
    if (piece?.role == Role.pawn &&
        m.from.file != m.to.file &&
        target == null) {
      return (Role.pawn, Square.fromCoords(m.to.file, m.from.rank));
    }
    return null;
  }
}

List<_Step> _walk(Position start, List<Move> moves) {
  final out = <_Step>[];
  var p = start;
  for (final m in moves) {
    final s = _Step(p, m);
    out.add(s);
    p = s.after;
  }
  return out;
}

/// The material [user] lost over [steps] (negative when they gained), where
/// the last step is the opponent's.
/// shortcut: a final capture counts as answered when any recapture exists
/// (no full exchange search); fine for a 3-ply line, upgrade if it misleads.
int _lost(Position start, List<_Step> steps, Side user) {
  if (steps.isEmpty) return 0;
  final end = steps.last.after;
  var lost =
      materialEdge(start.board, user).points -
      materialEdge(end.board, user).points;
  final last = steps.last;
  final cap = last.captured;
  if (cap != null && last.mover != user) {
    final to = (last.move as NormalMove).to;
    if (end.legalMoves.values.any((d) => d.has(to))) {
      lost -= _value(end.board.pieceAt(to)?.role ?? Role.pawn);
    }
  }
  return lost;
}

/// Plies used for the material count: three, or one for a short line (an
/// odd count ends on the side that moved first).
int _window(int len) => len >= 3 ? 3 : 1;

/// Explains why the user's [played] move in [before] is wrong. [pv] is the
/// opponent's best line after it (may be empty: then only the habit and a
/// general sentence are possible). [escapeTarget] is the square of the piece
/// a tactic's solution attacks, for puzzles where nothing is lost.
Explanation explainWrongMove(
  Position before,
  Move played,
  List<Move> pv, {
  HabitId? habit,
  Square? escapeTarget,
}) {
  final user = before.turn;
  final start = before.play(played);
  final all = _walk(start, pv);

  // 1. Mate within three of the opponent's moves.
  for (var i = 0; i < all.length && i < 5; i += 2) {
    if (all[i].after.isCheckmate) {
      final n = i ~/ 2 + 1;
      return Explanation(
        n == 1 ? 'Allows checkmate in 1.' : 'Allows checkmate in $n.',
        ExplKind.mate,
        decisive: all[i].after.board.kingOf(user),
        plies: i + 1,
      );
    }
  }

  final n = _window(all.length);
  final w = all.take(n).toList();
  final lost = all.isEmpty ? 0 : _lost(start, w, user);
  final opp = _side(user.opposite);

  if (w.length == 3 && lost >= 2) {
    // 2. A fork: one move hits two things and the next one wins a piece.
    final m0 = w[0].move as NormalMove;
    final p0 = w[0].after.board.pieceAt(m0.to);
    final grab = w[2].captured;
    if (p0 != null && grab != null && _value(grab.$1) >= 3) {
      final targets = attacks(p0, m0.to, w[0].after.board.occupied).squares
          .where((s) {
            final t = w[0].after.board.pieceAt(s);
            return t != null && t.color == user && _value(t.role) >= 3;
          })
          .toList();
      final hits = targets.length + (w[0].after.isCheck ? 1 : 0);
      if (hits >= 2 &&
          targets.any((s) => w[0].after.board.pieceAt(s)!.role == grab.$1)) {
        return Explanation(
          'Walks into a fork winning your ${_role(grab.$1)}.',
          ExplKind.fork,
          decisive: grab.$2,
          involved: [m0.to, ...targets],
          plies: 3,
        );
      }
      // 3. A check that wins a piece.
      if (w[0].after.isCheck) {
        return Explanation(
          'Allows a check that wins your ${_role(grab.$1)}.',
          ExplKind.checkWins,
          decisive: grab.$2,
          plies: 3,
        );
      }
    }
  }

  if (lost >= 3) {
    // 4. A piece is lost; say so, and whether it simply hung.
    final taken = [
      for (final s in w)
        if (s.mover != user && s.captured != null) s.captured!,
    ]..sort((a, b) => _value(b.$1).compareTo(_value(a.$1)));
    if (taken.isNotEmpty) {
      final (role, sq) = taken.first;
      final first = w.first.captured;
      final hung =
          first != null && start.board.attacksTo(first.$2, user).isEmpty;
      return Explanation(
        hung
            ? 'Leaves your ${_role(role)} undefended — $opp captures it.'
            : 'Loses your ${_role(role)}.',
        ExplKind.pieceLost,
        decisive: sq,
        plies: hung ? 1 : w.length,
      );
    }
  }

  if (lost >= 1) {
    // 5. Smaller losses.
    final cap = w.firstOrNull?.captured;
    return Explanation(
      lost == 1 && cap?.$1 == Role.pawn
          ? 'Loses a pawn.'
          : 'Loses material after the trades.',
      ExplKind.tradeLoss,
      decisive: cap?.$2,
      plies: w.length,
    );
  }

  // 6. Nothing lost: the opponent's piece gets away.
  if (escapeTarget != null && pv.isNotEmpty) {
    final m = pv.first;
    if (m is NormalMove && m.from == escapeTarget) {
      final role = start.board.pieceAt(m.from)?.role;
      if (role != null) {
        return Explanation(
          'Lets $opp\'s ${role.name} escape.',
          ExplKind.escape,
          decisive: m.to,
          plies: 1,
        );
      }
    }
  }

  // 7. The habit, in plain words; then a general sentence.
  final h = habit == null ? null : _habitText[habit];
  return Explanation(
    h ?? _generic,
    h == null ? ExplKind.generic : ExplKind.habit,
    plies: all.isEmpty ? 1 : _window(all.length),
  );
}

/// Explains what the good move [best] (the first of [line]) achieves.
Explanation explainBest(Position before, List<Move> line) {
  final user = before.turn;
  final all = _walk(before, line);
  if (all.isEmpty) {
    return const Explanation('The strongest move here.', ExplKind.generic);
  }
  for (var i = 0; i < all.length && i < 5; i += 2) {
    if (all[i].after.isCheckmate) {
      final n = i ~/ 2 + 1;
      return Explanation(
        n == 1 ? 'Delivers checkmate.' : 'Forces checkmate in $n.',
        ExplKind.mate,
        decisive: all[i].after.board.kingOf(user.opposite),
        plies: i + 1,
      );
    }
  }
  final n = _window(all.length);
  final w = all.take(n).toList();
  // The line starts with the user's move, so what they "lost" is negative.
  final won = -_lost(before, w, user);
  final taken = [
    for (final s in w)
      if (s.mover == user && s.captured != null) s.captured!,
  ]..sort((a, b) => _value(b.$1).compareTo(_value(a.$1)));
  if (won >= 3 && taken.isNotEmpty) {
    return Explanation(
      'Wins ${_side(user.opposite)}\'s ${taken.first.$1.name}.',
      ExplKind.win,
      decisive: taken.first.$2,
      plies: w.length,
    );
  }
  if (won >= 1) {
    return Explanation('Wins material.', ExplKind.win, plies: w.length);
  }
  if (all.first.after.isCheck) {
    return Explanation(
      'Keeps the initiative with check.',
      ExplKind.win,
      plies: w.length,
    );
  }
  return Explanation(
    'The strongest move here.',
    ExplKind.generic,
    plies: w.length,
  );
}
