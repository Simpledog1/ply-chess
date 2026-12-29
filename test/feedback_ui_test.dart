// The shared feedback board and the Habit Drill screen around it: badges,
// the demo, and the click / Esc / Space "back to my turn" that must never
// select or move a piece.
import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/move_explainer.dart';
import 'package:ply/training/refutation.dart';
import 'package:ply/training/training_controller.dart' show MoveFeedback;
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/board/feedback_board.dart';
import 'package:ply/ui/habit_drill_screen.dart';

import 'habit_drill_feedback_test.dart' show withPv;
import 'habit_drill_test.dart' show mv;

Position pos(String fen) => Chess.fromSetup(Setup.parseFen(fen));

/// Fool's mate as a demo: 1.f3 (you) e5 g4 Qh4#.
Demo fools() {
  final start = Chess.initial.play(mv('f2f3'));
  final line = [mv('e7e5'), mv('g2g4'), mv('d8h4')];
  return Demo(start, line, explainWrongMove(Chess.initial, mv('f2f3'), line));
}

Offset square(WidgetTester t, String name) {
  final r = t.getRect(find.byType(ChessBoard));
  final s = Square.fromName(name);
  final sq = r.width / 8;
  return Offset(r.left + (s.file + 0.5) * sq, r.top + (7 - s.rank + 0.5) * sq);
}

ChessBoard board(WidgetTester t) =>
    t.widget<ChessBoard>(find.byType(ChessBoard));

void main() {
  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('FeedbackBoard', () {
    /// A board that owns a demo and puts it away when told to.
    Future<List<String>> host(WidgetTester tester, {DemoPlayer? demo}) async {
      bigScreen(tester);
      final events = <String>[];
      DemoPlayer? d = demo;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, set) => Center(
              child: SizedBox.square(
                dimension: 640,
                child: FeedbackBoard(
                  position: Chess.initial,
                  orientation: Side.white,
                  demo: d,
                  onMove: (m) => events.add('move ${m.uci}'),
                  onDemoCancel: () {
                    events.add('cancel');
                    set(() => d = null);
                  },
                ),
              ),
            ),
          ),
        ),
      );
      return events;
    }

    testWidgets('a click on a playing demo rewinds and never touches a piece', (
      tester,
    ) async {
      final demo = DemoPlayer(fools())..play();
      addTearDown(demo.dispose);
      final events = await host(tester, demo: demo);
      await tester.pump(const Duration(milliseconds: 100));
      expect(demo.playing, isTrue);
      await tester.tapAt(square(tester, 'e2')); // a piece, over the demo
      await tester.pump();
      expect(events, ['cancel']);
      expect(demo.cancelled, isTrue);
      // The same click did not select e2: tapping e4 moves nothing.
      await tester.tapAt(square(tester, 'e4'));
      await tester.pump();
      expect(events, ['cancel']);
      // The board plays again afterwards.
      await tester.tapAt(square(tester, 'e2'));
      await tester.pump();
      await tester.tapAt(square(tester, 'e4'));
      await tester.pump();
      expect(events, ['cancel', 'move e2e4']);
    });

    testWidgets('a click while the demo holds its last frame also rewinds', (
      tester,
    ) async {
      final demo = DemoPlayer(fools())..play();
      addTearDown(demo.dispose);
      final events = await host(tester, demo: demo);
      await tester.pump(const Duration(seconds: 3));
      expect(demo.done, isTrue);
      // The decisive square (the mated king) is marked on the held frame.
      expect(board(tester).marks.map((m) => m.$1), contains(Square.e1));
      await tester.tapAt(square(tester, 'g1'));
      await tester.pump();
      expect(events, ['cancel']);
      await tester.tapAt(square(tester, 'g1'));
      await tester.pump();
      await tester.tapAt(square(tester, 'f3'));
      await tester.pump();
      expect(events, ['cancel', 'move g1f3']);
    });

    for (final key in [LogicalKeyboardKey.escape, LogicalKeyboardKey.space]) {
      testWidgets('${key.keyLabel.isEmpty ? 'Space' : key.keyLabel} cancels', (
        tester,
      ) async {
        final demo = DemoPlayer(fools())..play();
        addTearDown(demo.dispose);
        final events = await host(tester, demo: demo);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(events, ['cancel']);
        expect(demo.playing, isFalse);
      });
    }

    testWidgets('keys do nothing without a demo', (tester) async {
      final events = await host(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(events, isEmpty);
    });

    testWidgets('✗, ✓ and ⓘ badges, and the amber arrow of a habit retry', (
      tester,
    ) async {
      bigScreen(tester);
      Future<void> show(MoveFeedback f) => tester.pumpWidget(
        MaterialApp(
          home: SizedBox.square(
            dimension: 640,
            child: FeedbackBoard(
              position: Chess.initial,
              orientation: Side.white,
              feedback: f,
              feedbackId: 1,
              markMove: (Square.e2, Square.e4),
            ),
          ),
        ),
      );
      await show(MoveFeedback.wrong);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(board(tester).arrows, isEmpty);
      await show(MoveFeedback.correct);
      expect(find.byIcon(Icons.check), findsOneWidget);
      await show(MoveFeedback.retry);
      expect(find.byIcon(Icons.info), findsOneWidget);
      final arrow = board(tester).arrows.single;
      expect((arrow.from, arrow.to), (Square.e2, Square.e4));
      expect(
        arrow.color.toARGB32() & 0xFFFFFF,
        feedbackAmber.toARGB32() & 0xFFFFFF,
      );
      await tester.pump(const Duration(seconds: 1)); // settle the shake
    });
  });

  group('Habit Drill screen', () {
    Future<HabitDrill> open(
      WidgetTester tester, {
      bool demonstrate = true,
      MoveEvaluator? evaluate,
      int positions = 2,
    }) async {
      bigScreen(tester);
      final d = HabitDrill([
        for (var i = 0; i < positions; i++) withPv(),
      ], evaluate: evaluate);
      addTearDown(d.dispose);
      await tester.pumpWidget(
        MaterialApp(home: HabitDrillScreen(d, demonstrate: demonstrate)),
      );
      return d;
    }

    FeedbackBoard fb(WidgetTester t) =>
        t.widget<FeedbackBoard>(find.byType(FeedbackBoard));

    testWidgets('a wrong move is punished on the board by itself', (
      tester,
    ) async {
      final d = await open(tester);
      await d.play(mv('g2g3'));
      await tester.pump();
      expect(fb(tester).demo!.playing, isTrue);
      expect(
        find.textContaining('what you played in the game'),
        findsOneWidget,
      );
      expect(find.text('Replay refutation'), findsOneWidget);
      // The better move stays secret until the player gives up.
      expect(find.text('Show best move'), findsNothing);
      expect(find.textContaining('Best '), findsNothing);
      expect(find.text('Give up'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(fb(tester).demo!.done, isTrue);
      // Holding the last frame: nothing can be played from it.
      expect(board(tester).onMove, isNull);
      expect(find.byTooltip('Position 1: missed'), findsOneWidget);
    });

    testWidgets('clicking the board rewinds to the player\'s turn', (
      tester,
    ) async {
      final d = await open(tester);
      await d.play(mv('g2g3'));
      await tester.pump(const Duration(seconds: 3));
      await tester.tapAt(square(tester, 'e2'));
      await tester.pump();
      expect(d.state, DrillState.asking);
      expect(fb(tester).demo, isNull);
      expect(board(tester).onMove, isNotNull);
      expect(d.wrong, 1);
    });

    testWidgets('Esc and Space rewind; Try again does too', (tester) async {
      final d = await open(tester);
      await d.play(mv('g2g3'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(d.state, DrillState.asking);
      await d.play(mv('g2g3'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(d.state, DrillState.asking);
      await d.play(mv('g2g3'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(d.state, DrillState.asking);
      expect(fb(tester).demo, isNull);
    });

    testWidgets('with demonstrations off, Why? plays it on request', (
      tester,
    ) async {
      final d = await open(tester, demonstrate: false);
      await d.play(mv('g2g3'));
      await tester.pump();
      expect(fb(tester).demo, isNull);
      expect(find.text('Replay refutation'), findsNothing);
      await tester.tap(find.text('Why?'));
      await tester.pump();
      expect(fb(tester).demo!.playing, isTrue);
    });

    testWidgets('a right move is green and offers the follow-up', (
      tester,
    ) async {
      final d = await open(tester);
      await d.play(mv('b1d2'));
      await tester.pump();
      expect(find.text('Great move!'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsWidgets);
      expect(fb(tester).demo, isNull); // nothing plays by itself
      await tester.tap(find.text('See follow-up'));
      await tester.pump();
      expect(fb(tester).demo!.playing, isTrue);
      expect(fb(tester).demo!.demo.good, isTrue);
      await tester.pump(const Duration(seconds: 3));
      // A click ends a good demo without taking the answer back.
      await tester.tapAt(square(tester, 'e2'));
      await tester.pump();
      expect(d.state, DrillState.answered);
      expect(d.passed, isTrue);
      expect(find.text('Next'), findsOneWidget);
    });

    testWidgets('a fine move that repeats the habit shows an amber arrow', (
      tester,
    ) async {
      final d = await open(
        tester,
        evaluate: (fen, mover) async => (win: 52.0, pv: <String>['c8b7']),
      );
      await d.play(mv('d4e5'));
      await tester.pump();
      expect(d.state, DrillState.asking);
      expect(find.byIcon(Icons.info), findsWidgets);
      expect(board(tester).arrows.single.from, Square.d4);
      expect(board(tester).onMove, isNotNull); // the next try is right away
      expect(find.textContaining('habit'), findsWidgets);
    });

    testWidgets('the checking indicator does not move the layout', (
      tester,
    ) async {
      final slow = Future<MoveCheck?>.delayed(
        const Duration(seconds: 1),
        () => (win: 53.0, pv: <String>[]),
      );
      final d = await open(tester, evaluate: (fen, mover) => slow);
      final before = tester.getTopLeft(find.text('Your turn · White to move'));
      final below = tester.getTopLeft(find.text('Hint'));
      d.play(mv('a2a3'));
      await tester.pump();
      expect(find.text('Checking…'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Your turn · White to move')), before);
      expect(tester.getTopLeft(find.text('Hint')), below);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('the progress strip follows the drill', (tester) async {
      final d = await open(tester);
      expect(find.byTooltip('Position 1: now'), findsOneWidget);
      expect(find.byTooltip('Position 2: to come'), findsOneWidget);
      await d.play(mv('b1d2'));
      await tester.pump();
      expect(find.byTooltip('Position 1: right first time'), findsOneWidget);
      d.next();
      d.skip();
      await tester.pump();
      expect(find.byTooltip('Position 2: skipped'), findsOneWidget);
    });
  });
}
