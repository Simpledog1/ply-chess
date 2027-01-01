/// Repertoires from annotated PGN: every chapter as a tree of moves with the
/// author's comments, arrows and coloured squares.
library;

import 'package:dartchess/dartchess.dart';

import '../analysis/review.dart' show bookKey;
import '../chess/chess_game.dart' show standardUci;

/// A move in a chapter, with the position after it; the root has no move.
class RepertoireNode {
  RepertoireNode(
    this.position, {
    this.parent,
    this.san,
    this.uci,
    this.note = '',
    this.shapes = const [],
    this.mistake = false,
  }) : key = bookKey(position);

  final RepertoireNode? parent;
  final Position position;

  /// The position without its move counters: reached by another move order or
  /// in another chapter, it is the same thing to learn.
  final String key;
  final String? san, uci;

  /// What the author wrote about the move.
  final String note;

  /// Arrows and marked squares (`%cal`, `%csl`) for this position.
  final List<PgnCommentShape> shapes;

  /// The author marked the move `?` or `??`.
  final bool mistake;
  final children = <RepertoireNode>[];

  /// The replies to play or to face when training [side]: the player is never
  /// asked for a move marked as a mistake, but the opponent's stay, to
  /// practise refuting them.
  Iterable<RepertoireNode> movesFor(Side side) =>
      position.turn == side ? children.where((c) => !c.mistake) : children;

  /// From the first move of the chapter to this one.
  List<RepertoireNode> get path {
    final out = <RepertoireNode>[];
    for (RepertoireNode? n = this; n != null; n = n.parent) {
      out.add(n);
    }
    return out.reversed.toList();
  }
}

class RepertoireChapter {
  RepertoireChapter(this.name, this.root, {this.detected, this.study});
  final String name;
  final RepertoireNode root;

  /// The name of the study it belongs to, when the PGN says so.
  final String? study;

  /// The side the PGN is written for; null when it does not say.
  final Side? detected;

  /// Every position reachable when training [side], the chapter's order.
  Iterable<RepertoireNode> nodes(Side side) sync* {
    final stack = [root];
    while (stack.isNotEmpty) {
      final n = stack.removeLast();
      yield n;
      stack.addAll(n.movesFor(side).toList().reversed);
    }
  }
}

/// Line breaks inside comments confuse the splitting of games: an arrow tag
/// on a new line looks like the header of the next game.
String _joinComments(String pgn) {
  final out = StringBuffer();
  var inside = false;
  for (final line in pgn.replaceAll('\r\n', '\n').split('\n')) {
    // A header value may hold a brace.
    if (inside || !line.startsWith('[')) {
      for (final c in line.codeUnits) {
        if (c == 0x7b) inside = true;
        if (c == 0x7d) inside = false;
      }
    }
    out
      ..write(line)
      ..write(inside ? ' ' : '\n');
  }
  return out.toString();
}

(String, List<PgnCommentShape>) _comments(Iterable<String> raw) {
  final text = <String>[];
  final shapes = <PgnCommentShape>[];
  for (final c in raw) {
    final p = PgnComment.fromPgn(c);
    shapes.addAll(p.shapes);
    // Tags of other programs are not prose.
    final t = (p.text ?? '')
        .replaceAll(RegExp(r'\[%[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.isNotEmpty) text.add(t);
  }
  return (text.join(' '), shapes);
}

Side? _sideOf(Map<String, String> h) {
  switch (h['Orientation']?.toLowerCase()) {
    case 'white':
      return Side.white;
    case 'black':
      return Side.black;
  }
  // "Caro-Kann for Black", when the headers say no more.
  for (final name in [h['ChapterName'], h['Event'], h['StudyName']]) {
    final forSide = RegExp(
      r'\b(?:for|as|with)\s+(white|black)\b',
      caseSensitive: false,
    ).firstMatch(name ?? '');
    if (forSide != null) {
      return forSide[1]!.toLowerCase() == 'white' ? Side.white : Side.black;
    }
  }
  return null;
}

/// Reads every chapter of [pgn] with all its variations. A branch stops at
/// its first illegal move. [skipped] counts chapters with no moves, of
/// another variant, or with a broken starting position. Throws a
/// [FormatException] when nothing is left.
({List<RepertoireChapter> chapters, int skipped}) parseRepertoire(String pgn) {
  final out = <RepertoireChapter>[];
  var skipped = 0;
  final text = _joinComments(pgn.replaceFirst('\uFEFF', ''));
  for (final game in PgnGame.parseMultiGamePgn(text)) {
    final h = game.headers;
    final variant = h['Variant']?.toLowerCase();
    final Position start;
    try {
      if (variant != null &&
          !const ['standard', 'chess', 'from position'].contains(variant)) {
        throw const FormatException();
      }
      final fen = h['FEN'];
      start = fen == null
          ? Chess.initial
          : Chess.fromSetup(Setup.parseFen(fen));
    } on Object {
      skipped++;
      continue;
    }
    final (note, shapes) = _comments(game.comments);
    final root = RepertoireNode(start, note: note, shapes: shapes);
    final work = [(game.moves, root)];
    while (work.isNotEmpty) {
      final (from, to) = work.removeLast();
      for (final child in from.children) {
        final d = child.data;
        final move = to.position.parseSan(d.san);
        if (move == null) continue;
        final (after, san) = to.position.makeSan(move);
        final uci = standardUci(to.position, move);
        final (note, shapes) = _comments([
          ...?d.startingComments,
          ...?d.comments,
        ]);
        final node = RepertoireNode(
          after,
          parent: to,
          san: san,
          uci: uci,
          note: note,
          shapes: shapes,
          mistake: d.nags?.any((n) => n == 2 || n == 4) ?? false,
        );
        to.children.add(node);
        work.add((child, node));
      }
    }
    if (root.children.isEmpty) {
      skipped++;
      continue;
    }
    String? named(String k) {
      final v = h[k]?.trim();
      return v == null || v.isEmpty || v == '?' ? null : v;
    }

    final players = named('White') != null && named('Black') != null
        ? '${named('White')} – ${named('Black')}'
        : null;
    out.add(
      RepertoireChapter(
        named('ChapterName') ??
            named('Event') ??
            players ??
            'Chapter ${out.length + 1}',
        root,
        detected: _sideOf(h),
        study: named('StudyName'),
      ),
    );
  }
  if (out.isEmpty) {
    throw const FormatException('No chess moves found in this PGN.');
  }
  return (chapters: out, skipped: skipped);
}
