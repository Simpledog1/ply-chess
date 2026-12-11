// The board slides a piece to its new square instead of jumping.
import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/ui/board/chess_board.dart';

void main() {
  testWidgets('a moved piece slides, then rests on its square', (t) async {
    Future<void> show(Position p) => t.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox.square(
            dimension: 400,
            child: ChessBoard(position: p, orientation: Side.white),
          ),
        ),
      ),
    );
    Set<Offset> spots() => {
      for (final e in t.widgetList<PieceImage>(find.byType(PieceImage)))
        t.getTopLeft(find.byWidget(e)),
    };

    const start = Chess.initial;
    final after = start.play(Move.parse('e2e4')!);
    await show(start);
    final board = t.getTopLeft(find.byType(ChessBoard));
    final e4 = board + const Offset(4 * 50, 4 * 50);

    await show(after);
    await t.pump(const Duration(milliseconds: 60));
    expect(spots(), isNot(contains(e4))); // still on its way
    await t.pumpAndSettle();
    expect(spots(), contains(e4));
    expect(spots(), hasLength(32));
  });
}
