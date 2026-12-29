// Fixing an opening mistake: the line plays by itself, sound moves pass, and
// the best move stays hidden until the player finds one or gives up.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/opening_drill.dart';
import 'package:ply/training/opening_judge.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/opening_fix_screen.dart';

import 'opening_drill_test.dart' show book, evals, mv, review;

/// 3. Ng5 loses about two pawns; the engine wanted 3. Bb5.
OpeningMistake mistake() {
  final g = ChessGame.fromPgn('1. e4 e5 2. Nf3 Nc6 3. Ng5 Qxg5 *');
  return findOpeningMistakes(
    [
      (g, review(g, [40, 40, 40, 40, 40, -200], best: 'f1b5')),
    ],
    Side.white,
    book,
  ).single.items.single;
}

final engine = evals(mistake().before, {
  'f1b5': 40,
  'd2d4': 20,
  'd2d3': -40,
  'f3e5': -300,
}, 'f1b5');

void main() {
  group('OpeningFix', () {
    OpeningFix ready() {
      final fix = OpeningFix(mistake(), book: book, evaluate: engine);
      while (fix.step()) {}
      return fix;
    }

    test('the moves before the mistake play by themselves', () {
      final fix = OpeningFix(mistake(), book: book);
      expect(fix.ready, isFalse);
      expect(fix.step(), isTrue);
      while (fix.step()) {}
      expect(fix.line, ['e4', 'e5', 'Nf3', 'Nc6']);
      expect(fix.ready, isTrue);
      expect(fix.position.fen, mistake().before.fen);
    });

    test('book and sound moves pass', () async {
      expect(await ready().play(mv('f1c4')), OpeningVerdict.book);
      final fix = ready();
      expect(await fix.play(mv('d2d4')), OpeningVerdict.sound);
      expect((fix.done, fix.clean), (true, true));
      fix.restart();
      expect((fix.clean, fix.done, fix.line.length), (true, false, 0));
    });

    test('a playable move costs nothing, a mistake does', () async {
      final fix = ready();
      expect(await fix.play(mv('d2d3')), OpeningVerdict.playable);
      expect((fix.done, fix.clean), (false, true));
      expect(await fix.play(mv('f3e5')), OpeningVerdict.mistake);
      expect((fix.done, fix.clean), (false, false));
    });

    test(
      'the game move is known without the engine; giving up is not clean',
      () async {
        final fix = OpeningFix(mistake(), book: book);
        while (fix.step()) {}
        expect(await fix.play(mv('f3g5')), OpeningVerdict.mistake);
        expect(fix.again, isTrue);
        fix.giveUp();
        expect((fix.done, fix.clean, fix.line.last), (true, false, 'Bb5'));
      },
    );
  });

  test('clean runs are remembered', () async {
    final dir = Directory.systemTemp.createTempSync('ply_fix');
    addTearDown(() => dir.deleteSync(recursive: true));
    await Settings(dir).update((s) => s.openingRuns[mistake().key] = 2);
    final again = Settings(dir);
    await again.load();
    expect(again.openingRuns[mistake().key], 2);
  });

  group('the screen', () {
    Future<List<int>> open(WidgetTester tester, {int runs = 0}) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: OpeningFixScreen(
            mistake: mistake(),
            book: book,
            evaluate: engine,
            runs: runs,
            onRuns: saved.add,
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      return saved;
    }

    Future<void> move(WidgetTester tester, String uci) async {
      tester.widget<ChessBoard>(find.byType(ChessBoard)).onMove!(mv(uci));
      await tester.pumpAndSettle();
    }

    testWidgets('a clean run counts and names the engine\'s choice', (
      tester,
    ) async {
      final saved = await open(tester, runs: 1);
      expect(find.textContaining('You played 3. Ng5'), findsOneWidget);
      expect(find.textContaining('Bb5'), findsNothing);
      await move(tester, 'd2d4');
      expect(find.textContaining('top choice was Bb5'), findsOneWidget);
      expect(saved, [2]);
      expect(find.text('Learned: 2 of 3 clean runs'), findsOneWidget);
    });

    testWidgets('after a mistake the best move stays hidden', (tester) async {
      final saved = await open(tester);
      await move(tester, 'f3g5');
      expect(
        find.textContaining('what you played in the game'),
        findsOneWidget,
      );
      ChessBoard board() => tester.widget(find.byType(ChessBoard));
      expect(board().arrows, isEmpty);
      expect(find.textContaining('Bb5'), findsNothing);
      await tester.tap(find.text('Give up'));
      await tester.pumpAndSettle();
      expect(find.text('The best move was Bb5.'), findsOneWidget);
      expect(saved, isEmpty);
    });

    testWidgets('a playable try keeps the run clean', (tester) async {
      final saved = await open(tester);
      await move(tester, 'd2d3');
      expect(find.textContaining('d3 is playable'), findsOneWidget);
      await move(tester, 'f1b5');
      expect(find.text('Bb5 is the best move.'), findsOneWidget);
      expect(saved, [1]);
    });
  });
}
