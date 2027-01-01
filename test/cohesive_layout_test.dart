// Today, Puzzle Training (set-up and collection builder) and Insights as one
// set of screens: two columns on a desktop, one when narrow or with large
// text, one scale for bars that are compared, and text that reads in both
// themes.
//
// Pictures of all of them, whole pages, for a look at the layout:
//   PLY_COHESIVE_DIR=build/renders flutter test test/cohesive_layout_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/bulk_review.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/analysis/habit_copy.dart' show pct;
import 'package:ply/analysis/habits.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/ply_data_viz.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/theme/widgets.dart';
import 'package:ply/training/blunder_store.dart';
import 'package:ply/training/focus_store.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/remediation.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart' show precachePieces;
import 'package:ply/ui/insights_charts.dart' show MiniBoard, PositionCard;
import 'package:ply/ui/insights_parts.dart';
import 'package:ply/ui/services.dart';

import 'blunder_test.dart' show saveMistakes;
import 'bulk_spy.dart';
import 'habits_test.dart' show fake, fromFen;
import 'insights_flow_test.dart' show reflexGame;
import 'insights_setup_test.dart' show settle;
import 'insights_test.dart' show scholarsMate;
import 'light_screens_test.dart' show lowContrast;
import 'no_engine.dart';
import 'real_fonts.dart';
import 'today_test.dart' show rest;
import 'training_test.dart' show attempt, plan;

/// A lost or drawn game where White misses mate in one, each at its own move
/// number so that no two are the same position.
SavedGame mateMissed(int i) {
  final g = fromFen(
    'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 3 ${3 + i}',
    '${3 + i}... Nf6 ${4 + i}. d3 Nxh5',
  );
  PositionAnalysis at(Eval e, String? best) =>
      PositionAnalysis(eval: e, depth: 12, bestMove: best);
  return SavedGame(
    id: 'm$i',
    pgn: g.withHeaders({
      ...g.headers,
      'White': 'Ann',
      'Black': 'rival_$i',
      'Result': i == 1 ? '1/2-1/2' : '0-1',
      'TimeControl': '600',
      'UTCDate': '2026.12.${(i + 1).toString().padLeft(2, '0')}',
      'UTCTime': '10:00:00',
    }).toPgn(),
    addedAt: DateTime(2026, 12, 20, 0, i),
    myColor: Side.white,
    review: GameReview(
      depth: 12,
      engine: 't',
      moves: [for (final p in g.plies) p.uci],
      positions: [
        at(const Eval.cp(20), 'g7g6'),
        at(const Eval.mate(1, whiteMates: true), 'h5f7'),
        at(const Eval.cp(-900), 'f6h5'),
        at(const Eval.cp(-900), 'g1f3'),
      ],
    ),
  );
}

/// Ann releases the tension early in the game [i], or only when [hit].
SavedGame quiet(int i, {required bool hit, String? date, bool lost = false}) {
  final g = reflexGame(i);
  final headers = {
    ...g.game.headers,
    'TimeControl': '300+3',
    'UTCDate': date ?? '2026.11.${(i + 1).toString().padLeft(2, '0')}',
    if (lost) 'Result': '0-1',
  };
  final game = g.game.withHeaders(headers);
  return SavedGame(
    id: g.id,
    pgn: game.toPgn(),
    addedAt: DateTime(2026, 12, date == null ? 1 : 25, 0, i),
    myColor: Side.white,
    review: hit ? g.review : fake(game, [for (var k = 0; k < 10; k++) 30]),
  );
}

/// Ann overlooks the mate in one in an opening she plays often.
SavedGame mated(int i) {
  final g = scholarsMate('$i');
  final game = g.game.withHeaders({
    ...g.game.headers,
    'Opening': i.isEven ? "Bishop's Opening" : 'Wayward Queen Attack',
    'White': 'mate_$i',
    'Black': 'Ann',
    'Result': i % 5 == 0 ? '0-1' : '1-0',
    'UTCDate': '2026.10.${(i + 1).toString().padLeft(2, '0')}',
    'UTCTime': '10:00:00',
  });
  return SavedGame(
    id: 's$i',
    pgn: game.toPgn(),
    addedAt: DateTime(2026, 11, 1, 0, i),
    myColor: Side.black,
    review: g.review,
  );
}

/// A long game in which Ann can punish [gifts] errors, lets the first [missed]
/// of them go, and goes wrong in [slips] of the other moves while better.
SavedGame gifts(int i, {int gifts = 2, int missed = 0, int slips = 0}) {
  final cp = <int>[], best = <int, String>{};
  for (var k = 0; k < gifts; k++) {
    final miss = k < missed;
    // An even position, Black errs, and White punishes it or does not.
    cp.addAll([0, 0, 200, miss ? 0 : 200]);
    best[cp.length - 3] = 'd7d5';
    if (miss) best[cp.length - 2] = 'd2d4';
    // Then White stays better for three moves, or slips.
    for (var n = 0; n < 3 && !miss; n++) {
      final slip = n == 2 && k >= gifts - slips;
      cp.addAll([200, slip ? 0 : 200]);
      if (slip) best[cp.length - 2] = 'd2d4';
    }
  }
  cp.add(0);
  const shuffle = ['Nf3', 'Nf6', 'Ng1', 'Ng8'];
  final moves = [
    for (var k = 0; k < cp.length - 1; k++)
      '${k.isEven ? '${k ~/ 2 + 1}. ' : ''}${shuffle[k % 4]}',
  ].join(' ');
  final date = DateTime(2026, 12, 1).add(Duration(days: i));
  final g = ChessGame.fromPgn('''
[White "Ann"]
[Black "rival_$i"]
[Result "0-1"]
[TimeControl "600"]
[UTCDate "${date.year}.${date.month}.${date.day.toString().padLeft(2, '0')}"]

$moves 0-1''');
  return SavedGame(
    id: 'g$i',
    pgn: g.toPgn(),
    addedAt: date,
    myColor: Side.white,
    review: fake(g, cp, best: best),
  );
}

/// Twenty games with a habit that is rare: 3 of 22 times lately.
final lowRate = [
  for (var i = 0; i < 20; i++)
    gifts(
      i,
      gifts: i % 5 == 0 ? 3 : 2,
      missed: const {1, 3, 4, 6, 8, 12, 15, 18}.contains(i) ? 1 : 0,
      slips: const {2, 7, 9, 11, 14, 17, 19}.contains(i) ? 1 : 0,
    ),
];

/// That habit, as it was when it became the focus: 11 of 50 times.
final lowRateStart = HabitStat(
  habit: HabitId.missedPunish,
  exposed: 50,
  hits: 11,
);

final shotKey = GlobalKey();

void main() {
  late Directory dir;
  late String puzzles;
  setUpAll(() async {
    await loadRealFonts();
    puzzles = File('assets/puzzles/lichess_starter.csv').readAsStringSync();
  });
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_cohesive'));
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A save still finishing: the OS clears the temp folder later.
    }
  });

  final games = [
    for (var i = 0; i < 20; i++) mated(i),
    for (var i = 0; i < 24; i++) quiet(i, hit: i < 12 || i % 6 == 0),
    for (var i = 0; i < 9; i++) mateMissed(i),
    quiet(30, hit: true, lost: true, date: '2026.12.20'),
  ];

  /// The whole app on Today. [themes]: a puzzle history with a weak theme, or
  /// only [seen] forks.
  Future<({Services s, SpyReviewer spy})> open(
    WidgetTester tester, {
    List<SavedGame>? saved,
    int mistakes = 40,
    int solved = 0,
    bool profile = true,
    bool collection = false,
    bool weakForks = false,
    int seen = 0,
    bool pinned = true,
    HabitStat? focusOn,
    Size size = const Size(1400, 1000),
    double scale = 1,
    ThemeMode theme = ThemeMode.dark,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = GameStore(dir);
    final settings = Settings(dir)..themeMode = theme;
    final engine = noEngine();
    saveMistakes(dir, DateTime.now(), [
      for (var i = 0; i < mistakes; i++) (20, i),
    ]);
    late TrainingController training;
    late FocusStore focus;
    await tester.runAsync(() async {
      await precachePieces();
      final catalogue = PuzzleCatalogue(dir);
      await catalogue.load(starterCsv: puzzles);
      training = TrainingController(
        catalogue: catalogue,
        store: TrainingStore(dir),
        blunders: BlunderStore(dir),
      );
      for (final b in training.blunders!.today.take(solved)) {
        await training.blunders!.record(b.puzzle.id, firstTry: true);
      }
      await settings.useProfile(ChessSite.lichess, 'Ann');
      await store.addAll(saved ?? games);
      if (profile) {
        await training.createProfile(
          source: RatingSource.lichess,
          rating: 1500,
        );
        await training.skipCalibration();
        final forks = catalogue.all.where((p) => p.themes.contains('fork'));
        final others = catalogue.all.where((p) => !p.themes.contains('fork'));
        training.profile!.calibration.addAll([
          if (weakForks) ...[
            for (final p in forks.take(10)) attempt(p, solved: false),
            for (final p in others.take(20)) attempt(p),
          ],
          for (final p in forks.take(seen)) attempt(p),
        ]);
        if (collection) await training.createCollection(plan(50));
      }
      focus = FocusStore(dir, () => DateTime.utc(2026, 12, 10));
      if (focusOn != null) await focus.start(focusOn, 20);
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
    for (var i = 0; i <= store.games.length; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    if (pinned && find.text('Pin this habit').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.text('Pin this habit'));
      await tester.tap(find.text('Pin this habit'));
      await settle(tester, () => focus.active != null);
    }
    await rest(tester);
    return (s: s, spy: spy);
  }

  /// The tallest list on the screen in front.
  ScrollPosition? pageList() {
    ScrollPosition? list;
    for (final e in find.byType(Scrollable).hitTestable().evaluate()) {
      final p = ((e as StatefulElement).state as ScrollableState).position;
      if (p.axis == Axis.vertical &&
          p.maxScrollExtent > (list?.maxScrollExtent ?? 0)) {
        list = p;
      }
    }
    return list;
  }

  /// Makes the window tall enough for the whole page.
  Future<void> whole(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      final more = pageList()?.maxScrollExtent ?? 0;
      if (more <= 0) break;
      final v = tester.view.physicalSize;
      tester.view.physicalSize = Size(v.width, v.height + more.ceil());
      await rest(tester);
    }
  }

  Rect section(WidgetTester tester, String title) => tester.getRect(
    find
        .ancestor(of: find.text(title), matching: find.byType(InsightsSection))
        .first,
  );

  // Each screen with two things that make its left and right column.
  final screens =
      <
        String,
        (
          bool,
          void Function(Services),
          Rect Function(WidgetTester),
          Rect Function(WidgetTester),
        )
      >{
        'today': (
          true,
          (s) => s.go(todayTab),
          (t) => section(t, 'Your focus habit'),
          (t) => section(t, 'Today\'s training'),
        ),
        'training_setup': (
          false,
          (s) => s.openTraining(),
          (t) => t.getRect(find.text('How it works')),
          (t) => t.getRect(find.text('Your rating (optional)')),
        ),
        'training_builder': (
          true,
          (s) => s.openTraining(),
          (t) => t.getRect(find.text('Your first collection')),
          (t) => t.getRect(find.text('Cycle 1 summary')),
        ),
        'insights': (
          true,
          (s) => s.go(insightsTab),
          (t) => section(t, 'Puzzle themes'),
          (t) => section(t, 'Openings with repeated early errors'),
        ),
      };

  for (final MapEntry(key: name, value: (profile, show, left, right))
      in screens.entries) {
    testWidgets('$name: two columns on a desktop, one when narrow', (
      tester,
    ) async {
      final app = await open(tester, profile: profile, weakForks: true);
      show(app.s);
      for (final (size, scale, two) in const [
        (Size(1400, 1000), 1.0, true),
        (Size(1920, 1080), 1.0, true),
        (Size(1400, 1000), 1.5, true),
        (Size(1400, 1000), 2.0, false),
        (Size(800, 900), 1.0, false),
        (Size(390, 844), 1.0, false),
        (Size(390, 844), 1.5, false),
        (Size(390, 844), 2.0, false),
      ]) {
        final why = '$name at $size, text $scale';
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await rest(tester);
        await whole(tester);
        expect(tester.takeException(), isNull, reason: why);
        final a = left(tester), b = right(tester);
        if (two) {
          expect(b.left, greaterThan(a.left + 200), reason: why);
          expect((a.top - b.top).abs(), lessThan(8), reason: why);
        } else {
          expect(b.top, greaterThan(a.bottom), reason: why);
        }
      }
    });
  }

  for (final theme in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('all text reads in ${theme.name} mode', (tester) async {
      Future<void> check(String name) async {
        await whole(tester);
        final low = await tester.runAsync(() async {
          final b =
              shotKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await b.toImage();
          final data = await image.toByteData();
          return lowContrast(b, data!.buffer.asUint8List(), image.width);
        });
        expect(low, isEmpty, reason: '$name ${theme.name}');
      }

      var app = await open(
        tester,
        theme: theme,
        solved: 12,
        collection: true,
        weakForks: true,
      );
      await check('today');
      app.s.go(insightsTab);
      app.spy.show(BulkPhase.failed, note: 'Lichess could not be reached.');
      await rest(tester);
      await check('insights');
      await tester.pumpWidget(const SizedBox());
      app = await open(tester, theme: theme, profile: false);
      app.s.openTraining();
      await rest(tester);
      await check('setup');
      await tester.pumpWidget(const SizedBox());
      app = await open(tester, theme: theme, weakForks: true);
      app.s.openTraining();
      await rest(tester);
      await check('builder');
    });
  }

  group('Today', () {
    testWidgets('a rare habit is drawn on a 0–40% scale, with its baseline', (
      tester,
    ) async {
      await open(tester, saved: lowRate, focusOn: lowRateStart);
      expect(find.text('Not punishing blunders'), findsOneWidget);
      final bars = tester
          .widgetList<PlyComparisonBar>(
            find.descendant(
              of: find
                  .ancestor(
                    of: find.text('Your focus habit'),
                    matching: find.byType(InsightsSection),
                  )
                  .first,
              matching: find.byType(PlyComparisonBar),
            ),
          )
          .toList();
      expect([for (final b in bars) b.ceiling], [0.4, 0.4]);
      expect([for (final b in bars) pct(b.fraction)], ['22%', '14%']);
      expect([for (final b in bars) pct(b.marker!)], ['6%', '6%']);
      expect(find.text('Last 10 games (3 of 22)'), findsOneWidget);
      expect(find.text('0–40%'), findsOneWidget);
      expect(find.text('6% other moves'), findsOneWidget);
      expect(find.text('8 pts'), findsOneWidget);
      // The caption keeps to one line, also beside the training.
      for (final scale in [1.0, 1.25, 1.5, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await rest(tester);
        expect(
          tester.getSize(find.text('6% other moves')).height,
          tester.getSize(find.text('0–40%')).height,
          reason: 'text $scale',
        );
      }
    });

    testWidgets('the hero: result, accuracy, key moments, one main button', (
      tester,
    ) async {
      await open(tester);
      final hero = section(tester, 'Latest game');
      expect(find.text('Lost'), findsOneWidget);
      expect(find.textContaining('Focus habit:'), findsNothing);
      final button = find.widgetWithText(FilledButton, 'Review game');
      expect(button, findsOneWidget);
      expect(tester.getRect(button).right, closeTo(hero.right - Space.lg, 8));
      expect(
        tester.getRect(find.text('accuracy')).right,
        lessThan(tester.getRect(button).left),
      );
    });

    testWidgets('a game not analysed yet has no figures', (tester) async {
      final g = ChessGame.fromPgn('[Black "Bo"]\n\n1. e4 e5 *');
      await open(
        tester,
        saved: [
          SavedGame(
            id: 'x',
            pgn: g.toPgn(),
            addedAt: DateTime(2026),
            myColor: Side.white,
          ),
        ],
      );
      expect(find.textContaining('Not analysed yet'), findsOneWidget);
      expect(find.text('accuracy'), findsNothing);
      expect(find.textContaining('key moment'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the status counts what is done, else the time left', (
      tester,
    ) async {
      await open(tester, solved: 6, collection: true);
      expect(find.textContaining(RegExp(r'^About \d+ min$')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await open(tester, solved: 12, collection: true);
      expect(find.text('1 of 2 done'), findsOneWidget);
      expect(find.text('12/12'), findsOneWidget);
    });
  });

  testWidgets('the sizes are equal parts of one rounded bar', (tester) async {
    for (final builder in [false, true]) {
      final app = await open(tester, profile: builder);
      app.s.openTraining();
      for (final (size, scale) in const [
        (Size(1400, 1000), 1.0),
        (Size(1400, 1000), 1.5),
        (Size(1400, 1000), 2.0),
        (Size(390, 844), 1.0),
        (Size(390, 844), 2.0),
      ]) {
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await rest(tester);
        final bar = find.byType(PlySegments<int>);
        final parts = find.descendant(of: bar, matching: find.byType(Material));
        expect(parts, findsNWidgets(3));
        final rects = [for (var i = 0; i < 3; i++) tester.getRect(parts.at(i))];
        for (final r in rects.skip(1)) {
          expect(
            r.height,
            moreOrLessEquals(rects.first.height),
            reason: '$size',
          );
          expect(r.width, moreOrLessEquals(rects.first.width), reason: '$size');
        }
        // Corners around one centre: the frame's are larger by the inset.
        final frame =
            tester
                    .widget<Container>(
                      find
                          .descendant(of: bar, matching: find.byType(Container))
                          .first,
                    )
                    .decoration!
                as BoxDecoration;
        final outer = (frame.borderRadius! as BorderRadius).topLeft.x;
        final part =
            tester.widget<Material>(parts.first).shape!
                as RoundedRectangleBorder;
        final inner = (part.borderRadius as BorderRadius).topLeft.x;
        final inset = rects.first.left - tester.getRect(bar).left;
        expect(inner, moreOrLessEquals(outer - inset));
        expect(outer, inInclusiveRange(12, 16));
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('only the card screens have soft corners', (tester) async {
    final app = await open(tester, collection: true);
    PlyCorners at(Finder f) => PlyCorners.of(tester.element(f.first));
    expect(at(find.text('Latest game')), PlyCorners.soft);
    app.s.go(insightsTab);
    await rest(tester);
    expect(at(find.text('Detected habits')), PlyCorners.soft);
    app.s.openTraining(); // the dashboard of a collection
    await rest(tester);
    expect(at(find.text('Puzzle Training')), PlyCorners.standard);
    app.s.go(gamesTab);
    await rest(tester);
    expect(at(find.text('Import')), PlyCorners.standard);
    app.s.go(settingsTab);
    await rest(tester);
    expect(at(find.text('Settings')), PlyCorners.standard);
  });

  testWidgets('the difficulty has a line of its own on a phone', (
    tester,
  ) async {
    final app = await open(tester, weakForks: true);
    app.s.openTraining();
    for (final (width, own) in [(1400.0, false), (390.0, true)]) {
      tester.view.physicalSize = Size(width, 1000);
      await rest(tester);
      Rect at(String label) => tester.getRect(find.text(label).first);
      final gap = at('General').top - at('Difficulty').bottom;
      expect(gap > 0, own, reason: '$width');
      expect(at('General').top, at('Targeted').top);
    }
  });

  group('Puzzle Training', () {
    /// What the size picker has selected.
    int picked(WidgetTester tester) =>
        tester.widget<PlySegments<int>>(find.byType(PlySegments<int>)).selected;

    testWidgets('set-up: the size changes the plan, and is kept', (
      tester,
    ) async {
      final app = await open(tester, profile: false);
      app.s.openTraining();
      await rest(tester);
      expect(picked(tester), 100);
      expect(find.text('recommended'), findsOneWidget);
      for (final n in [50, 200]) {
        await tester.tap(find.text('$n puzzles'));
        await tester.pump();
        expect(picked(tester), n);
        expect(
          find.textContaining('kiv picks $n puzzles at your level'),
          findsOneWidget,
        );
      }
      await tester.runAsync(() async {
        await tester.tap(find.text('Find my level'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await rest(tester);
      expect(app.s.training.profile!.preferredSize, 200);
      expect(find.text('Find your level'), findsOneWidget);
    });

    testWidgets('builder: sizes, mix and library are the live ones', (
      tester,
    ) async {
      final app = await open(tester, weakForks: true);
      app.s.openTraining();
      await rest(tester);
      final t = app.s.training;
      for (final n in [50, 100, 200]) {
        await tester.tap(find.text('$n puzzles').first);
        await tester.pump();
        expect(picked(tester), n);
        expect(find.text('$n puzzles in all'), findsOneWidget);
        final mix = RegExp(r'^(\d+) general \+ (\d+) targeted$');
        final text = tester.widget<Text>(find.textContaining(mix)).data!;
        final m = mix.firstMatch(text)!;
        final general = int.parse(m[1]!), targeted = int.parse(m[2]!);
        expect(general + targeted, n);
        expect(targeted, greaterThan(0)); // forks are weak
        expect(find.text('$targeted'), findsWidgets);
      }
      final size = t.catalogue.size.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+$)'),
        (_) => ',',
      );
      expect(
        find.text('Library: $size puzzles · 0 downloaded or imported'),
        findsOneWidget,
      );
      expect(find.byTooltip('Training settings'), findsOneWidget);
      expect(find.byTooltip('Download or import puzzles'), findsOneWidget);
    });
  });

  group('Insights', () {
    testWidgets('the three figures go on fewer columns with large text', (
      tester,
    ) async {
      final app = await open(tester);
      app.s.go(insightsTab);
      for (final (size, scale, columns) in const [
        (Size(1400, 1000), 1.0, 3),
        (Size(1400, 1000), 1.5, 3),
        (Size(1400, 1000), 2.0, 2),
        (Size(390, 844), 1.0, 1),
      ]) {
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await rest(tester);
        await whole(tester);
        final cards = [
          for (final t in ['Average accuracy', 'Results', 'Errors per game'])
            section(tester, t),
        ];
        final top = cards.where((r) => r.top == cards.first.top).length;
        expect(top, columns, reason: '$size, text $scale');
        expect(cards.last.right, section(tester, 'Detected habits').right);
        // The title keeps to one line, and the total to the card.
        final title = tester.getRect(find.text('Errors per game'));
        expect(title.height, lessThan(30 * scale));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('a failed update can be retried or closed', (tester) async {
      final app = await open(tester);
      app.s.go(insightsTab);
      await rest(tester);
      const message = 'Lichess could not be reached.';
      app.spy.show(BulkPhase.failed, note: message);
      await tester.pump();
      expect(find.text(message), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(app.spy.calls.single.$2, 'Ann');
      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pump();
      expect(find.text(message), findsNothing);
      expect(find.text('Retry'), findsNothing);
      // The account and its button stay.
      expect(find.text('Update'), findsOneWidget);
    });

    testWidgets('errors per game have a total, weaknesses a button', (
      tester,
    ) async {
      final app = await open(tester);
      app.s.go(insightsTab);
      await rest(tester);
      await whole(tester);
      expect(
        find.textContaining(RegExp(r'\d\.\d total / game'), findRichText: true),
        findsOneWidget,
      );
      final train = find.text('Train this');
      expect(train, findsWidgets);
      // In the row of its weakness, at the edge of the card.
      final card = section(tester, 'Possible weaknesses');
      expect(
        tester.getRect(train.first).right,
        closeTo(card.right - Space.lg, 24),
      );
    });

    testWidgets('the theme nearest to a result shows how near', (tester) async {
      final app = await open(tester, seen: 3);
      app.s.go(insightsTab);
      await rest(tester);
      await whole(tester);
      expect(find.text('No theme has 8 puzzles yet.'), findsOneWidget);
      expect(find.textContaining('3 / 8', findRichText: true), findsOneWidget);
    });

    testWidgets('missed tactics run edge to edge; solved ones are marked', (
      tester,
    ) async {
      final app = await open(tester);
      app.s.go(insightsTab);
      await rest(tester);
      await whole(tester);
      final cards = find.byType(PositionCard);
      expect(cards, findsNWidgets(6));
      final card = section(tester, 'Missed tactics to review');
      final first = tester.getRect(cards.first);
      final last = tester.getRect(cards.at(5));
      expect(first.top, last.top);
      expect(
        first.left - card.left,
        moreOrLessEquals(card.right - last.right, epsilon: 1),
      );
      expect(find.textContaining('vs. rival_'), findsNWidgets(6));
      expect(find.text('Reviewed'), findsNothing);

      // Solved in a drill: the third newest.
      final solved = missedTacticPositions([(app.s.store.byId('m6')!, 1)])
          .single;
      expect(
        solved.fen,
        tester.widget<PositionCard>(cards.at(2)).position!.fen,
      );
      await tester.runAsync(
        () => app.s.training.blunders!.addMistake(solved, clean: true),
      );
      await tester.pump();
      await rest(tester);
      expect(find.text('Reviewed'), findsOneWidget);
      expect(tester.widget<PositionCard>(cards.at(2)).reviewed, isTrue);
      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(
                    of: find.descendant(
                      of: cards.at(2),
                      matching: find.byType(MiniBoard),
                    ),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        lessThan(1),
      );
    });

    testWidgets('bars that are compared share one scale, written out', (
      tester,
    ) async {
      final app = await open(tester);
      app.s.go(insightsTab);
      await rest(tester);
      await whole(tester);
      for (final title in ['Detected habits', 'Possible weaknesses']) {
        final bars = tester.widgetList<PlyComparisonBar>(
          find.descendant(
            of: find
                .ancestor(
                  of: find.text(title),
                  matching: find.byType(InsightsSection),
                )
                .first,
            matching: find.byType(PlyComparisonBar),
          ),
        );
        final ceilings = {for (final b in bars) b.ceiling};
        expect(ceilings, hasLength(1), reason: title);
        expect(find.text(scaleLabel(ceilings.single)), findsWidgets);
      }
    });
  });

  // Pictures to look at: set PLY_COHESIVE_DIR.
  final out = Platform.environment['PLY_COHESIVE_DIR'];
  const views = {
    'desktop': (Size(1400, 900), 1.0),
    'text150': (Size(1400, 900), 1.5),
    'text200': (Size(1400, 900), 2.0),
    'phone': (Size(390, 844), 1.0),
  };
  for (final theme in [ThemeMode.dark, ThemeMode.light]) {
    for (final MapEntry(key: view, value: (size, scale)) in views.entries) {
      testWidgets('pictures ${theme.name} $view', skip: out == null, (
        tester,
      ) async {
        final flavour = theme == ThemeMode.dark ? 'mocha' : 'latte';
        Future<void> shot(String name) async {
          await whole(tester);
          expect(tester.takeException(), isNull, reason: name);
          await tester.runAsync(() async {
            final b =
                shotKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await b.toImage();
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            Directory(out!).createSync(recursive: true);
            File('$out/${name}_${view}_$flavour.png')
                .writeAsBytesSync(data!.buffer.asUint8List());
          });
          tester.view.physicalSize = size;
          await rest(tester);
        }

        Future<({Services s, SpyReviewer spy})> start({
          int solved = 0,
          bool profile = true,
          bool collection = false,
          bool rare = false,
        }) async {
          // Each state starts from an empty folder.
          final old = dir;
          addTearDown(() {
            try {
              old.deleteSync(recursive: true);
            } on FileSystemException {
              // Still in use: the OS clears it later.
            }
          });
          dir = Directory.systemTemp.createTempSync('ply_cohesive');
          await tester.pumpWidget(const SizedBox());
          return open(
            tester,
            theme: theme,
            size: size,
            scale: scale,
            solved: solved,
            profile: profile,
            collection: collection,
            weakForks: true,
            saved: rare ? lowRate : null,
            focusOn: rare ? lowRateStart : null,
          );
        }

        await start(solved: 6, collection: true);
        await shot('today_in_progress');
        await start(solved: 6, collection: true, rare: true);
        await shot('today_low_rate');
        await start(solved: 12, collection: true);
        await shot('today_1_of_2_done');
        var app = await start(profile: false);
        app.s.openTraining();
        await rest(tester);
        await shot('training_setup');
        app = await start();
        app.s.openTraining();
        await rest(tester);
        await shot('training_builder');
        app.s.go(insightsTab);
        await rest(tester);
        await shot('insights');
        app.spy.show(
          BulkPhase.failed,
          note: 'Lichess could not be reached. Check your connection.',
        );
        await rest(tester);
        await shot('insights_error');
      });
    }
  }
}
