/// Annotated PGN games read as studies: the main line with its comments.
library;

import 'package:dartchess/dartchess.dart';

/// A position of a study and what the author wrote about it.
class StudyStep {
  const StudyStep(this.position, this.comment, {this.san, this.uci});
  final Position position;
  final String comment;
  final String? san;
  final String? uci;
}

class Study {
  const Study(this.title, this.steps);
  final String title;

  /// The start position (with the introduction), then one step per move.
  final List<StudyStep> steps;
}

/// Engine and clock tags such as `[%eval 0.3]` are not prose.
String _text(List<String>? comments) => (comments ?? const [])
    .join(' ')
    .replaceAll(RegExp(r'\[%[^\]]*\]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Reads every game of [pgn] that can be replayed. Side variations are not
/// shown; a game stops at its first illegal move. Throws [FormatException]
/// when nothing is readable.
List<Study> parseStudies(String pgn) {
  final out = <Study>[];
  for (final game in PgnGame.parseMultiGamePgn(pgn)) {
    Position position;
    try {
      position = PgnGame.startingPosition(game.headers);
    } catch (_) {
      continue;
    }
    final steps = [StudyStep(position, _text(game.comments))];
    for (final node in game.moves.mainline()) {
      final move = position.parseSan(node.san);
      if (move == null) break;
      final (after, san) = position.makeSan(move);
      position = after;
      steps.add(
        StudyStep(
          position,
          [
            _text(node.startingComments),
            _text(node.comments),
          ].where((t) => t.isNotEmpty).join(' '),
          san: san,
          uci: move.uci,
        ),
      );
    }
    if (steps.length == 1 && steps.first.comment.isEmpty) continue;
    String? header(String k) {
      final v = game.headers[k];
      return v == null || v == '?' || v.isEmpty ? null : v;
    }

    final players = header('White') != null && header('Black') != null
        ? '${header('White')} vs ${header('Black')}'
        : null;
    out.add(
      Study(header('Event') ?? players ?? 'Study ${out.length + 1}', steps),
    );
  }
  if (out.isEmpty) {
    throw const FormatException('No readable game in this file');
  }
  return out;
}
