import 'dart:ui' show Color;

import 'package:dartchess/dartchess.dart' show Square;

/// An arrow the user drew on the board, or a circle when [from] and [to] are
/// the same square.
class BoardShape {
  const BoardShape(this.from, this.to, this.color);
  final Square from;
  final Square to;
  final Color color;

  bool get circle => from == to;
}

extension ShapeDrawing on List<BoardShape> {
  /// Draws [s], or takes it off again when the same one is already there.
  void toggle(BoardShape s) {
    final i = indexWhere((x) => x.from == s.from && x.to == s.to);
    final same = i >= 0 && removeAt(i).color == s.color;
    if (!same) add(s);
  }
}
