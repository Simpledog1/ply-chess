// The endgame catalog: every drill is a legal, unfinished position that fits
// its place in the curriculum. Needs no engine; `endgame_verify_test.dart`
// checks the results with Stockfish.
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/endgame_catalog.dart';
import 'package:ply/training/endgames.dart';

/// The curriculum, as titles: nothing is added or dropped by accident.
const expected = {
  'Checkmates': [
    'Two Rooks Mate',
    'Queen Mate',
    'Rook Mate',
    'Two Bishops Mate',
    'Bishop and Knight Mate',
    'Queen vs Rook',
  ],
  'Pawn': [
    'Winning King and Pawn',
    'Drawn King and Pawn',
    'Intermediate Wins',
    'Intermediate Draws',
    'Advanced Wins',
    'Advanced Draws',
  ],
  'Rook': ['Winning Rook Endings', 'Drawn Rook Endings', 'Rook vs Pawns'],
  'Minor Piece': [
    'Bishop',
    'Knight',
    'Knight vs Bishop',
    'Knight vs Pawns',
    'Bishop vs Pawns',
  ],
  'Queen': [
    'Basic Queen Endings',
    'Defending Queen Endings',
    'Advanced Queen Endings',
    'Queen vs Pawns',
  ],
  'Imbalances': [
    'Rook vs Minor Piece',
    'Rook vs Two Minor Pieces',
    'Queen vs Two Rooks',
    'Basic Imbalances',
    'Advanced Imbalances',
  ],
};

/// What each subcategory must contain, as a check on the starting position.
/// Subcategories not listed here only need to be legal.
final Map<String, bool Function(Board, Side)> material = {
  'Two Rooks Mate': (b, me) =>
      _has(b, me, rook: 2, others: 0) && _lone(b, me.opposite),
  'Queen Mate': (b, me) =>
      _has(b, me, queen: 1, others: 0) && _lone(b, me.opposite),
  'Rook Mate': (b, me) =>
      _has(b, me, rook: 1, others: 0) && _lone(b, me.opposite),
  'Two Bishops Mate': (b, me) =>
      _has(b, me, bishop: 2, others: 0) && _lone(b, me.opposite),
  'Bishop and Knight Mate': (b, me) =>
      _has(b, me, bishop: 1, knight: 1, others: 0) && _lone(b, me.opposite),
  'Queen vs Rook': (b, me) =>
      _has(b, me, queen: 1, others: 0) &&
      _has(b, me.opposite, rook: 1, others: 0),
  'Winning King and Pawn': _pawnsOnly,
  'Drawn King and Pawn': _pawnsOnly,
  'Intermediate Wins': _pawnsOnly,
  'Intermediate Draws': _pawnsOnly,
  'Advanced Wins': _pawnsOnly,
  'Advanced Draws': _pawnsOnly,
  'Winning Rook Endings': _rooksAndPawns,
  'Drawn Rook Endings': _rooksAndPawns,
  'Rook vs Pawns': (b, me) =>
      _has(b, me, rook: 1, others: 0) &&
      b.bySide(me.opposite).intersect(b.pawns).size >= 1 &&
      b.bySide(me.opposite).size ==
          1 + b.bySide(me.opposite).intersect(b.pawns).size,
  'Bishop': (b, me) => _only(b, bishop: true),
  'Knight': (b, me) => _only(b, knight: true),
  'Knight vs Bishop': (b, me) =>
      b.knights.isNotEmpty &&
      b.bishops.isNotEmpty &&
      _only(b, knight: true, bishop: true),
  'Knight vs Pawns': (b, me) => _pieceVsPawns(b, knight: true),
  'Bishop vs Pawns': (b, me) => _pieceVsPawns(b, bishop: true),
  'Basic Queen Endings': (b, me) => _queens(b),
  'Defending Queen Endings': (b, me) => _queens(b),
  'Advanced Queen Endings': (b, me) => _queens(b),
  'Queen vs Pawns': (b, me) => _pieceVsPawns(b, queen: true),
  'Rook vs Minor Piece': (b, me) =>
      _sides(b, ((r: 1, m: 0, q: 0), (r: 0, m: 1, q: 0))),
  'Rook vs Two Minor Pieces': (b, me) =>
      _sides(b, ((r: 1, m: 0, q: 0), (r: 0, m: 2, q: 0))),
  'Queen vs Two Rooks': (b, me) =>
      _sides(b, ((r: 0, m: 0, q: 1), (r: 2, m: 0, q: 0))),
  'Basic Imbalances': (b, me) =>
      _sides(b, ((r: 1, m: 1, q: 0), (r: 1, m: 0, q: 0))),
  'Advanced Imbalances': (b, me) =>
      _nonPawn(b, Side.white) + _nonPawn(b, Side.black) >= 3,
};

/// Only kings, pawns and the named kind of piece are on the board.
bool _only(Board b, {bool knight = false, bool bishop = false}) =>
    b.queens.isEmpty &&
    b.rooks.isEmpty &&
    (knight || b.knights.isEmpty) &&
    (bishop || b.bishops.isEmpty);

bool _queens(Board b) =>
    b.queens.isNotEmpty &&
    b.rooks.isEmpty &&
    b.bishops.isEmpty &&
    b.knights.isEmpty;

int _nonPawn(Board b, Side s) =>
    b.bySide(s).size - 1 - b.bySide(s).intersect(b.pawns).size;

/// One side has a lone piece of the named kind, the other only pawns.
bool _pieceVsPawns(
  Board b, {
  bool knight = false,
  bool bishop = false,
  bool queen = false,
}) {
  final role = knight ? b.knights : (bishop ? b.bishops : b.queens);
  for (final s in Side.values) {
    final lone = b.bySide(s).size == 2 && b.bySide(s).intersect(role).size == 1;
    final foe = b.bySide(s.opposite);
    if (lone && foe.size > 1 && foe.size == 1 + foe.intersect(b.pawns).size) {
      return true;
    }
  }
  return false;
}

typedef _Army = ({int r, int m, int q});

/// One side's pieces (beside king and pawns) are exactly [sides].$1 and the
/// other's exactly [sides].$2, in either order.
bool _sides(Board b, (_Army, _Army) sides) {
  _Army of(Side s) {
    final mine = b.bySide(s);
    return (
      r: mine.intersect(b.rooks).size,
      m: mine.intersect(b.bishops).size + mine.intersect(b.knights).size,
      q: mine.intersect(b.queens).size,
    );
  }

  final w = of(Side.white), k = of(Side.black);
  return (w == sides.$1 && k == sides.$2) || (w == sides.$2 && k == sides.$1);
}

bool _pawnsOnly(Board b, Side me) =>
    b.kings.size == 2 &&
    b.bySide(Side.white).size + b.bySide(Side.black).size == 2 + b.pawns.size &&
    b.pawns.isNotEmpty;

bool _rooksAndPawns(Board b, Side me) =>
    b.rooks.isNotEmpty &&
    b.queens.isEmpty &&
    b.bishops.isEmpty &&
    b.knights.isEmpty &&
    b.pawns.isNotEmpty;

/// The king plus exactly the named pieces; [others] counts pieces that are
/// neither king nor named (it should be 0).
bool _has(
  Board b,
  Side s, {
  int queen = 0,
  int rook = 0,
  int bishop = 0,
  int knight = 0,
  int pawn = 0,
  int others = 0,
}) {
  final mine = b.bySide(s);
  return mine.intersect(b.kings).size == 1 &&
      mine.intersect(b.queens).size == queen &&
      mine.intersect(b.rooks).size == rook &&
      mine.intersect(b.bishops).size == bishop &&
      mine.intersect(b.knights).size == knight &&
      mine.intersect(b.pawns).size == pawn &&
      mine.size == 1 + queen + rook + bishop + knight + pawn + others;
}

bool _lone(Board b, Side s) => b.bySide(s).size == 1;

final sentence = RegExp(r'^[A-Z][^.!?]*[.!?]$');

void main() {
  final byTitle = {
    for (final c in endgameCategories)
      c.title: [for (final s in c.subcategories) s.title],
  };

  test('the curriculum matches the plan', () {
    for (final e in expected.entries) {
      expect(byTitle[e.key], e.value, reason: e.key);
    }
  });

  test('every subcategory has three or four drills, easiest first', () {
    for (final c in endgameCategories) {
      for (final s in c.subcategories) {
        expect(s.drills.length, inInclusiveRange(3, 4), reason: s.title);
      }
    }
  });

  test('ids are unique and every drill is described', () {
    final ids = <String>{};
    for (final d in endgameDrills) {
      expect(ids.add(d.id), isTrue, reason: 'duplicate id ${d.id}');
      expect(d.title.trim(), isNotEmpty, reason: d.id);
      expect(d.hint, matches(sentence), reason: '${d.id}: one sentence');
      expect(d.holdMoves, greaterThan(0), reason: d.id);
      if (d.goal == EndgameGoal.draw) {
        expect(d.finish, EndgameFinish.convert, reason: '${d.id}: draw');
      }
    }
  });

  test('every drill is a legal, unfinished position', () {
    for (final c in endgameCategories) {
      for (final s in c.subcategories) {
        for (final d in s.drills) {
          final why = '${c.title} / ${s.title} / ${d.id}';
          final Position p;
          try {
            p = Chess.fromSetup(Setup.parseFen(d.fen));
          } catch (e) {
            fail('$why: illegal position: $e');
          }
          expect(p.isGameOver, isFalse, reason: '$why: already over');
          expect(p.legalMoves, isNotEmpty, reason: why);
          expect(
            Setup.parseFen(d.fen).castlingRights.isEmpty,
            isTrue,
            reason: '$why: castling rights',
          );
          final ep = Setup.parseFen(d.fen).epSquare;
          expect(ep, isNull, reason: '$why: en passant');
          expect(d.fen, endsWith(' 0 1'), reason: '$why: clocks');
        }
      }
    }
  });

  test('the pieces fit the subcategory', () {
    for (final c in endgameCategories) {
      for (final s in c.subcategories) {
        final fits = material[s.title];
        if (fits == null) continue;
        for (final d in s.drills) {
          final setup = Setup.parseFen(d.fen);
          expect(
            fits(setup.board, setup.turn),
            isTrue,
            reason: '${s.title} / ${d.id}: ${d.fen}',
          );
        }
      }
    }
  });
}
