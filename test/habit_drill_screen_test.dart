import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/remediation.dart' show HabitPosition;
import 'package:ply/ui/habit_drill_screen.dart';
import 'package:ply/ui/board/chess_board.dart';

import 'habit_drill_test.dart' show item, mv;

void main() {
  Future<void> show(
    WidgetTester tester,
    HabitDrill d, {
    void Function(HabitPosition)? onAnalyse,
  }) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: HabitDrillScreen(d, onAnalyse: onAnalyse)),
    );
  }

  bool boardOn(WidgetTester t) =>
      t.widget<ChessBoard>(find.byType(ChessBoard)).onMove != null;

  testWidgets('Think first locks the board, with a way to skip the wait', (
    tester,
  ) async {
    final d = HabitDrill([item(habit: HabitId.impulse)]);
    addTearDown(d.dispose);
    await show(tester, d);
    expect(find.text('Think first'), findsOneWidget);
    expect(find.textContaining('In the game you took 3 s'), findsOneWidget);
    expect(boardOn(tester), isFalse);
    await tester.tap(find.text('Skip wait'));
    await tester.pump();
    expect(find.text('Think first'), findsNothing);
    expect(boardOn(tester), isTrue);
  });

  testWidgets('the countdown unlocks the board after five seconds', (
    tester,
  ) async {
    final d = HabitDrill([item(habit: HabitId.impulse)]);
    addTearDown(d.dispose);
    await show(tester, d);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('2 s'), findsOneWidget);
    expect(boardOn(tester), isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(boardOn(tester), isTrue);
  });

  testWidgets('a quiet check shows Checking… and Reset clears it', (
    tester,
  ) async {
    final gate = Completer<MoveCheck?>();
    final d = HabitDrill([item()], evaluate: (_, _) => gate.future);
    addTearDown(d.dispose);
    await show(tester, d);
    expect(find.text('Think first'), findsNothing); // not a rushed habit
    unawaited(d.play(mv('a2a3')));
    await tester.pump();
    expect(find.text('Checking…'), findsOneWidget);
    expect(boardOn(tester), isFalse);
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('Checking…'), findsNothing);
    expect(boardOn(tester), isTrue);
    gate.complete((win: 53.0, pv: <String>[]));
    await tester.pump();
    expect(find.text('Next position'), findsNothing);
  });

  testWidgets('an answer shows the comparison and the way on', (tester) async {
    final d = HabitDrill([item(), item()]);
    addTearDown(d.dispose);
    await show(tester, d);
    await d.play(mv('g2g3'));
    await tester.pump();
    expect(find.text('That was your move in the game.'), findsOneWidget);
    // Plain English first; giving up opens the numbers behind "Details".
    await tester.tap(find.text('Give up'));
    await tester.pumpAndSettle();
    expect(find.textContaining('move from your game'), findsNothing);
    await tester.tap(find.text('Details'));
    await tester.pump();
    expect(find.text(d.item.comparison), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.textContaining('Position 2 of 2'), findsOneWidget);
    expect(find.text('Your turn · White to move'), findsOneWidget);
    await d.play(mv('b1d2'));
    await tester.pump();
    await tester.tap(find.text('Finish'));
    await tester.pump();
    expect(
      find.textContaining('1 right first time · 1 missed'),
      findsOneWidget,
    );
  });

  testWidgets('a wrong move keeps the answer hidden until it is asked for', (
    tester,
  ) async {
    final d = HabitDrill([item(), item()]);
    addTearDown(d.dispose);
    await show(tester, d, onAnalyse: (_) {});
    await d.play(mv('g2g3'));
    await tester.pumpAndSettle();

    // Nothing gives the best move away.
    expect(find.textContaining('Best '), findsNothing);
    expect(find.text('Show best move'), findsNothing);
    expect(find.text('Details'), findsNothing);
    expect(find.text('Analyse position'), findsNothing);
    expect(find.text('Next'), findsNothing);
    // The ways on: keep trying, or ask for help.
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Hint'), findsOneWidget);
    expect(find.text('Give up'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    // Try until it is right.
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(boardOn(tester), isTrue);
    await d.play(mv('a2a3'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Best '), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    await d.play(mv('b1d2'));
    await tester.pumpAndSettle();
    expect(d.passed, isTrue);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Analyse position'), findsOneWidget);
    expect(d.wrong, 1, reason: 'one position missed, however many tries');
  });

  testWidgets('a hint or giving up can be asked for after a wrong move', (
    tester,
  ) async {
    final d = HabitDrill([item(), item()]);
    addTearDown(d.dispose);
    await show(tester, d);
    await d.play(mv('g2g3'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hint'));
    await tester.pumpAndSettle();
    expect(d.state, DrillState.asking);
    expect(d.hintLevel, 1, reason: 'the piece only, not yet the move');
    expect(d.hintMove, isNull);

    await d.play(mv('a2a3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Give up'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Best '), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(d.wrong, 1);
  });

  testWidgets('the best move needs no details line', (tester) async {
    final d = HabitDrill([item(), item()]);
    addTearDown(d.dispose);
    await show(tester, d);
    await d.play(mv('b1d2'));
    await tester.pumpAndSettle();
    expect(d.passed, isTrue);
    expect(d.message, isNull);
    expect(find.text('Details'), findsNothing);
    expect(find.textContaining('Stockfish'), findsNothing);
    expect(find.text('Next'), findsOneWidget);
  });
}
