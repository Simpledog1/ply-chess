import 'package:dartchess/dartchess.dart';

/// Groups the player can switch off separately.
enum SoundCategory {
  moves('Moves', 'Moves, captures, castling and promotion'),
  alerts('Check and game end', 'Check, checkmate and draws'),
  puzzles('Puzzle feedback', 'Right, wrong, hint, solved and cycle complete');

  const SoundCategory(this.label, this.description);
  final String label;
  final String description;
}

/// Every sound kiv makes, named by what happened.
enum Sfx {
  move(SoundCategory.moves),
  capture(SoundCategory.moves),
  castle(SoundCategory.moves),
  promote(SoundCategory.moves),
  check(SoundCategory.alerts),
  mate(SoundCategory.alerts),
  draw(SoundCategory.alerts),
  correct(SoundCategory.puzzles),
  wrong(SoundCategory.puzzles),
  hint(SoundCategory.puzzles),
  solved(SoundCategory.puzzles),

  /// The last puzzle of a Woodpecker cycle.
  cycle(SoundCategory.puzzles);

  const Sfx(this.category);
  final SoundCategory category;
}

enum SoundTheme {
  board('Board', 'A real piece set down on a board'),
  piano('Piano', 'Soft keys of an upright piano'),
  marble('Marble', 'Polished marble set down on marble'),
  stone('Stone', 'Go stones on a wooden board'),
  clockwork('Clockwork', 'Typewriter keys, clock and spring');

  const SoundTheme(this.label, this.description);
  final String label;
  final String description;

  /// The theme saved as [name], under its present or an earlier name. The
  /// synthesized themes became recorded ones after 1.10, and Marble took the
  /// place of Strings.
  static SoundTheme? named(Object? name) => switch (name) {
    'electronic' => stone,
    'retro' || 'strings' => marble,
    'futuristic' => clockwork,
    _ => values.where((t) => t.name == name).firstOrNull,
  };
}

/// The sound of playing [move] in [before]: the most important thing that
/// happened (mate, draw, check, promotion, castling, capture, move).
Sfx moveSound(Position before, Move move) {
  final after = before.play(move);
  if (after.isCheckmate) return Sfx.mate;
  if (after.isStalemate || after.isInsufficientMaterial) return Sfx.draw;
  if (after.isCheck) return Sfx.check;
  return pieceSound(before, move);
}

/// Only what the hand did (move, capture, castle, promote), whatever it led
/// to. Plays under puzzle feedback, which gives the verdict itself.
Sfx pieceSound(Position before, Move move) {
  if (move is! NormalMove) return Sfx.move;
  if (move.promotion != null) return Sfx.promote;
  final piece = before.board.pieceAt(move.from);
  final target = before.board.pieceAt(move.to);
  // Castling arrives as king-two-squares or king-takes-own-rook.
  if (piece?.role == Role.king &&
      ((move.from.file - move.to.file).abs() > 1 ||
          target?.color == before.turn)) {
    return Sfx.castle;
  }
  final enPassant = piece?.role == Role.pawn && move.from.file != move.to.file;
  return target != null || enPassant ? Sfx.capture : Sfx.move;
}
