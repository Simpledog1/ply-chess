// The Training screens end to end on the desktop layout: set-up, planning
// a collection, solving a puzzle on the board, pausing, and the dashboard.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'no_engine.dart';
import 'training_test.dart' show attempt, pack;

import 'package:ply/audio/sounds.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/recommender.dart' show CollectionPlan, cycleOrder;
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/services.dart';

void main() {
  testWidgets('set up, plan a collection, solve on the board, resume', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('ply_train_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = noEngine();
    final catalogue = PuzzleCatalogue(dir);
    await tester.runAsync(
      () => catalogue.load(
        starterCsv: File('assets/puzzles/lichess_starter.csv')
            .readAsStringSync(),
      ),
    );
    final tab = ValueNotifier(0);
    final training = TrainingController(
      catalogue: catalogue,
      store: TrainingStore(dir),
      replyDelay: Duration.zero,
    );
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Services(
        store: store,
        settings: settings,
        engine: engine,
        analysis: AnalysisController(
          engine: engine,
          store: store,
          settings: settings,
        ),
        browser: GamesBrowser(settings: settings),
        training: training,
        tab: tab,
        child: const PlyApp(),
      ),
    );
    await tester.pump();

    // Writes go to real files, which only complete outside fake time.
    Future<void> act(
      Future<void> Function() f, {
      bool Function()? until,
    }) async {
      await tester.runAsync(() async {
        await f();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        // A busy machine can be slow: wait for the result, not a fixed time.
        for (var i = 0; i < 300 && until != null && !until(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    // 1. The Training section: set-up with no rating.
    await tester.tap(find.text('Train'));
    await tester.pump();
    expect(find.text('Puzzle Training'), findsOneWidget);
    expect(find.text('How it works'), findsOneWidget);
    await act(() => tester.tap(find.text('Find my level')));
    expect(training.profile!.estimate, 1200);

    // 2. Calibration can be skipped; then the collection preview.
    expect(find.text('Find your level'), findsOneWidget);
    await act(() => tester.tap(find.text('Skip, use my starting estimate')));
    expect(find.text('Your first collection'), findsOneWidget);
    await tester.tap(find.text('50 puzzles'));
    await tester.pump();
    expect(find.text('General'), findsOneWidget);
    expect(find.text('Targeted'), findsOneWidget);
    await act(
      () => tester.tap(find.text('Create collection and start cycle 1')),
      until: () => training.session != null,
    );
    final c = training.active!;
    expect(c.size, 50);
    expect(c.cycles.single.order, hasLength(50));

    // 3. The solving screen: board, context, timer.
    expect(find.byType(ChessBoard), findsOneWidget);
    // The speaker button mutes the right, wrong, hint and solved sounds.
    final soundSettings = Services.of(
      tester.element(find.byType(Scaffold).first),
    ).settings;
    await tester.tap(find.byTooltip('Mute puzzle sounds'));
    await tester.pump();
    expect(soundSettings.mutedSounds, contains(SoundCategory.puzzles));
    await tester.tap(find.byTooltip('Unmute puzzle sounds'));
    await tester.pump();
    expect(soundSettings.mutedSounds, isEmpty);
    expect(find.textContaining('Puzzle 1 of 50'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    final board = tester.getRect(find.byType(ChessBoard));
    Offset center(String sq) {
      final sz = board.width / 8;
      var file = sq.codeUnitAt(0) - 97, rank = int.parse(sq[1]) - 1;
      if (training.session!.solver.solver == Side.black) {
        file = 7 - file;
        rank = 7 - rank;
      }
      return board.topLeft +
          Offset(file * sz + sz / 2, (7 - rank) * sz + sz / 2);
    }

    // Through the real clock: a move may save the attempt to disk.
    Future<void> tapSquare(String sq) => act(() => tester.tapAt(center(sq)));
    Future<void> solveByTaps() async {
      final s = training.session!;
      while (!s.over) {
        final uci = s.puzzle.moves[s.solver.index];
        if (uci.length == 5) {
          await act(() async => training.play(Move.parse(uci)!));
        } else {
          await tapSquare(uci.substring(0, 2));
          await tapSquare(uci.substring(2, 4));
        }
        await act(
          () => Future<void>.delayed(const Duration(milliseconds: 600)),
        ); // the reply
      }
    }

    var s = training.session!;
    final start = s.solver.position.fen;

    // A wrong move by clicking: shown with a red cross, a message, and the
    // board locked; then the piece goes back.
    final wrong = wrongMoveIn(s);
    await tapSquare(wrong.from.name);
    await tapSquare(wrong.to.name);
    expect(find.text('Incorrect move. Try again.'), findsOneWidget);
    expect(s.solver.wrongMoves, 1);
    expect(s.boardPosition.fen, s.solver.start.play(wrong).fen);
    expect(find.byIcon(Icons.close), findsOneWidget);
    final right = s.puzzle.moves[1];
    await tapSquare(right.substring(0, 2)); // ignored while the cross shows
    await tapSquare(right.substring(2, 4));
    expect(s.solver.index, 1);
    expect(s.solver.wrongMoves, 1);
    await act(() => Future<void>.delayed(const Duration(seconds: 1)));
    expect(s.boardPosition.fen, start);
    expect(find.byIcon(Icons.close), findsNothing);

    // A wrong move by dragging: the same feedback.
    final wrong2 = wrongMoveIn(s);
    await act(
      () => tester.dragFrom(
        center(wrong2.from.name),
        center(wrong2.to.name) - center(wrong2.from.name),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250)); // message fade
    expect(s.solver.wrongMoves, 2);
    expect(find.text('Incorrect move. Try again.'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    await act(() => Future<void>.delayed(const Duration(seconds: 1)));
    expect(s.boardPosition.fen, start);

    // The correct retry: solved, with help.
    await solveByTaps();
    expect(s.result!.solved, isTrue);
    expect(s.result!.firstTryCorrect, isFalse);
    expect(s.result!.wrongMoves, 2);
    expect(find.text('Solved with help'), findsOneWidget);
    expect(find.text('Puzzle solved (with help).'), findsOneWidget);
    expect(find.textContaining('Solution: '), findsOneWidget);
    expect(c.currentCycle!.done, 1);

    // The finished puzzle opens on a board of its own over Training: no
    // player bars, no Report, and Analyze keeps what it had. Back returns to
    // the same puzzle.
    final services = Services.of(tester.element(find.byType(Scaffold).first));
    final analyzeGame = services.analysis.game;
    await tester.tap(find.text('Analyse this puzzle'));
    await tester.pump(const Duration(seconds: 1));
    final puzzleBoard = services.puzzleBoard.value!;
    expect(tab.value, trainingTab);
    expect(puzzleBoard.ply, 1);
    expect(puzzleBoard.game.length, s.puzzle.moves.length);
    expect(services.analysis.game, same(analyzeGame));
    expect(find.text('Report'), findsNothing);
    expect(find.text('Analysis'), findsNothing);
    await tester.tap(find.text('Back to puzzle'));
    await tester.pump(const Duration(seconds: 1));
    expect(services.puzzleBoard.value, isNull);
    expect(find.text('Analyse this puzzle'), findsOneWidget);

    // 4. Puzzle 2, solved first try: a green tick and a clear message.
    await tester.tap(find.text('Next puzzle'));
    await tester.pump();
    expect(find.textContaining('Puzzle 2 of 50'), findsOneWidget);
    s = training.session!;
    await solveByTaps();
    expect(s.result!.firstTryCorrect, isTrue);
    expect(find.text('Solved first try'), findsOneWidget);
    expect(find.text('Puzzle solved!'), findsOneWidget);
    // The result strip records how each puzzle went.
    expect(find.byTooltip('Puzzle 1: solved with help'), findsOneWidget);
    expect(find.byTooltip('Puzzle 2: solved first try'), findsOneWidget);

    // 5. Pause on puzzle 3: the dashboard offers to continue.
    await tester.tap(find.text('Next puzzle'));
    await tester.pump();
    await tester.tap(find.textContaining('Pause'));
    await tester.pump();
    expect(find.text('Continue training'), findsOneWidget);
    expect(find.text('50%'), findsWidgets); // first-try accuracy so far
    expect(find.text('Collection history'), findsOneWidget);
    expect(find.text('Cycle 1'), findsOneWidget);
    expect(find.byTooltip('Puzzle 3: current'), findsOneWidget);
    await tester.tap(find.text('Continue training'));
    await tester.pump();
    expect(
      training.session!.puzzle.id,
      c.currentCycle!.order[2],
    ); // same puzzle 3
    // Let the last save finish before the folder is deleted.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
  });
  testWidgets('hovering Training offers its pages one at a time', (
    tester,
  ) async {
    await _customHarness(tester);
    expect(find.text('Endgame drills'), findsNothing);
    expect(find.text('Opening trainer'), findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Train')));
    await tester.pumpAndSettle();
    for (final page in TrainingPage.values) {
      expect(find.widgetWithText(MenuItemButton, page.label), findsOneWidget);
    }

    await tester.tap(find.widgetWithText(MenuItemButton, 'Endgame drills'));
    await tester.pumpAndSettle();
    expect(find.text('Take back'), findsOneWidget);
    expect(find.text('New collection'), findsNothing);

    // Moving away closes the list.
    await mouse.moveTo(tester.getCenter(find.text('Train')));
    await tester.pumpAndSettle();
    await mouse.moveTo(const Offset(900, 600));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNothing);
  });
  customCollectionTests();
}

/// Opens Training on a calibrated profile, ready for a new collection.
Future<(WidgetTester, TrainingController)> _customHarness(
  WidgetTester tester,
) async {
  final dir = Directory.systemTemp.createTempSync('ply_custom_ui');
  addTearDown(() => dir.deleteSync(recursive: true));
  final settings = Settings(dir);
  final store = GameStore(dir);
  final engine = noEngine();
  final catalogue = PuzzleCatalogue(dir);
  await tester.runAsync(
    () => catalogue.load(
      starterCsv: File('assets/puzzles/lichess_starter.csv').readAsStringSync(),
    ),
  );
  final tab = ValueNotifier(1);
  final training = TrainingController(
    catalogue: catalogue,
    store: TrainingStore(dir),
    replyDelay: Duration.zero,
  );
  tester.view.physicalSize = const Size(1440, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Services(
      store: store,
      settings: settings,
      engine: engine,
      analysis: AnalysisController(
        engine: engine,
        store: store,
        settings: settings,
      ),
      browser: GamesBrowser(settings: settings),
      training: training,
      tab: tab,
      child: const PlyApp(),
    ),
  );
  await tester.runAsync(() async {
    await training.createProfile(source: RatingSource.lichess, rating: 1500);
    await training.skipCalibration();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return (tester, training);
}

void customCollectionTests() {
  testWidgets('custom collection: pick a theme, see the count, create', (
    tester,
  ) async {
    final (_, training) = await _customHarness(tester);
    await tester.tap(find.text('Custom collection'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-size')), '20');
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Fork'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Fork'));
    await tester.pump();
    expect(find.textContaining(RegExp(r'\d+ puzzles match')), findsOneWidget);
    await tester.ensureVisible(
      find.text('Create collection and start cycle 1'),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Create collection and start cycle 1'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    final c = training.active!;
    expect(c.puzzles, hasLength(20));
    expect(c.puzzles.every((p) => p.themes.contains('fork')), isTrue);
    expect(c.meta['reason'], 'Custom collection');
  });

  testWidgets('the preview themes can be added, removed and used', (
    tester,
  ) async {
    final (_, training) = await _customHarness(tester);
    expect(find.text('A broad mix of tactical themes:'), findsOneWidget);
    expect(find.byType(InputChip), findsNothing);

    // Add two themes of your own: the collection is aimed at them.
    await tester.tap(find.byKey(const Key('theme-add')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Fork'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Fork'));
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Pin'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Pin'));
    await tester.pump();
    await tester.tap(find.text('Use these themes'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Fork'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Pin'), findsOneWidget);
    expect(find.text('A broad mix of tactical themes:'), findsNothing);
    expect(find.textContaining('Only puzzles with'), findsOneWidget);

    // Remove one: it is gone and the other stays.
    await tester.tap(find.byTooltip('Remove Pin'));
    await tester.pump();
    expect(find.widgetWithText(InputChip, 'Pin'), findsNothing);
    expect(find.widgetWithText(InputChip, 'Fork'), findsOneWidget);

    // Fork alone may be too few for the collection: the chips stay so the
    // themes can still be changed. Put Pin back and create.
    await tester.tap(find.byKey(const Key('theme-add')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Pin'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Pin'));
    await tester.pump();
    await tester.tap(find.text('Use these themes'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Pin'), findsOneWidget);

    await tester.ensureVisible(
      find.text('Create collection and start cycle 1'),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Create collection and start cycle 1'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    final c = training.active!;
    expect(
      c.puzzles.every(
        (p) => p.themes.contains('fork') || p.themes.contains('pin'),
      ),
      isTrue,
    );
    expect(c.meta['reason'], contains('Fork'));
  });

  testWidgets('removing every chosen theme returns to the broad mix', (
    tester,
  ) async {
    await _customHarness(tester);
    await tester.tap(find.byKey(const Key('theme-add')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Fork'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Fork'));
    await tester.pump();
    await tester.tap(find.text('Use these themes'));
    await tester.pumpAndSettle();
    expect(find.text('A broad mix of tactical themes:'), findsNothing);
    await tester.tap(find.byTooltip('Remove Fork'));
    await tester.pump();
    expect(find.byType(InputChip), findsNothing);
    expect(find.text('A broad mix of tactical themes:'), findsOneWidget);
  });

  testWidgets('a second collection can be started and switched back', (
    tester,
  ) async {
    final (_, training) = await _customHarness(tester);
    await tester.runAsync(() async {
      await training.createCollection(
        training.planCollection(50, seed: 3) as CollectionPlan,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    final first = training.active!;
    // One open collection: its dashboard, and a way to start another.
    expect(find.byKey(const Key('collection-new')), findsOneWidget);
    expect(find.byKey(Key('collection-${first.id}')), findsOneWidget);

    await tester.tap(find.byKey(const Key('collection-new')));
    await tester.pumpAndSettle();
    expect(find.text('Next collection'), findsOneWidget);
    await tester.ensureVisible(
      find.text('Create collection and start cycle 1'),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Create collection and start cycle 1'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(training.openCollections, hasLength(2));
    final second = training.active!;
    expect(second.id, isNot(first.id));

    // Back to the first one from the bar (the puzzle on screen is closed).
    training.closeSession();
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(Key('collection-${first.id}')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(training.active!.id, first.id);
  });

  testWidgets('custom collection: an invalid range blocks create', (
    tester,
  ) async {
    await _customHarness(tester);
    await tester.tap(find.text('Custom collection'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-min')), '2000');
    await tester.enterText(find.byKey(const Key('custom-max')), '1000');
    await tester.pump();
    expect(find.textContaining('lowest rating is above'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Create collection and start cycle 1'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('custom collection: too few puzzles offers a download', (
    tester,
  ) async {
    await _customHarness(tester);
    await tester.tap(find.text('Custom collection'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-size')), '1000');
    await tester.enterText(find.byKey(const Key('custom-min')), '3100');
    await tester.enterText(find.byKey(const Key('custom-max')), '3200');
    await tester.pump();
    expect(find.text('Not enough suitable puzzles'), findsOneWidget);
    expect(find.text('Download puzzles'), findsOneWidget);
  });

  testWidgets('cycle 2 shows its time target on the dashboard', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ply_target_ui');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = noEngine();
    final catalogue = PuzzleCatalogue(dir);
    final ps = pack.take(10).toList();
    late TrainingController training;
    await tester.runAsync(() async {
      await catalogue.load(
        starterCsv: File('assets/puzzles/lichess_starter.csv')
            .readAsStringSync(),
      );
      training = TrainingController(
        catalogue: catalogue,
        store: TrainingStore(dir),
        replyDelay: Duration.zero,
      );
      await training.createProfile(source: RatingSource.lichess, rating: 1500);
      await training.skipCalibration();
      final byId = {for (final p in ps) p.id: p};
      final one = cycleOrder(ps, 1), two = cycleOrder(ps, 2);
      await training.store.addCollection(
        TrainingCollection(
          id: 'c1',
          number: 1,
          puzzles: ps,
          targetRating: 1400,
          cycles: [
            TrainingCycle(
              number: 1,
              seed: 1,
              order: one,
              status: CycleStatus.completed,
              attempts: [for (final id in one) attempt(byId[id]!, ms: 20000)],
            ),
            TrainingCycle(
              number: 2,
              seed: 2,
              order: two,
              attempts: [
                attempt(byId[two[0]]!, ms: 9000),
                attempt(byId[two[1]]!, ms: 9000),
                attempt(byId[two[2]]!, ms: 15000),
              ],
            ),
          ],
        ),
      );
    });
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Services(
        store: store,
        settings: settings,
        engine: engine,
        analysis: AnalysisController(
          engine: engine,
          store: store,
          settings: settings,
        ),
        browser: GamesBrowser(settings: settings),
        training: training,
        tab: ValueNotifier(0),
        child: const PlyApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Train'));
    await tester.pump();
    expect(find.text('Cycle 2 of 3 \u00b7 7 to go'), findsOneWidget);
    expect(
      find.text('Aim for 12 s or less per puzzle: 2 of 3 on target.'),
      findsOneWidget,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });

  group('leech card', () {
    final ps = pack.take(10).toList();

    /// Training with [missed] first-try misses per finished cycle (indexes
    /// into the 10 puzzles), landing on the cycle or collection results.
    Future<TrainingController> openResults(
      WidgetTester tester,
      List<Set<int>> missed, {
      bool completed = false,
    }) async {
      final dir = Directory.systemTemp.createTempSync('ply_leech_ui');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = Settings(dir);
      final store = GameStore(dir);
      final engine = noEngine();
      final catalogue = PuzzleCatalogue(dir);
      late TrainingController training;
      await tester.runAsync(() async {
        await catalogue.load(
          starterCsv: File('assets/puzzles/lichess_starter.csv')
              .readAsStringSync(),
        );
        training = TrainingController(
          catalogue: catalogue,
          store: TrainingStore(dir),
          replyDelay: Duration.zero,
        );
        await training.createProfile(
          source: RatingSource.lichess,
          rating: 1500,
        );
        await training.skipCalibration();
        final byId = {for (final p in ps) p.id: p};
        await training.store.addCollection(
          TrainingCollection(
            id: 'c1',
            number: 1,
            puzzles: ps,
            targetRating: 1400,
            status: completed
                ? CollectionStatus.completed
                : CollectionStatus.active,
            cycles: [
              for (var n = 0; n < missed.length; n++)
                TrainingCycle(
                  number: n + 1,
                  seed: n + 1,
                  order: cycleOrder(ps, n + 1),
                  status: CycleStatus.completed,
                  attempts: [
                    for (final id in cycleOrder(ps, n + 1))
                      attempt(
                        byId[id]!,
                        first: !missed[n].contains(ps.indexOf(byId[id]!)),
                      ),
                  ],
                ),
            ],
          ),
        );
      });
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        Services(
          store: store,
          settings: settings,
          engine: engine,
          analysis: AnalysisController(
            engine: engine,
            store: store,
            settings: settings,
          ),
          browser: GamesBrowser(settings: settings),
          training: training,
          tab: ValueNotifier(0),
          child: const PlyApp(),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Train'));
      await tester.pump();
      return training;
    }

    testWidgets('after a cycle, leeches offer a drill that opens', (
      tester,
    ) async {
      final t = await openResults(tester, [
        {2},
        {2},
      ]);
      expect(find.text('1 puzzle keeps slipping'), findsOneWidget);
      await tester.ensureVisible(find.text('Drill them'));
      await tester.tap(find.text('Drill them'));
      await tester.pump();
      expect(find.text('Leech drill'), findsOneWidget);
      expect(t.session!.kind, SessionKind.leech);
    });

    testWidgets('several leeches are counted in the plural', (tester) async {
      await openResults(tester, [
        {1, 2},
        {1, 2},
      ]);
      expect(find.text('2 puzzles keep slipping'), findsOneWidget);
    });

    testWidgets('after the last cycle the card is there too', (tester) async {
      await openResults(tester, [
        {4},
        {5},
        {4},
      ], completed: true);
      expect(find.text('1 puzzle keeps slipping'), findsOneWidget);
    });

    testWidgets('without leeches there is no card', (tester) async {
      await openResults(tester, [
        {1},
        {2},
      ]);
      expect(find.textContaining('slipping'), findsNothing);
      expect(find.textContaining('keep slipping'), findsNothing);
      expect(find.text('Drill them'), findsNothing);
    });
  });
}

/// A legal move that is neither the expected move, a checkmate, a
/// promotion nor written as king-takes-rook (so the solver rejects it).
NormalMove wrongMoveIn(PuzzleSession s) {
  final pos = s.solver.position;
  final expected = s.puzzle.moves[s.solver.index].substring(0, 4);
  for (final e in pos.legalMoves.entries) {
    for (final to in e.value.squares) {
      final m = NormalMove(from: e.key, to: to);
      final pawn = pos.board.pieceAt(e.key)?.role == Role.pawn;
      if ('${e.key.name}${to.name}' != expected &&
          pos.board.pieceAt(to)?.color != pos.turn &&
          !(pawn && (to.rank == Rank.first || to.rank == Rank.eighth)) &&
          !pos.play(m).isCheckmate) {
        return m;
      }
    }
  }
  throw StateError('No wrong move available');
}
