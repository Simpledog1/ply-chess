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
