// The opening trainer: theory moves pass, leaving it is noticed and listed.
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/training/opening_drill.dart';

NormalMove mv(String u) => Move.parse(u)! as NormalMove;

void main() {
  final book = OpeningBook.parse([
    'eco\tname\tpgn\n'
        'C50\tItalian Game\t1. e4 e5 2. Nf3 Nc6 3. Bc4\n',
  ]);
  final games = [
    ChessGame.fromPgn('1. e4 e5 2. Qh5 Nc6'),
    ChessGame.fromPgn('1. e4 e5 2. Qh5 Nf6'),
    ChessGame.fromPgn('1. e4 e5 2. Nf3 Nc6'),
  ];

  test('the move that leaves theory is counted', () {
    final r = Repertoire(games, Side.white, book);
    expect(r.count, 3);
    expect(r.leaks.single.san, 'Qh5');
    expect(r.leaks.single.count, 2);
    final black = Repertoire(games, Side.black, book);
    expect(black.leaks, isEmpty); // White always left first
  });

  test('a theory move goes on, another one is refused', () {
    final r = Repertoire(games, Side.white, book);
    final d = OpeningDrill(r, random: Random(1));
    expect(d.play(mv('d2d4')), isFalse);
    expect(d.message, contains('e4'));
    expect(d.play(mv('e2e4')), isTrue);
    expect(d.position.turn, Side.white); // the opponent answered
    expect(d.play(mv('g1f3')), isTrue);
    expect(d.message, contains('usually play Qh5'));
    expect(d.play(mv('f1c4')), isTrue);
    expect(d.finished, isNotNull);
    expect(d.openingName, 'C50 Italian Game');
  });
}
