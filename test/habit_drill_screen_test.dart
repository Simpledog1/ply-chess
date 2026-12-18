import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/ui/habit_drill_screen.dart';
import 'package:ply/ui/board/chess_board.dart';

import 'habit_drill_test.dart' show item, mv;

void main() {
  Future<void> show(WidgetTester tester, HabitDrill d) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: HabitDrillScreen(d)));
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
    // Plain English first; the numbers sit behind "Details".
    expect(find.text('That was your move in the game.'), findsOneWidget);
    expect(find.textContaining('move from your game'), findsNothing);
    await tester.tap(find.text('Details'));
    await tester.pump();
    expect(find.textContaining('move from your game'), findsOneWidget);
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
}
