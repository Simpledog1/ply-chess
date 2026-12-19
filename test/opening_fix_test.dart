// Fixing a weak opening move: the line to repeat, the engine's advice, and the
// card that shows both.
import 'dart:io';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/habit_drill.dart' show MoveEvaluator;
import 'package:ply/training/opening_drill.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/opening_fix_screen.dart';

import 'habit_drill_test.dart' show mv;

final book = OpeningBook.parse([
  'eco\tname\tpgn\nC50\tItalian Game\t1. e4 e5 2. Nf3 Nc6 3. Bc4\n'
      'C40\tKing Knight\t1. e4 e5 2. Nf3\n',
]);

BookExit leak(String moves, Side side) =>
    Repertoire([ChessGame.fromPgn('$moves *')], side, book).leaks.single;

/// 3. a3 is the move that leaves theory.
BookExit white() => leak('1. e4 e5 2. Nf3 Nc6 3. a3', Side.white);

/// The engine wants 3. Bb5; the position after the player's move is worth
/// [after] to the player.
MoveEvaluator engine({double before = 56, double after = 40}) =>
    (fen, mover) async => fen == white().before.fen
    ? (win: before, pv: ['f1b5', 'a7a6'])
    : (win: after, pv: ['g8f6', 'd2d3']);

void main() {
  group('OpeningFix', () {
    test('replays the line and wants the better move where it went wrong', () {
      final fix = OpeningFix(white(), mv('f1b5'));
      expect(fix.play(mv('e2e4')), isTrue);
      expect(fix.line, ['e4', 'e5']);
      expect(fix.play(mv('g1f3')), isTrue);
      expect(fix.play(mv('a2a3')), isFalse); // the weak move itself
      expect(fix.clean, isFalse);
      expect(fix.done, isFalse);
      expect(fix.play(mv('f1b5')), isTrue);
      expect(fix.done, isTrue);
      expect(fix.line.last, 'Bb5');

      fix.restart();
      expect((fix.clean, fix.done, fix.line.length), (true, false, 0));
    });

    test('as black the opponent moves first', () {
      final fix = OpeningFix(
        leak('1. e4 e5 2. Nf3 a6', Side.black),
        mv('b8c6'),
      );
      expect(fix.line, ['e4']);
      expect(fix.play(mv('e7e5')), isTrue);
      expect(fix.line, ['e4', 'e5', 'Nf3']);
      expect(fix.play(mv('b8c6')), isTrue);
      expect((fix.done, fix.clean), (true, true));
    });
  });

  test('the advice compares the move played with the engine\'s', () async {
    final a = (await assessExit(white(), engine()))!;
    expect((a.bestSan, a.bestWin, a.playedWin, a.cost), ('Bb5', 56, 40, 16));
    expect(a.agrees, isFalse);
    expect(await assessExit(white(), (fen, mover) async => null), isNull);
  });

  test('clean runs are remembered', () async {
    final dir = Directory.systemTemp.createTempSync('ply_fix');
    addTearDown(() => dir.deleteSync(recursive: true));
    await Settings(dir).update((s) => s.openingRuns[white().key] = 2);
    final again = Settings(dir);
    await again.load();
    expect(again.openingRuns[white().key], 2);
  });

  group('fix card', () {
    Future<List<int>> open(
      WidgetTester tester,
      MoveEvaluator evaluate, {
      int runs = 0,
    }) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: OpeningFixScreen(
            exit: white(),
            opening: 'King Knight',
            evaluate: evaluate,
            runs: runs,
            onRuns: saved.add,
          ),
        ),
      );
      await tester.pump();
      return saved;
    }

    void move(WidgetTester tester, String uci) => tester
        .widget<ChessBoard>(find.byType(ChessBoard))
        .onMove!(mv(uci));

    testWidgets('shows both moves and counts a clean run', (tester) async {
      final saved = await open(tester, engine(), runs: 1);
      expect(find.text('a3'), findsOneWidget);
      expect(find.text('Bb5'), findsOneWidget);
      expect(find.textContaining('a3 costs you 16 points'), findsOneWidget);
      expect(find.text('Learned: 1 of 3 clean runs'), findsOneWidget);
      await tester.tap(find.text('Practise until learned'));
      await tester.pump();
      for (final m in ['e2e4', 'g1f3', 'f1b5']) {
        move(tester, m);
        await tester.pump();
      }
      expect(saved, [2]);
      expect(find.text('Learned: 2 of 3 clean runs'), findsOneWidget);
      expect(find.text('Again'), findsOneWidget);
    });

    testWidgets('a run with a slip does not count', (tester) async {
      final saved = await open(tester, engine());
      await tester.tap(find.text('Practise until learned'));
      await tester.pump();
      move(tester, 'd2d4');
      await tester.pump();
      expect(find.textContaining('Not that one'), findsOneWidget);
      for (final m in ['e2e4', 'g1f3', 'f1b5']) {
        move(tester, m);
        await tester.pump();
      }
      expect(saved, isEmpty);
      expect(find.textContaining('does not count'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1)); // the shake
    });

    testWidgets('a small difference is called playable', (tester) async {
      await open(tester, engine(before: 56, after: 53));
      expect(find.textContaining('a3 is playable'), findsOneWidget);
    });

    testWidgets('without the engine it says so and offers no practice', (
      tester,
    ) async {
      await open(tester, (fen, mover) async => null);
      expect(find.textContaining('engine is busy'), findsOneWidget);
      expect(find.text('Practise until learned'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}
