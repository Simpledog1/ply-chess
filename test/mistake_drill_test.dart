// "Learn from your mistakes" in Analyze: each mistake is a puzzle on the
// habit drill's screen, every move gets a visible verdict, and the best move
// stays hidden until the player gives up.
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Square;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/blunder_store.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/habit_drill_screen.dart';
import 'package:ply/ui/services.dart';

import 'move_feedback_test.dart' show FakeEngine;

void main() {
  late Directory dir;
  late AnalysisController a;
  late BlunderStore blunders;

  /// The blunder queue writes real files, which need real time to finish.
  Future<void> fileWrites(WidgetTester tester) => tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 5)),
  );

  /// Opens the app on [pgn] and analyses it with a scripted engine.
  Future<void> analysed(
    WidgetTester tester,
    String pgn, {
    Size size = const Size(1440, 900),
    String? username,
  }) async {
    dir = Directory.systemTemp.createTempSync('ply_md');
    addTearDown(() => dir.deleteSync(recursive: true));
    // History off: saving games needs real file waits, and this is not
    // about history.
    final settings = Settings(dir)
      ..saveHistory = false
      ..usernames = [?username];
    blunders = BlunderStore(dir);
    final store = GameStore(dir);
    final fake = FakeEngine({
      '': ('cp 20', 'e2e4'),
      'e2e4': ('cp -30', 'e7e5'),
      'e2e4 e7e5': ('cp 30', 'g1f3'),
      'e2e4 e7e5 f2f3': ('cp 250', 'd8h4'),
      'e2e4 e7e5 f2f3 b8c6': ('cp -250', 'g1h3'),
      'e2e4 e7e5 f2f3 b8c6 g2g4': ('mate 1', 'd8h4'),
    });
    final engine = EngineService(connect: () async => fake);
    a = AnalysisController(
      engine: engine,
      store: store,
      settings: settings,
      blunders: blunders,
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Services(
        store: store,
        settings: settings,
        engine: engine,
        analysis: a,
        browser: GamesBrowser(settings: settings),
        training: TrainingController(
          catalogue: PuzzleCatalogue(dir),
          store: TrainingStore(dir),
          blunders: blunders,
        ),
        tab: ValueNotifier(0),
        child: const PlyApp(),
      ),
    );
    await tester.pump();
    a.load(ChessGame.fromPgn(pgn));
    a.startReview(depth: 14);
    for (var i = 0; i < 80 && (a.reviewing || a.review == null); i++) {
      await fileWrites(tester);
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Fixed pumps: hidden sections keep spinners going, so the app never
  /// settles on its own.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await fileWrites(tester);
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(WidgetTester tester) async {
    final button = find.textContaining('Learn from your mistakes');
    await tester.scrollUntilVisible(
      button,
      150,
      scrollable: find
          .ancestor(
            of: find.text('Accuracy'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(button);
    await settle(tester);
  }

  /// Plays a move by tapping the two squares on the drill's board (White at
  /// the bottom).
  Future<void> tapMove(WidgetTester tester, String from, String to) async {
    final board = find.descendant(
      of: find.byType(HabitDrillScreen),
      matching: find.byType(ChessBoard),
    );
    final rect = tester.getRect(board);
    final sq = rect.width / 8;
    Offset at(String name) {
      final s = Square.fromName(name);
      return rect.topLeft +
          Offset((s.file + 0.5) * sq, (7 - s.rank + 0.5) * sq);
    }

    await tester.tapAt(at(from));
    await tester.pump();
    await tester.tapAt(at(to));
    await settle(tester);
  }

  testWidgets('a mistake opens as a puzzle on the drill screen', (
    tester,
  ) async {
    await analysed(tester, '1. e4 e5 2. f3');
    await start(tester);
    expect(find.byType(HabitDrillScreen), findsOneWidget);
    expect(find.text('Learn from your mistakes'), findsOneWidget); // title
    expect(find.text('2. f3 was a blunder · Position 1 of 1'), findsOneWidget);
    expect(find.text('Your turn · White to move'), findsOneWidget);
  });

  /// Nothing on screen may name the best move.
  void expectAnswerHidden() {
    expect(find.textContaining('Nf3'), findsNothing);
    expect(find.text('Show better move'), findsNothing);
    expect(find.text('Details'), findsNothing);
  }

  testWidgets('a wrong move says so and keeps the answer to itself', (
    tester,
  ) async {
    await analysed(tester, '1. e4 e5 2. f3');
    await start(tester);
    await tapMove(tester, 'a2', 'a3');
    expect(find.text('Not quite.'), findsOneWidget);
    final drill = find.byType(HabitDrillScreen);
    expect(drill, findsOneWidget);
    expectAnswerHidden();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Hint'), findsOneWidget);
    expect(find.text('Give up'), findsOneWidget);
  });

  testWidgets('keep trying until right, like any puzzle', (tester) async {
    await analysed(tester, '1. e4 e5 2. f3');
    await start(tester);
    await tapMove(tester, 'f2', 'f3');
    expect(find.textContaining('what you played in the game'), findsOneWidget);
    expectAnswerHidden();

    await tester.tap(find.text('Try again'));
    await settle(tester);
    await tapMove(tester, 'a2', 'a3');
    expectAnswerHidden();
    await tester.tap(find.text('Try again'));
    await settle(tester);
    await tapMove(tester, 'g1', 'f3');
    expect(find.text('Great move!'), findsOneWidget);

    // Back to the analysis, with the game left as it was.
    await tester.tap(find.text('Finish'));
    await settle(tester);
    await tester.tap(find.text('Close'));
    await settle(tester);
    expect(find.byType(HabitDrillScreen), findsNothing);
    expect(a.variation, isNull);
    expect(a.game.length, 3);
  });

  testWidgets('the best move shows when the player gives up', (tester) async {
    await analysed(tester, '1. e4 e5 2. f3');
    await start(tester);
    await tapMove(tester, 'a2', 'a3');
    await tester.tap(find.text('Give up'));
    await settle(tester);
    expect(find.text('Best Nf3'), findsOneWidget);
  });

  testWidgets('a mistake picked from the list comes first', (tester) async {
    await analysed(tester, '1. e4 e5 2. f3 Nc6 3. g4');
    expect(a.retryCandidates.map((m) => m.san), containsAll(['f3', 'g4']));
    final total = a.retryCandidates.length;
    final g4 = find.descendant(
      of: find.ancestor(
        of: find.textContaining('3. g4', findRichText: true),
        matching: find.byType(InkWell),
      ),
      matching: find.byIcon(Icons.lightbulb_outline),
    );
    await tester.ensureVisible(g4.first);
    await tester.pump();
    await tester.tap(g4.first);
    await settle(tester);
    expect(
      find.text('3. g4 was a blunder · Position 1 of $total'),
      findsOneWidget,
    );
  });

  testWidgets('works on a narrow window too', (tester) async {
    await analysed(tester, '1. e4 e5 2. f3', size: const Size(420, 860));
    final button = find.textContaining('Learn from your mistakes');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settle(tester);
    await tapMove(tester, 'a2', 'a3');
    expect(find.text('Not quite.'), findsOneWidget);
    expect(find.text('Best Nf3'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missed mistake goes into Your blunders', (tester) async {
    await analysed(tester, '1. e4 e5 2. f3');
    expect(blunders.due, isEmpty);
    await start(tester);
    await tapMove(tester, 'a2', 'a3');
    final queued = blunders.due.single;
    expect(queued.played, 'f3');
    expect(queued.puzzle.moves, ['e7e5', 'g1f3']);
    expect(blunders.habitLength, 0);

    // Getting it right afterwards does not clear the miss.
    await tester.tap(find.text('Try again'));
    await settle(tester);
    await tapMove(tester, 'g1', 'f3');
    expect(blunders.due.single.missed, isTrue);
  });

  testWidgets('a mistake solved first try comes back later', (tester) async {
    await analysed(
      tester,
      '[White "Me"]\n[Black "You"]\n\n1. e4 e5 2. f3',
      username: 'Me',
    );
    expect(blunders.due, hasLength(1)); // added by the review
    await start(tester);
    await tapMove(tester, 'g1', 'f3');
    expect(blunders.due, isEmpty);
    expect(blunders.length, 1);
  });
}
