import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/remediation.dart' show HabitPosition;
import 'package:ply/ui/habit_drill_screen.dart';
import 'package:ply/ui/board/chess_board.dart';

import 'habit_drill_test.dart' show item, mv;

/// The middle of a square on a board seen from White's side.
Offset at(Rect board, String square) {
  final sq = board.width / 8;
  return board.topLeft +
      Offset(
        (square.codeUnitAt(0) - 'a'.codeUnitAt(0) + 0.5) * sq,
        (8 - int.parse(square[1]) + 0.5) * sq,
      );
}

LinearProgressIndicator waitBar(WidgetTester tester) =>
    tester.widget(find.byType(LinearProgressIndicator));

void main() {
  Future<void> show(
    WidgetTester tester,
    HabitDrill d, {
    void Function(int)? onThinkSeconds,
    void Function(HabitPosition)? onAnalyse,
  }) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HabitDrillScreen(
          d,
          onThinkSeconds: onThinkSeconds,
          onAnalyse: onAnalyse,
        ),
      ),
    );
  }

  bool boardOn(WidgetTester t) =>
      t.widget<ChessBoard>(find.byType(ChessBoard)).onMove != null;

  testWidgets('Think first locks the board for ten seconds', (tester) async {
    final d = HabitDrill([item(habit: HabitId.impulse)]);
    addTearDown(d.dispose);
    await show(tester, d);
    expect(find.text('Think first'), findsOneWidget);
    expect(
      find.text('Find candidate moves & opponent\'s threat…'),
      findsOneWidget,
    );
    expect(find.textContaining('In the game you took 3 s'), findsOneWidget);
    double bar() => waitBar(tester).value!;
    expect(bar(), 0);
    await tester.pump(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('3 s'), findsOneWidget);
    expect(bar(), inInclusiveRange(0.7, 0.8));
    expect(boardOn(tester), isFalse);
    // Neither a click nor a drag moves a piece.
    final board = tester.getRect(find.byType(ChessBoard));
    await tester.dragFrom(at(board, 'b1'), at(board, 'd2') - at(board, 'b1'));
    await tester.pump();
    expect(d.locked, isTrue);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(boardOn(tester), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(boardOn(tester), isTrue);
    expect(find.text('Think first'), findsNothing);
  });

  testWidgets('arrows and circles can be drawn while the board is locked', (
    tester,
  ) async {
    final d = HabitDrill([item(habit: HabitId.impulse)]);
    addTearDown(d.dispose);
    await show(tester, d);
    final board = tester.getRect(find.byType(ChessBoard));
    Future<void> draw(String from, String to) async {
      final g = await tester.startGesture(
        at(board, from),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await g.moveTo(at(board, to));
      await g.up();
      await tester.pump();
    }

    List<(String, String)> shapes() => [
      for (final s in tester.widget<ChessBoard>(find.byType(ChessBoard)).shapes)
        (s.from.name, s.to.name),
    ];
    await draw('b1', 'd2');
    await draw('e5', 'e5');
    expect(d.locked, isTrue);
    expect(shapes(), [('b1', 'd2'), ('e5', 'e5')]);
    // The same one again takes it off.
    await draw('e5', 'e5');
    expect(shapes(), [('b1', 'd2')]);
    // They are still there to play from once the wait is over.
    await tester.pump(const Duration(seconds: 10));
    expect(boardOn(tester), isTrue);
    expect(shapes(), [('b1', 'd2')]);
    await d.play(mv('b1d2'));
    await tester.pump();
    expect(shapes(), isEmpty);
  });

  testWidgets('the header changes the wait, counting the time already spent', (
    tester,
  ) async {
    final saved = <int>[];
    final d = HabitDrill([
      for (var i = 0; i < 3; i++) item(habit: HabitId.impulse),
    ]);
    addTearDown(d.dispose);
    await show(tester, d, onThinkSeconds: saved.add);
    Future<void> choose(String now, String next) async {
      await tester.tap(find.text('Think first: $now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<int>, next));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tester.pump(const Duration(seconds: 2));
    await choose('10 s', '15 s');
    expect(d.locked, isTrue);
    await tester.pump(const Duration(seconds: 4));
    // More than five seconds have gone by: a shorter wait is already over.
    await choose('15 s', '5 s');
    expect(boardOn(tester), isTrue);
    d.next();
    await tester.pump();
    expect(d.locked, isTrue);
    expect(find.text('5 s'), findsOneWidget);
    await choose('5 s', 'Off');
    expect(boardOn(tester), isTrue);
    d.next();
    await tester.pump();
    expect(boardOn(tester), isTrue);
    expect(saved, [15, 5, 0]);
  });

  testWidgets('a quiet check shows Checking… and Reset clears it', (
    tester,
  ) async {
    final gate = Completer<MoveCheck?>();
    final d = HabitDrill([item()], evaluate: (_, _) => gate.future);
    addTearDown(d.dispose);
    await show(tester, d);
    expect(find.textContaining('Think first'), findsNothing); // not rushed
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
    expect(find.textContaining('what you played in the game'), findsOneWidget);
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
