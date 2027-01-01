// Insights end to end: what the buttons open, and that the screens fit at
// the desktop sizes the app is used at.
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/focus_store.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/remediation.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/endgame_screen.dart';
import 'package:ply/ui/habit_drill_screen.dart';
import 'package:ply/ui/insights_actions.dart';
import 'package:ply/ui/insights_charts.dart' show PositionCard;
import 'package:ply/ui/insights_habits.dart';
import 'package:ply/ui/insights_cards.dart';
import 'package:ply/ui/insights_parts.dart';
import 'package:ply/ui/insights_screen.dart';
import 'package:ply/ui/opening_trainer_screen.dart';
import 'package:ply/ui/services.dart';

import 'bulk_spy.dart';
import 'habits_test.dart' show fake, fromFen;
import 'habit_drill_test.dart' show item, prevFen;
import 'no_engine.dart';
import 'real_fonts.dart';
import 'training_test.dart' show plan, starterCsv;

/// A game where White releases the tension with 11. dxe5 and then plays
/// quiet moves: ten of them make "releasing tension early" recurring.
SavedGame reflexGame(int i) {
  // Each at its own move number, so that no two are the same position.
  final g = fromFen(
    prevFen.replaceFirst(RegExp(r'\d+$'), '${10 + i}'),
    '10... Nbd7 11. dxe5 dxe5 12. Nbd2 Re8 13. Nf1 Bf8 14. Ng3 Nb6',
  );
  final pgn = g.withHeaders({
    ...g.headers,
    'White': 'Ann',
    'Black': 'opp$i',
    'Result': '1-0',
    'UTCDate': '2026.11.${(i + 1).toString().padLeft(2, '0')}',
    'UTCTime': '10:00:00',
  }).toPgn();
  return SavedGame(
    id: 'r$i',
    pgn: pgn,
    addedAt: DateTime(2026, 12, 1, 0, i),
    myColor: Side.white,
    review: fake(
      g,
      [30, 30, -50, -50, -50, -50, -50, -50, -50, -50],
      best: {1: 'b1d2'},
    ),
  );
}

/// A game where White has mate in one on move 4 and plays 4. d3.
SavedGame missedMate(int i) {
  final g = ChessGame.fromPgn('1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. d3 Nxh5 *');
  PositionAnalysis at(Eval e, String? best) =>
      PositionAnalysis(eval: e, depth: 12, bestMove: best);
  return SavedGame(
    id: 'm$i',
    pgn: g.toPgn(),
    addedAt: DateTime(2026, 12, 3, 0, i),
    myColor: Side.white,
    review: GameReview(
      depth: 12,
      engine: 't',
      moves: [for (final p in g.plies) p.uci],
      positions: [
        for (final p in g.plies.take(6)) at(const Eval.cp(20), p.uci),
        at(const Eval.mate(1, whiteMates: true), 'h5f7'),
        at(const Eval.cp(-900), 'f6h5'),
        at(const Eval.cp(-900), 'g1f3'),
      ],
    ),
  );
}

SavedGame rookEndgame() {
  final g = fromFen('8/5pk1/6p1/8/8/5P2/5KP1/4R3 w - - 0 40', '40. Re2 Kf6');
  return SavedGame(
    id: 'rook',
    pgn: g.toPgn(),
    addedAt: DateTime(2026, 12, 2),
    myColor: Side.white,
    review: fake(g, [60, -10, -10], best: {0: 'f2e3'}),
  );
}

SavedGame openingGame(String id, String opening, String moves) => SavedGame(
  id: id,
  pgn: ChessGame.fromPgn('[Opening "$opening"]\n\n$moves *').toPgn(),
  addedAt: DateTime(2026, 12, 1),
  myColor: Side.white,
);

HabitStat stat(
  HabitId h, {
  String key = '',
  List<(String, int)> events = const [],
}) => HabitStat(
  habit: h,
  key: key,
  exposed: 20,
  hits: 10,
  games: 6,
  exposedGames: 8,
  compN: 100,
  compHits: 5,
  compGames: 8,
  events: events,
);

final shotKey = GlobalKey();

/// The words on screen that are broken across two lines.
List<String> brokenWords(WidgetTester tester) {
  final broken = <String>[];
  void visit(RenderObject o) {
    if (o is RenderParagraph) {
      final text = o.text.toPlainText(includePlaceholders: false);
      // A longer "word" is a path or a link, which has to break.
      for (final m in RegExp(r'\p{L}{2,18}', unicode: true).allMatches(text)) {
        final tops = {
          for (final b in o.getBoxesForSelection(
            TextSelection(baseOffset: m.start, extentOffset: m.end),
          ))
            b.top.round(),
        };
        if (tops.length > 1 && !text.contains(r'\')) broken.add(m[0]!);
      }
    }
    o.visitChildrenForSemantics(visit);
  }

  visit(tester.binding.rootElement!.renderObject!);
  return broken;
}

void main() {
  late Directory dir;
  setUpAll(loadRealFonts);
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_flow'));
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A save still finishing: the OS clears the temp folder later.
    }
  });

  final book = OpeningBook.parse([
    'eco\tname\tpgn\nC50\tItalian Game\t1. e4 e5 2. Nf3 Nc6 3. Bc4\n'
        'B20\tSicilian Defense\t1. e4 c5\n',
  ]);

  /// Services over a store of [games]. [app] shows the whole app on the
  /// Insights tab; otherwise only the Insights screen.
  Future<({Services s, FocusStore focus, SpyReviewer spy})> open(
    WidgetTester tester, {
    List<SavedGame> games = const [],
    Size size = const Size(1400, 1000),
    bool app = false,
    bool collection = false,
    bool profile = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = GameStore(dir);
    final settings = Settings(dir);
    final engine = noEngine();
    final analysis = AnalysisController(
      engine: engine,
      store: store,
      settings: settings,
    )..setBook(book);
    // Built in real time: its save queue must not live in fake time.
    late TrainingController training;
    await tester.runAsync(() async {
      final catalogue = PuzzleCatalogue(dir);
      training = TrainingController(
        catalogue: catalogue,
        store: TrainingStore(dir),
      );
      if (profile) await settings.useProfile(ChessSite.lichess, 'Ann');
      await store.addAll(games);
      if (collection) {
        await catalogue.load(starterCsv: starterCsv);
        await training.store.load();
        await training.createProfile(
          source: RatingSource.lichess,
          rating: 1500,
        );
        await training.skipCalibration();
        await training.createCollection(plan(50));
      }
    });
    final focus = FocusStore(dir, () => DateTime.utc(2026, 12, 5));
    final spy = SpyReviewer(store);
    final s = Services(
      store: store,
      settings: settings,
      engine: engine,
      analysis: analysis,
      browser: GamesBrowser(settings: settings),
      training: training,
      tab: ValueNotifier(3),
      bulk: spy,
      focus: focus,
      child: app
          ? const PlyApp()
          : RepaintBoundary(
              key: shotKey,
              child: const MaterialApp(home: Scaffold(body: InsightsScreen())),
            ),
    );
    await tester.pumpWidget(s);
    // The report is built in short slices: let them all run.
    for (var i = 0; i <= games.length; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    return (s: s, focus: focus, spy: spy);
  }

  final tenGames = [for (var i = 0; i < 10; i++) reflexGame(i)];

  testWidgets('every screen fits a phone at twice the text size', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final o = await open(
      tester,
      games: [...tenGames, for (var i = 0; i < 6; i++) missedMate(i)],
      size: const Size(390, 844),
      app: true,
      collection: true,
    );
    final s = o.s;
    final screens = <String, void Function()>{
      'today': () => s.go(todayTab),
      'games': () => s.go(gamesTab),
      'insights': () => s.go(insightsTab),
      'settings': () => s.go(settingsTab),
      'puzzles': () => s.openTraining(TrainingPage.puzzles),
      'openings': () => s.openTraining(TrainingPage.openings),
      'endgames': () => s.openTraining(TrainingPage.endgames),
      'library': s.openLibrary,
      'board': () => s.openBoard(null),
      'analyze': () => s.review(s.store.games.first),
    };
    for (final MapEntry(key: name, value: show) in screens.entries) {
      show();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      // Down the screen's tallest list, a page at a time.
      ScrollPosition? list;
      for (final e in find.byType(Scrollable).hitTestable().evaluate()) {
        final p = ((e as StatefulElement).state as ScrollableState).position;
        if (p.axis == Axis.vertical &&
            p.maxScrollExtent > (list?.maxScrollExtent ?? 0)) {
          list = p;
        }
      }
      while (true) {
        expect(tester.takeException(), isNull, reason: name);
        expect(brokenWords(tester), isEmpty, reason: name);
        if (list == null || list.pixels >= list.maxScrollExtent) break;
        list.jumpTo(
          (list.pixels + list.viewportDimension * 0.9).clamp(
            0,
            list.maxScrollExtent,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
  });

  group('the report', () {
    testWidgets('names the habit with its numbers and offers the drill', (
      tester,
    ) async {
      await open(tester, games: tenGames);
      expect(find.textContaining('You release tension early'), findsOneWidget);
      expect(find.textContaining('10 equal trades'), findsOneWidget);
      expect(find.text('Suggested focus'), findsOneWidget);
      expect(find.text('Start 5-minute drill'), findsOneWidget);
      expect(find.text('Review 10 positions'), findsOneWidget);
      // The games have no clock times: one quiet line says what Update does.
      expect(
        find.textContaining('No clock times in these games'),
        findsOneWidget,
      );
      // Habits that are short of data are folded away, with honest counts.
      expect(find.textContaining('Still gathering data'), findsOneWidget);
      await tester.tap(find.textContaining('Still gathering data'));
      await tester.pump();
      expect(find.text('needs clock times'), findsWidgets);
    });

    testWidgets('paired boxes are equally tall on a PC, stacked on a phone', (
      tester,
    ) async {
      await open(tester, games: tenGames);
      const pairs = [
        (TrendSection, PhasesSection),
        (WeaknessesSection, LearningSection),
      ];
      for (final (a, b) in pairs) {
        final left = tester.getRect(find.byType(a));
        final right = tester.getRect(find.byType(b));
        expect((left.top, left.bottom), (right.top, right.bottom));
      }
      tester.view.physicalSize = const Size(420, 900);
      await tester.pump();
      for (final (a, b) in pairs) {
        expect(
          tester.getRect(find.byType(b)).top,
          greaterThan(tester.getRect(find.byType(a)).bottom),
        );
      }
    });

    testWidgets('large text fits, and a button never pushes a title down', (
      tester,
    ) async {
      await open(tester, games: tenGames, app: true);
      double drop(String title) =>
          tester.getCenter(find.text(title)).dy -
          tester
              .getTopLeft(
                find.ancestor(
                  of: find.text(title),
                  matching: find.byType(InsightsSection),
                ),
              )
              .dy;
      expect(
        drop('Missed tactics to review'),
        closeTo(drop('Positions to revisit'), 1),
      );
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a few games show progress, not an empty panel', (
      tester,
    ) async {
      await open(tester, games: tenGames.take(3).toList());
      expect(find.text('3 of 5 games reviewed'), findsOneWidget);
      expect(find.text('Start 5-minute drill'), findsNothing);
      expect(find.text('Detected habits'), findsNothing);
    });
  });

  group('buttons open the right thing', () {
    testWidgets('Start 5-minute drill opens the habit drill', (tester) async {
      await open(tester, games: tenGames);
      await tester.tap(find.text('Start 5-minute drill'));
      await tester.pumpAndSettle();
      expect(find.byType(HabitDrillScreen), findsOneWidget);
      expect(find.textContaining('Position 1 of 8'), findsOneWidget);
      expect(find.text('Your turn · White to move'), findsOneWidget);
    });

    testWidgets('a row\'s Fix opens the drill on that habit', (tester) async {
      await open(tester, games: tenGames);
      await tester.tap(find.text('Fix'));
      await tester.pumpAndSettle();
      expect(find.byType(HabitDrillScreen), findsOneWidget);
      expect(find.textContaining('Releasing tension early'), findsWidgets);
    });

    testWidgets('a row opens to snapshots that open the game', (tester) async {
      final h = await open(tester, games: tenGames);
      await tester.tap(find.text('Releasing tension early').first);
      await tester.pump();
      expect(find.text('Drill 10 positions'), findsOneWidget);
      expect(find.byType(PositionCard), findsNWidgets(4));
      expect(find.text('Pin as focus'), findsOneWidget);
      await tester.tap(find.byType(PositionCard).first);
      await tester.pump();
      expect(h.s.tab.value, analyzeTab);
      expect(h.s.analysisFrom.value, insightsTab);
    });

    testWidgets('Review N positions opens that habit\'s row', (tester) async {
      await open(tester, games: tenGames);
      await tester.tap(find.text('Review 10 positions'));
      await tester.pumpAndSettle();
      expect(find.byType(PositionCard), findsNWidgets(4));
    });

    testWidgets('pinning a focus shows how it is going', (tester) async {
      final h = await open(tester, games: tenGames);
      await tester.tap(find.text('Set as focus'));
      await tester.pumpAndSettle();
      expect(h.focus.active!.habit, HabitId.reflexiveTrade);
      expect(
        find.text('Current focus · Releasing tension early'),
        findsOneWidget,
      );
      expect(find.textContaining('0 of 5 new games so far'), findsOneWidget);
      await tester.tap(find.text('Switch focus'));
      await tester.pumpAndSettle();
      expect(h.focus.active, isNull);
      // A habit set aside is not suggested again; the rows still offer it.
      expect(find.textContaining('Pick a habit below'), findsOneWidget);
    });

    testWidgets('missed tactics show six, then all, with the move before', (
      tester,
    ) async {
      await open(tester, games: [for (var i = 0; i < 9; i++) missedMate(i)]);
      final cards = find.byType(PositionCard);
      expect(cards, findsNWidgets(6));
      // One row: every card at the same height.
      expect({
        for (var i = 0; i < 6; i++) tester.getTopLeft(cards.at(i)).dy,
      }, hasLength(1));
      // The opponent's 3... Nf6 is marked, not the mate that was there.
      final (from, to) = tester.widget<PositionCard>(cards.first).lastMove!;
      expect((from.name, to.name), ('g8', 'f6'));
      await tester.ensureVisible(find.text('View all (9)'));
      await tester.tap(find.text('View all (9)'));
      await tester.pumpAndSettle();
      expect(cards, findsNWidgets(9));
      await tester.ensureVisible(find.text('Show fewer'));
      await tester.tap(find.text('Show fewer'));
      await tester.pumpAndSettle();
      expect(cards, findsNWidgets(6));
    });

    testWidgets('a hovered missed tactic can be practised on its own', (
      tester,
    ) async {
      await open(tester, games: [for (var i = 0; i < 2; i++) missedMate(i)]);
      final card = find.byType(PositionCard).first;
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      expect(find.text('Practise'), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(card));
      await tester.pump();
      expect(find.text('Review'), findsOneWidget);
      await tester.tap(find.text('Practise'));
      await tester.pumpAndSettle();
      expect(find.byType(HabitDrillScreen), findsOneWidget);
      expect(find.textContaining('Position 1 of 1'), findsOneWidget);
    });

    testWidgets('Drill all missed tactics is in the section header', (
      tester,
    ) async {
      await open(tester, games: tenGames);
      await tester.scrollUntilVisible(
        find.text('Drill all missed tactics'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Drill all missed tactics'), findsOneWidget);
    });
  });

  group('deep links', () {
    testWidgets('Quick fix runs 12 puzzles and leaves the collection alone', (
      tester,
    ) async {
      final h = await open(tester, collection: true, games: tenGames);
      final t = h.s.training;
      final id = t.active!.id;
      final done = t.active!.currentCycle!.done;
      final estimate = t.profile!.estimate;
      // The habit row for a habit that has a quick fix.
      await tester.pumpWidget(
        Services(
          store: h.s.store,
          settings: h.s.settings,
          engine: h.s.engine,
          analysis: h.s.analysis,
          browser: h.s.browser,
          training: t,
          tab: h.s.tab,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: HabitRow(
                  stat: stat(HabitId.ignoredThreat),
                  focus: null,
                  reviewedGames: 10,
                  open: true,
                  onToggle: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Quick fix: 12 puzzles'));
      await tester.pump();
      expect(t.session!.kind, SessionKind.quickFix);
      expect(t.session!.total, 12);
      expect(h.s.tab.value, trainingTab);
      expect(t.active!.id, id);
      expect(t.active!.currentCycle!.done, done);
      expect(t.profile!.estimate, estimate);
      expect(t.store.collections, hasLength(1));
    });

    testWidgets('the Opening Trainer opens on the habit\'s opening, offline', (
      tester,
    ) async {
      await open(
        tester,
        app: true,
        games: [
          openingGame('a', 'Italian Game', '1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5'),
          openingGame('b', 'Italian Game', '1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6'),
          openingGame('c', 'Italian Game', '1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5'),
          openingGame('d', 'Sicilian Defense', '1. e4 c5 2. Nf3 d6'),
        ],
        profile: false,
      );
      final context = tester.element(find.byType(InsightsScreen));
      InsightsActions.remedy(
        context,
        stat(HabitId.outOfBook, key: 'White|Italian Game'),
        remediesFor(HabitId.outOfBook).first,
      );
      await tester.pump();
      await tester.pump();
      final screen = tester.widget<OpeningTrainerScreen>(
        find.byType(OpeningTrainerScreen),
      );
      expect(screen.focus!.family, 'Italian Game');
      expect(screen.focus!.side, Side.white);
      expect(find.text('Built from 3 of your games.'), findsOneWidget);
      expect(find.text('New line'), findsOneWidget); // already drilling
    });

    testWidgets('the endgame drill opens on the category of the position', (
      tester,
    ) async {
      await open(tester, app: true, games: [rookEndgame()], profile: false);
      final context = tester.element(find.byType(InsightsScreen));
      final s = Services.of(context);
      final expected = endgameDrillFor(
        s.store.byId('rook')!.game.positionAt(0),
        s.endgames,
      )!;
      InsightsActions.remedy(
        context,
        stat(HabitId.passiveKing, events: [('rook', 0)]),
        remediesFor(HabitId.passiveKing).last,
      );
      await tester.pump();
      await tester.pump();
      final screen = tester.widget<EndgameScreen>(find.byType(EndgameScreen));
      expect(screen.initial, expected.id);
      expect(
        endgameCategoryOf(s.store.byId('rook')!.game.positionAt(0)),
        'rook',
      );
    });
  });

  // Screenshots for a look at the layout:
  //   PLY_INSIGHTS_SHOTS=out flutter test test/insights_flow_test.dart
  final shots = Platform.environment['PLY_INSIGHTS_SHOTS'];
  for (final size in [const Size(1366, 768), const Size(1920, 1080)]) {
    testWidgets('screenshots at $size', (tester) async {
      await open(tester, games: tenGames, size: size);
      Future<void> shot(String name) async {
        await tester.runAsync(() async {
          final b =
              shotKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await b.toImage();
          final data = await image.toByteData(format: ImageByteFormat.png);
          File('$shots/insights-${size.width.toInt()}-$name.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
        });
      }

      await shot('top');
      await tester.tap(find.text('Set as focus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Releasing tension early').first);
      await tester.pumpAndSettle();
      await shot('open');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      await shot('overview');
    }, skip: shots == null);
  }

  group('fits the desktop sizes', () {
    const sizes = [Size(1366, 768), Size(1920, 1080)];
    for (final size in sizes) {
      testWidgets('Insights with a pinned focus and an open habit at $size', (
        tester,
      ) async {
        final h = await open(tester, games: tenGames, size: size);
        await tester.tap(find.text('Set as focus'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Releasing tension early').first);
        await tester.pumpAndSettle();
        // Scroll through the whole report, so every section is laid out.
        final list = find.byType(Scrollable).first;
        for (var i = 0; i < 12; i++) {
          await tester.drag(list, const Offset(0, -500));
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
        expect(h.focus.active, isNotNull);
      });

      testWidgets('the habit drill with the Think first lock at $size', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final d = HabitDrill([item(habit: HabitId.impulse)]);
        addTearDown(d.dispose);
        await tester.pumpWidget(MaterialApp(home: HabitDrillScreen(d)));
        expect(find.text('Think first'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 10));
        expect(find.text('Think first'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
