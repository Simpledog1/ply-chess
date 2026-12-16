import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart' hide File;

/// The drills that teach the board and its names.
enum Drill {
  find('Find the square', 'Click the square that is named.'),
  name('Name the square', 'Say which square is lit up.'),
  colour('Light or dark', 'Say whether the named square is light or dark.'),
  move('Read the move', 'Play the move written in chess notation.');

  const Drill(this.label, this.hint);
  final String label;
  final String hint;
}

/// a1 is a dark square.
bool isLightSquare(Square s) => (s.file + s.rank).isOdd;

/// A position and one of its legal moves, for reading notation.
typedef MoveQuestion = (Position position, NormalMove move, String san);

/// A random position reached by legal moves, and a move to find in it.
MoveQuestion randomMoveQuestion(Random random) {
  while (true) {
    Position p = Chess.initial;
    final plies = 4 + random.nextInt(30);
    for (var i = 0; i < plies && !p.isGameOver; i++) {
      final moves = _legal(p);
      p = p.play(moves[random.nextInt(moves.length)]);
    }
    if (p.isGameOver) continue;
    final moves = _legal(p);
    final m = moves[random.nextInt(moves.length)];
    return (p, m, p.makeSan(m).$2);
  }
}

List<NormalMove> _legal(Position p) => [
  for (final e in p.legalMoves.entries)
    for (final to in e.value.squares)
      NormalMove(
        from: e.key,
        to: to,
        // Under-promotions add nothing to reading practice.
        promotion:
            p.board.roleAt(e.key) == Role.pawn &&
                (to.rank == Rank.first || to.rank == Rank.eighth)
            ? Role.queen
            : null,
      ),
];

/// Best round per drill and the squares most often missed, kept on this PC.
class CoordinateStats {
  CoordinateStats(Directory dir)
    : _file = File('${dir.path}/board_drills.json') {
    if (!_file.existsSync()) return;
    try {
      final j = jsonDecode(_file.readAsStringSync()) as Map<String, dynamic>;
      best.addAll((j['best'] as Map).cast<String, int>());
      missed.addAll((j['missed'] as Map).cast<String, int>());
    } catch (_) {
      // Only practice scores: start over if the file is damaged.
    }
  }

  final File _file;
  final best = <String, int>{};
  final missed = <String, int>{};

  void miss(Square s) => missed[s.name] = (missed[s.name] ?? 0) + 1;

  /// Records a finished round; true when it is a new best.
  bool finish(Drill d, int score) {
    final record = score > (best[d.name] ?? 0);
    if (record) best[d.name] = score;
    try {
      _file.writeAsStringSync(jsonEncode({'best': best, 'missed': missed}));
    } on FileSystemException catch (_) {
      // Scores are a nicety; the drill carries on.
    }
    return record;
  }

  /// The squares to look at again, most missed first.
  List<String> get weakest =>
      (missed.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(6)
          .map((e) => e.key)
          .toList();
}
