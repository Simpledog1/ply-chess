// The Today screen: the last game, the habit to work on, a capped queue.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/theme/ply_data_viz.dart';
import 'package:ply/theme/widgets.dart' show PlyPill;
import 'package:ply/training/blunder_store.dart';
import 'package:ply/training/focus_store.dart';
import 'package:ply/training/habit_deck.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/remediation.dart';
import 'package:ply/training/today.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart' show precachePieces;
import 'package:ply/ui/dates.dart' show shortDate;
import 'package:ply/ui/habit_drill_screen.dart';
import 'package:ply/ui/insights_parts.dart';
import 'package:ply/ui/nav_rail.dart' show navMore, navSections;
import 'package:ply/ui/services.dart';
import 'package:ply/ui/today_screen.dart' show deckLine;

import 'blunder_test.dart' show saveMistakes;
import 'bulk_spy.dart';
import 'insights_flow_test.dart' show reflexGame;
import 'insights_setup_test.dart' show settle;
import 'no_engine.dart';
import 'real_fonts.dart';
import 'training_test.dart' show plan;

SavedGame dated(
  String id,
  String date, {
  Side? me = Side.white,
  int added = 1,
}) => SavedGame(
  id: id,
  pgn: ChessGame.fromPgn('[UTCDate "$date"]\n\n1. e4 e5 *').toPgn(),
  addedAt: DateTime.utc(2026, 1, added),
  myColor: me,
);

/// Lets menus and pages finish moving. (Hidden sections may show a spinner, so
/// nothing ever settles completely.)
Future<void> rest(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// A game where White's first move out of theory in [key] was judged [hit].
(SavedGame, GameHabits) outOfTheory(int i, String key, {bool hit = true}) => (
  dated('o$i', '2026.01.01'),
  {
    HabitId.outOfBook: [Obs(6, true, hit, key: key)],
  },
);

/// The habit positions of [games] ([reflexGame]).
List<HabitPosition> spots(List<SavedGame> games) => [
  for (final g in games)
    ?habitPositionAt(
      g.game,
      g.review!,
      1,
      gameId: g.id,
      habit: HabitId.reflexiveTrade,
    ),
];

void main() {
  setUpAll(loadRealFonts);
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_today'));
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A save still finishing: the OS clears the temp folder later.
    }
  });

  test('the latest game is the one played last, your own first', () {
    expect(latestGame(const []), isNull);
    final old = dated('old', '2026.01.05', added: 9);
    final last = dated('last', '2026.01.07');
    expect(latestGame([old, last])!.id, 'last');
    final other = dated('other', '2026.02.01', me: null);
    expect(latestGame([old, last, other])!.id, 'last');
    expect(latestGame([other])!.id, 'other');
    // Only a date is known: the one added last.
    final same = dated('same', '2026.01.07', added: 2);
    expect(latestGame([same, last])!.id, 'same');
  });

  test('an opening is a leak only when it repeats in recent games', () {
    const key = 'White|Sicilian Defense';
    expect(openingLeak(const []), isNull);
    expect(
      openingLeak([for (var i = 0; i < 2; i++) outOfTheory(i, key)]),
      isNull,
    );
    final three = [for (var i = 0; i < 3; i++) outOfTheory(i, key)];
    expect(openingLeak(three)!.key, key);
    // Twenty clean games later it is no longer shown.
    expect(
      openingLeak([
        ...three,
        for (var i = 3; i < 23; i++) outOfTheory(i, key, hit: false),
      ]),
      isNull,
    );
    expect(
      openingLeak([
        for (var i = 0; i < 4; i++) outOfTheory(i, 'White|Unnamed opening'),
      ]),
      isNull,
    );
  });

  test('a habit\'s recent rate covers the last ten games', () {
    const key = 'White|Sicilian Defense';
    final games = [
      for (var i = 0; i < 14; i++) outOfTheory(i, key, hit: i < 6),
    ];
    final r = recentHabit(games, HabitId.outOfBook, key);
    expect((r.games, r.exposed, r.hits), (10, 10, 2));
    final few = recentHabit(games.take(3).toList(), HabitId.outOfBook, key);
    expect((few.games, few.exposed, few.hits), (3, 3, 3));
    expect(recentHabit(games, HabitId.outOfBook, 'Black|x').exposed, 0);
  });

  test('the habit line says when the next one comes back', () async {
    final now = DateTime(2026, 12, 31, 9);
    final [a, b, ...] = spots([reflexGame(0), reflexGame(1)]);
    HabitDeck at(DateTime t, BlunderStore s) => HabitDeck.of([a, b], s, now: t);
    expect(
      deckLine(HabitDeck.of(const [], null), now),
      'No positions to drill in your reviewed games yet.',
    );
    final store = BlunderStore(dir, clock: () => now);
    expect(deckLine(at(now, store), now), '2 new');
    await store.addHabit(a, clean: true);
    await store.addHabit(b);
    await store.record(b.blunderId, firstTry: true); // back in one day
    expect(deckLine(at(now, store), now), 'All caught up · next one tomorrow');
    final early = DateTime(2027, 1, 1, 8);
    expect(
      deckLine(at(early, store), early),
      'All caught up · next one later today',
    );
    final then = DateTime(2027, 1, 1, 10);
    expect(deckLine(at(then, store), then), '1 due again · 1 resting');
  });

  group('the screen', () {
    final shotKey = GlobalKey();

    Future<({Services s, SpyReviewer spy})> open(
      WidgetTester tester, {
      List<SavedGame> games = const [],
      int mistakes = 0,
      int solved = 0,
      int dueInDays = 0,
      bool calm = false,
      bool collection = false,
      Future<void> Function(BlunderStore, List<HabitPosition>)? practised,
      Size size = const Size(1400, 1000),
      ThemeMode theme = ThemeMode.dark,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (calm) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      final store = GameStore(dir);
      final settings = Settings(dir)..themeMode = theme;
      final engine = noEngine();
      if (mistakes > 0) {
        saveMistakes(dir, DateTime.now().add(Duration(days: dueInDays)), [
          for (var i = 0; i < mistakes; i++) (20, i),
        ]);
      }
      // Built in real time: the save queues must not live in fake time.
      late TrainingController training;
      late FocusStore focus;
      await tester.runAsync(() async {
        await precachePieces();
        training = TrainingController(
          catalogue: PuzzleCatalogue(dir),
          store: TrainingStore(dir),
          blunders: BlunderStore(dir),
        );
        for (final b in training.blunders!.today.take(solved)) {
          await training.blunders!.record(b.puzzle.id, firstTry: true);
        }
        await practised?.call(training.blunders!, spots(games));
        focus = FocusStore(dir);
        await store.addAll(games);
        if (collection) {
          await training.createProfile(
            source: RatingSource.lichess,
            rating: 1500,
          );
          await training.skipCalibration();
          await training.createCollection(plan(50));
        }
      });
      final spy = SpyReviewer(store);
      final s = Services(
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
        tab: ValueNotifier(todayTab),
        bulk: spy,
        focus: focus,
        child: RepaintBoundary(key: shotKey, child: const PlyApp()),
      );
      await tester.pumpWidget(s);
      for (var i = 0; i <= games.length; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      return (s: s, spy: spy);
    }

    final tenGames = [for (var i = 0; i < 10; i++) reflexGame(i)];

    testWidgets('with no games asks for an account', (tester) async {
      final app = await open(tester);
      expect(find.text('Get your games'), findsOneWidget);
      expect(find.text('Latest game'), findsNothing);
      expect(find.text('Woodpecker puzzles'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Ann');
      await tester.tap(find.text('Start'));
      await settle(tester, () => app.spy.calls.isNotEmpty);
      expect(app.spy.calls.single.$2, 'Ann');
    });

    testWidgets('shows the last game and opens it, then goes back', (
      tester,
    ) async {
      final app = await open(tester, games: tenGames);
      expect(find.text('vs. opp9'), findsOneWidget);
      expect(find.text('Won'), findsOneWidget);
      expect(find.text('accuracy'), findsOneWidget);
      expect(find.text('key moment'), findsOneWidget);
      expect(find.textContaining('Focus habit:'), findsNothing);
      await tester.tap(find.text('Review game'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(app.s.tab.value, analyzeTab);
      expect(app.s.analysis.savedId, 'r9');
      expect(app.s.analysis.reviewing, isFalse); // analysed already
      await tester.tap(find.text('Back to Today'));
      await tester.pump();
      expect(app.s.tab.value, todayTab);
      expect(find.text('Latest game'), findsOneWidget);
    });

    testWidgets('two columns, one when narrow, as wide as Insights', (
      tester,
    ) async {
      final app = await open(tester, games: tenGames, collection: true);
      const focus = 'Suggested habit to work on', queue = 'Today\'s training';
      Rect card(String title) => tester.getRect(
        find.ancestor(
          of: find.text(title),
          matching: find.byType(InsightsSection),
        ),
      );
      // The rail takes 72 of a wide window; the page is centred in the rest.
      for (final (width, left, cardWidth) in [
        (3440.0, 1222.0, 1068.0),
        (1536.0, 270.0, 1068.0),
        (1000.0, 88.0, 896.0), // fills the width
        (800.0, 16.0, 768.0),
      ]) {
        tester.view.physicalSize = Size(width, 1000);
        await rest(tester);
        final [hero, habit, tasks] = [
          card('Latest game'),
          card(focus),
          card(queue),
        ];
        expect((hero.left, hero.width), (left, cardWidth), reason: '$width');
        expect(habit.left, left, reason: '$width');
        expect(habit.top - hero.bottom, Space.md);
        if (cardWidth >= 860) {
          // Side by side: the same height, the habit the wider one.
          expect((tasks.top, tasks.bottom), (habit.top, habit.bottom));
          expect(tasks.right, hero.right, reason: '$width');
          expect(tasks.left, greaterThan(habit.right));
          expect(
            habit.width / (habit.width + tasks.width),
            closeTo(0.58, 0.005),
          );
        } else {
          expect((habit.width, tasks.width), (cardWidth, cardWidth));
          expect(tasks.left, left);
          expect(tasks.top - habit.bottom, Space.md);
        }
        app.s.go(insightsTab);
        await rest(tester);
        final sections = find.byType(InsightsSection);
        final widest = [
          for (var i = 0; i < sections.evaluate().length; i++)
            tester.getRect(sections.at(i)),
        ].reduce((a, b) => a.width >= b.width ? a : b);
        expect((widest.left, widest.width), (left, cardWidth));
        app.s.go(todayTab);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('a game not analysed yet is analysed when opened', (
      tester,
    ) async {
      final app = await open(tester, games: [dated('new', '2026.12.01')]);
      expect(find.textContaining('Not analysed yet'), findsOneWidget);
      var started = false;
      app.s.analysis.addListener(
        () => started = started || app.s.analysis.reviewing,
      );
      await tester.tap(find.text('Review game'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(app.s.analysis.savedId, 'new');
      expect(started, isTrue);
    });

    testWidgets('a game picked in Games opens in Analyze and is analysed', (
      tester,
    ) async {
      final app = await open(tester, games: [dated('new', '2026.12.01')]);
      await tester.tap(find.text('Games'));
      await tester.pump();
      var starts = 0, was = false;
      app.s.analysis.addListener(() {
        final now = app.s.analysis.reviewing;
        if (now && !was) starts++;
        was = now;
      });
      await tester.tap(find.byType(ListTile).last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(app.s.tab.value, analyzeTab);
      expect(app.s.analysis.savedId, 'new');
      expect(starts, 1);
      await tester.tap(find.text('Back to Games'));
      await tester.pump();
      expect(app.s.tab.value, gamesTab);
      // Going to Analyze by its own tab leaves nothing to go back to.
      await tester.tap(find.text('Analyze'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(app.s.analysis.savedId, 'new');
      expect(find.textContaining('Back to'), findsNothing);
    });

    testWidgets('a game opened from a notification replaces a puzzle board', (
      tester,
    ) async {
      final app = await open(tester, games: tenGames);
      app.s.openTraining();
      app.s.analysePuzzle(
        ChessGame.fromPgn('1. e4 e5 *'),
        orientation: Side.white,
      );
      await tester.pump();
      app.s.review(app.s.store.byId('r9')!);
      await tester.pump(const Duration(milliseconds: 300));
      expect(app.s.puzzleBoard.value, isNull);
      expect(app.s.tab.value, analyzeTab);
      expect(app.s.analysis.savedId, 'r9');
    });

    testWidgets('pins the suggested habit, marks the game and drills five', (
      tester,
    ) async {
      final app = await open(tester, games: tenGames);
      expect(find.text('Suggested habit to work on'), findsOneWidget);
      expect(find.text('Last 10 games (10 of 10)'), findsOneWidget);
      await tester.tap(find.text('Pin this habit'));
      await settle(tester, () => app.s.focus!.active != null);
      expect(find.text('Your focus habit'), findsOneWidget);
      expect(find.text('At focus start'), findsOneWidget);
      expect(find.text('When pinned'), findsNothing);
      await tester.tap(find.text('Do 5 habit drills'));
      await rest(tester);
      expect(find.byType(HabitDrillScreen), findsOneWidget);
      expect(find.textContaining('Position 1 of 5'), findsOneWidget);
    });

    final drillButton = find.textContaining(RegExp(r'^Do \d+ habit drill'));

    testWidgets('the habit card counts what is left and follows drills', (
      tester,
    ) async {
      final app = await open(
        tester,
        games: tenGames,
        practised: (b, l) async {
          await b.addHabit(l[0]);
          await b.addHabit(l[1], clean: true);
          b.retire(l[2]);
        },
      );
      expect(find.text('1 to retry · 7 new · 1 resting · 1 known'), findsOne);
      expect(find.text('Do 5 habit drills'), findsOne);
      // Results show at once, without leaving the screen.
      final b = app.s.training.blunders!;
      await tester.runAsync(() async {
        for (final p in spots(tenGames).skip(3).take(6)) {
          await b.addHabit(p, clean: true);
        }
      });
      await tester.pump();
      expect(find.text('1 to retry · 1 new · 7 resting · 1 known'), findsOne);
      expect(find.text('Do 2 habit drills'), findsOne);
      // Only games count for the habit itself.
      expect(find.text('Last 10 games (10 of 10)'), findsOne);
    });

    testWidgets('caught up: says when, and still lets you practise', (
      tester,
    ) async {
      await open(
        tester,
        games: tenGames,
        practised: (b, l) async {
          for (final p in l) {
            await b.addHabit(p, clean: true);
          }
        },
      );
      final back = DateTime.now().add(const Duration(days: 7));
      expect(
        find.text('All caught up · next one ${shortDate(back)}'),
        findsOne,
      );
      expect(drillButton, findsNothing);
      await tester.tap(find.text('Practise anyway'));
      await rest(tester);
      expect(find.textContaining('Position 1 of 5'), findsOne);
    });

    testWidgets('all known: waits for new games', (tester) async {
      await open(
        tester,
        games: tenGames,
        practised: (b, l) async => l.forEach(b.retire),
      );
      expect(find.text('All caught up until your next games'), findsOne);
      expect(drillButton, findsNothing);
      expect(find.text('Practise anyway'), findsNothing);
    });

    testWidgets('I know this in a drill moves on and can be undone', (
      tester,
    ) async {
      final app = await open(tester, games: tenGames);
      final b = app.s.training.blunders!;
      await tester.tap(find.text('Do 5 habit drills'));
      await rest(tester);
      await tester.tap(find.text('I know this'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Position 2 of 5'), findsOne);
      final first = spots(tenGames).last; // the newest game
      expect(b.byId(first.blunderId)!.retired, isTrue);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(b.byId(first.blunderId), isNull);
    });

    testWidgets('the blunder bar follows a drill of a shared position', (
      tester,
    ) async {
      final app = await open(
        tester,
        games: tenGames,
        practised: (b, l) async {
          for (final p in l) {
            b.addMistake(p); // ten blunders, all due
          }
        },
      );
      final b = app.s.training.blunders!;
      Finder line(String text) => find.descendant(
        of: find
            .ancestor(
              of: find.text('Your blunders'),
              matching: find.byType(Row),
            )
            .first,
        matching: find.text(text),
      );
      expect(line('0 of 10 solved today'), findsOne);
      final l = spots(tenGames);
      await tester.runAsync(() => b.addHabit(l[0], clean: true));
      await tester.pump();
      expect(line('1 of 10 solved today'), findsOne);
      // Known, not solved: the queue is one shorter.
      b.retire(l[1]);
      await tester.pump();
      expect(line('1 of 9 solved today'), findsOne);
      for (final p in l.skip(2)) {
        b.retire(p);
      }
      await tester.pump();
      expect(line('Done for today'), findsOne);
      expect(line('1/1'), findsOne);
      b.retire(l[0]);
      await tester.pump();
      expect(line('Done for today'), findsOne);
      expect(line('1/1'), findsOne);
      expect(tester.takeException(), isNull);
    });

    testWidgets('caps the blunders and starts them', (tester) async {
      final app = await open(tester, games: tenGames, mistakes: 200);
      expect(find.text('0 of 12 solved today'), findsOneWidget);
      expect(find.textContaining('Opening:'), findsNothing);
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(app.s.tab.value, trainingTab);
      expect(app.s.training.page.value, TrainingPage.blunders);
      expect(app.s.training.session!.kind, SessionKind.blunder);
      expect(app.s.training.session!.total, 12);
      // "I know this" goes on to the next one.
      final t = app.s.training, first = t.session!.puzzle.id;
      await tester.runAsync(
        () => t.catalogue.load(starterCsv: '', genreCsv: ''),
      );
      final know = find.text('I know this');
      await settle(tester, () => know.evaluate().isNotEmpty);
      await tester.tap(know);
      await tester.pump(const Duration(milliseconds: 400));
      expect(t.blunders!.byId(first)!.retired, isTrue);
      expect(t.session!.puzzle.id, isNot(first));
      t.closeSession();
    });

    /// The checklist line called [title], with the bar under it once done.
    Finder task(String title) => find
        .ancestor(of: find.text(title), matching: find.byType(Padding))
        .first;
    Finder inTask(String title, Finder f) =>
        find.descendant(of: task(title), matching: f);
    PlyComparisonBar barOf(WidgetTester tester, String title) =>
        tester.widget(inTask(title, find.byType(PlyComparisonBar)));

    for (final (name, mistakes, solved, detail, fraction, action) in [
      ('not started', 40, 0, '0 of 12 solved today', 0.0, 'Start'),
      ('half done', 40, 6, '6 of 12 solved today', 0.5, 'Continue'),
      ('a short queue', 4, 1, '1 of 4 solved today', 0.25, 'Continue'),
      ('done', 40, 12, 'Done for today', 1.0, null),
    ]) {
      testWidgets('blunder progress: $name', (tester) async {
        await open(tester, games: tenGames, mistakes: mistakes, solved: solved);
        const title = 'Your blunders';
        expect(inTask(title, find.text(detail)), findsOneWidget);
        expect(barOf(tester, title).fraction, fraction);
        expect(
          inTask(
            title,
            find.byIcon(
              action == null
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
            ),
          ),
          findsOneWidget,
        );
        final button = inTask(title, find.byType(OutlinedButton));
        if (action == null) {
          expect(button, findsNothing);
          expect(inTask(title, find.text('12/12')), findsOneWidget);
          // The bar is a quiet green and runs the whole width of the line.
          final bar = inTask(title, find.byType(PlyComparisonBar));
          final color = barOf(tester, title).color;
          expect(color.g, greaterThan(color.r));
          expect(color.a, closeTo(0.5, 0.01));
          final check = inTask(title, find.byIcon(Icons.check_circle));
          expect(tester.getRect(bar).left, tester.getRect(check).left);
          expect(
            tester.getRect(bar).right,
            moreOrLessEquals(
              tester.getRect(inTask(title, find.byType(PlyPill))).right,
            ),
          );
        } else {
          expect(
            find.descendant(of: button, matching: find.text(action)),
            findsOneWidget,
          );
        }
      });
    }

    testWidgets('no bar when no blunder was due today', (tester) async {
      await open(tester, games: tenGames, mistakes: 5, dueInDays: 2);
      const title = 'Your blunders';
      expect(inTask(title, find.text('Nothing due today.')), findsOneWidget);
      expect(inTask(title, find.byType(PlyComparisonBar)), findsNothing);
      expect(inTask(title, find.byIcon(Icons.check_circle)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final solved in [0, 6]) {
      testWidgets('the training bars line up with $solved solved', (t) async {
        for (final size in [const Size(1400, 1000), const Size(360, 1600)]) {
          await open(
            t,
            games: tenGames,
            mistakes: 40,
            solved: solved,
            collection: true,
            size: size,
          );
          final [a, b] = [
            for (final title in ['Your blunders', 'Woodpecker cycle 1'])
              t.getRect(inTask(title, find.byType(PlyComparisonBar))),
          ];
          expect((a.left, a.width, a.height), (b.left, b.width, b.height));
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('both training bars look the same, also without motion', (
      tester,
    ) async {
      await open(
        tester,
        games: tenGames,
        mistakes: 40,
        solved: 6,
        collection: true,
        calm: true,
      );
      const titles = ['Your blunders', 'Woodpecker cycle 1'];
      final [mine, woodpecker] = [for (final t in titles) barOf(tester, t)];
      expect(mine.color, woodpecker.color);
      Rect rect(String t) =>
          tester.getRect(inTask(t, find.byType(PlyComparisonBar)));
      expect(rect(titles[0]).height, rect(titles[1]).height);
      expect(rect(titles[0]).left, rect(titles[1]).left);
      double gap(String t, String detail) =>
          rect(t).top - tester.getBottomLeft(inTask(t, find.text(detail))).dy;
      expect(
        gap(titles[0], '6 of 12 solved today'),
        gap(titles[1], '0 of 50 puzzles · 15 for today'),
      );
      expect(chartMotion(tester.element(task(titles[0]))), Duration.zero);
    });

    testWidgets('continues the Woodpecker cycle where it stopped', (
      tester,
    ) async {
      final app = await open(tester, games: tenGames, collection: true);
      expect(find.text('0 of 50 puzzles · 15 for today'), findsOneWidget);
      expect(find.text('About 8 min'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(app.s.tab.value, trainingTab);
      expect(app.s.training.session!.kind, SessionKind.collection);
      app.s.training.closeSession();
    });

    testWidgets('five sections; the rest is under More and the gear', (
      tester,
    ) async {
      final app = await open(tester);
      expect(
        [for (final n in navSections) n.label],
        ['Today', 'Analyze', 'Train', 'Insights', 'Games'],
      );
      for (final n in [...navSections, navMore]) {
        expect(find.text(n.label), findsWidgets);
      }
      for (final old in ['History', 'Library', 'Board']) {
        expect(find.text(old), findsNothing);
      }
      await tester.tap(find.byTooltip('Settings'));
      await tester.pump();
      expect(app.s.tab.value, settingsTab);
      await tester.tap(find.text('Games'));
      await tester.pump();
      expect(find.text('Player database'), findsOneWidget);
      expect(find.text('Open a PGN study'), findsOneWidget);
      expect(find.text('Import'), findsOneWidget);
      expect(find.text('Analysis board'), findsNothing);
      await tester.tap(find.text('Analyze'));
      await tester.pump();
      expect(app.s.tab.value, analyzeTab);
      await tester.pump(const Duration(milliseconds: 300));
    });

    for (final size in const [Size(1400, 700), Size(420, 700)]) {
      testWidgets('Import stays above the games at ${size.width}', (
        tester,
      ) async {
        final app = await open(tester, games: tenGames, size: size);
        app.s.go(gamesTab);
        await rest(tester);
        final button = tester.getRect(find.text('Import'));
        for (final tile in find.byType(ListTile).evaluate()) {
          final row = tester.getRect(find.byWidget(tile.widget));
          expect(row.overlaps(button), isFalse);
        }
        await tester.tap(find.text('Import'));
        await rest(tester);
        expect(find.byType(BottomSheet), findsOneWidget);
      });
    }

    testWidgets('Settings opens the analysis settings', (tester) async {
      final app = await open(tester, size: const Size(1400, 2700));
      app.s.go(settingsTab);
      await rest(tester);
      await tester.tap(find.text('Depth, lines, time limit and arrows'));
      await rest(tester);
      expect(find.text('Number of Lines'), findsOneWidget);
    });

    testWidgets('a narrow window has the same sections along the bottom', (
      tester,
    ) async {
      final app = await open(
        tester,
        games: tenGames,
        mistakes: 3,
        size: const Size(360, 800),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationDestination), findsNWidgets(6));
      await tester.tap(find.text('Analyze'));
      await rest(tester);
      expect(app.s.tab.value, analyzeTab);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('More'));
      await rest(tester);
      await tester.tap(find.text('Library'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(app.s.tab.value, libraryTab);
      app.s.go(gamesTab);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byTooltip('More ways to open games'));
      await rest(tester);
      expect(find.text('Player database'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // Pictures to look at, in both themes: set PLY_TODAY_DIR.
    final out = Platform.environment['PLY_TODAY_DIR'];
    for (final theme in [ThemeMode.dark, ThemeMode.light]) {
      testWidgets('picture ${theme.name}', skip: out == null, (tester) async {
        Future<void> shot(String name) => tester.runAsync(() async {
          final b =
              shotKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await b.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(out!).createSync(recursive: true);
          File('$out/${name}_${theme.name}.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        await open(tester, theme: theme);
        await rest(tester);
        await shot('new');
        await tester.pumpWidget(const SizedBox());
        var app = await open(
          tester,
          theme: theme,
          games: tenGames,
          mistakes: 200,
          collection: true,
        );
        await rest(tester);
        await shot('suggested');
        for (final solved in [6, 12]) {
          await tester.pumpWidget(const SizedBox());
          await open(
            tester,
            theme: theme,
            games: tenGames,
            mistakes: 200,
            solved: solved,
            collection: true,
          );
          await rest(tester);
          await shot('blunders_$solved');
        }
        for (final (name, use)
            in <(String, void Function(BlunderStore, List<HabitPosition>))>[
              (
                'mixed',
                (b, l) {
                  b.addHabit(l[0]);
                  b.addHabit(l[1]);
                  for (final p in l.skip(2).take(3)) {
                    b.addHabit(p, clean: true);
                  }
                },
              ),
              (
                'caught_up',
                (b, l) {
                  for (final p in l) {
                    b.addHabit(p, clean: true);
                  }
                },
              ),
              ('all_known', (b, l) => l.forEach(b.retire)),
            ]) {
          await tester.pumpWidget(const SizedBox());
          await open(
            tester,
            theme: theme,
            games: tenGames,
            mistakes: 40,
            solved: 6,
            collection: true,
            practised: (b, l) async => use(b, l),
          );
          await rest(tester);
          await shot('deck_$name');
          if (name == 'mixed') {
            await tester.tap(drillButton);
            await rest(tester);
            await shot('deck_drill');
            await tester.pageBack();
            await rest(tester);
          }
        }
        await tester.pumpWidget(const SizedBox());
        app = await open(
          tester,
          theme: theme,
          games: tenGames,
          mistakes: 200,
          collection: true,
        );
        await rest(tester);
        await tester.tap(find.text('Pin this habit'));
        await settle(tester, () => app.s.focus!.active != null);
        await tester.tap(find.text('More'));
        await rest(tester);
        await shot('pinned_more');
        await tester.tapAt(const Offset(1300, 900));
        app.s.go(gamesTab);
        await rest(tester);
        await shot('games');
        app.s.review(app.s.store.byId('r9')!);
        await rest(tester);
        await shot('analyze');
        tester.view.physicalSize = const Size(1000, 640);
        await rest(tester);
        await shot('analyze_small');
        // The smallest window on Windows, then a phone.
        tester.view.physicalSize = const Size(900, 600);
        await rest(tester);
        await shot('min_analyze');
        tester.view.physicalSize = const Size(360, 800);
        await rest(tester);
        await shot('narrow_analyze');
        app.s.go(todayTab);
        await rest(tester);
        await shot('narrow');
      });
    }
  });
}
