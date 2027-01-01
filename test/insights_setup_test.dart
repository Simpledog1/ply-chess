import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'no_engine.dart';

import 'package:ply/analysis/bulk_review.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/recommender.dart' show CollectionPlan;
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/insights_screen.dart';
import 'package:ply/ui/services.dart';

import 'bulk_spy.dart';
import 'insights_test.dart' show scholarsMate;
import 'training_test.dart' show attempt;

/// Lets real file writes finish (they ignore fake time) until [done].
Future<void> settle(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump();
}

/// The report's stat tiles overflow in the test font (Ahem): not what these
/// tests are about.
void ignoreOverflow() {
  final onError = FlutterError.onError;
  FlutterError.onError = (d) {
    if (!d.exceptionAsString().contains('overflowed')) onError!(d);
  };
  addTearDown(() => FlutterError.onError = onError);
}

void main() {
  late Directory dir;
  late ValueNotifier<int> tab;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_ins_setup'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<(SpyReviewer, Settings, GameStore)> open(
    WidgetTester tester, {
    int reviewed = 0,
    Profile? profile,
    TrainingController? training,
  }) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = noEngine();
    await tester.runAsync(() async {
      if (profile != null) {
        await settings.useProfile(profile.site, profile.username);
      }
      await store.addAll([
        for (var i = 0; i < reviewed; i++) scholarsMate('$i'),
      ]);
    });
    final spy = SpyReviewer(store);
    tab = ValueNotifier(3);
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
        training:
            training ??
            TrainingController(
              catalogue: PuzzleCatalogue(dir),
              store: TrainingStore(dir),
            ),
        tab: tab,
        bulk: spy,
        child: const MaterialApp(home: Scaffold(body: InsightsScreen())),
      ),
    );
    // The report is built in short slices: let them all run.
    for (var i = 0; i <= reviewed; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    return (spy, settings, store);
  }

  testWidgets('empty Insights shows the set-up card', (tester) async {
    await open(tester);
    expect(find.text('Set up Insights'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('100 games'), findsOneWidget);
  });

  testWidgets('the username is prefilled from the remembered profile', (
    tester,
  ) async {
    await open(
      tester,
      profile: Profile(site: ChessSite.lichess, username: 'Ann'),
    );
    expect(find.widgetWithText(TextField, 'Ann'), findsOneWidget);
  });

  testWidgets('Start remembers the account and starts the chosen count', (
    tester,
  ) async {
    final (spy, settings, _) = await open(tester);
    await tester.tap(find.text('Lichess'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Ann');
    await tester.tap(find.text('50 games'));
    await tester.pump();
    await tester.tap(find.text('Start'));
    await settle(tester, () => spy.calls.isNotEmpty);
    expect(spy.calls, [(ChessSite.lichess, 'Ann', 50)]);
    expect(settings.profile?.username, 'Ann');
    expect(settings.saveHistory, isTrue);
  });

  testWidgets('a typed number of games is used and remembered', (tester) async {
    final (spy, settings, _) = await open(
      tester,
      profile: Profile(site: ChessSite.lichess, username: 'Ann'),
    );
    await tester.enterText(find.byKey(const ValueKey('custom-games')), '7');
    await tester.tap(find.text('Start'));
    await settle(tester, () => spy.calls.isNotEmpty);
    expect(spy.calls, [(ChessSite.lichess, 'Ann', 7)]);
    expect(settings.insightsGames, 7);
  });

  testWidgets('a bad username is explained and nothing starts', (tester) async {
    final (spy, _, _) = await open(tester);
    await tester.enterText(find.byType(TextField).first, 'a b');
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.textContaining('Usernames use'), findsOneWidget);
    expect(spy.calls, isEmpty);
  });

  testWidgets('progress and Stop are shown while it runs', (tester) async {
    final (spy, _, _) = await open(tester);
    spy.show(BulkPhase.reviewing, total: 10, reviewed: 3);
    await tester.pump();
    expect(find.text('Reviewing game 4 of 10'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    expect(spy.stops, 1);
  });

  testWidgets('a failure shows its message and Retry starts again', (
    tester,
  ) async {
    final (spy, _, _) = await open(
      tester,
      profile: Profile(site: ChessSite.lichess, username: 'Ann'),
    );
    spy.show(BulkPhase.failed, note: 'No games found for Ann.');
    await tester.pump();
    expect(find.text('No games found for Ann.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await settle(tester, () => spy.calls.isNotEmpty);
    expect(spy.calls, hasLength(1));
  });

  testWidgets(
    'with enough reviewed games the report shows and Update is offered',
    (tester) async {
      ignoreOverflow();
      final (spy, _, _) = await open(
        tester,
        reviewed: 5,
        profile: Profile(site: ChessSite.lichess, username: 'Ann'),
      );
      expect(find.text('Set up Insights'), findsNothing);
      expect(find.textContaining('Based on Lichess · Ann'), findsOneWidget);
      await tester.tap(find.text('Update'));
      await settle(tester, () => spy.calls.isNotEmpty);
      expect(spy.calls, [(ChessSite.lichess, 'Ann', 100)]);
    },
  );

  group('Train this', () {
    Future<TrainingController> trained(
      WidgetTester tester, {
      required bool profile,
    }) async {
      // Built in real time: its save queue must not live in fake time.
      late TrainingController c;
      await tester.runAsync(() async {
        final catalogue = PuzzleCatalogue(dir);
        c = TrainingController(catalogue: catalogue, store: TrainingStore(dir));
        await catalogue.load(
          starterCsv: File('assets/puzzles/lichess_starter.csv')
              .readAsStringSync(),
        );
        if (profile) {
          await c.createProfile(source: RatingSource.lichess, rating: 1500);
          await c.skipCalibration();
        }
      });
      return c;
    }

    testWidgets('a recurring weakness opens the builder pre-filled', (
      tester,
    ) async {
      ignoreOverflow();
      final c = await trained(tester, profile: true);
      await open(
        tester,
        reviewed: 40,
        training: c,
        profile: Profile(site: ChessSite.lichess, username: 'Ann'),
      );
      await tester.ensureVisible(find.text('Train this'));
      await tester.tap(find.text('Train this'));
      await tester.pumpAndSettle();
      expect(find.text('Custom collection'), findsWidgets);
      expect(
        tester
            .widget<FilterChip>(
              find.widgetWithText(FilterChip, 'Defensive move'),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('custom-size')))
            .controller!
            .text,
        '50',
      );
    });

    testWidgets('a collection already open does not stop a new one', (
      tester,
    ) async {
      ignoreOverflow();
      final c = await trained(tester, profile: true);
      await tester.runAsync(
        () =>
            c.createCollection(c.planCollection(50, seed: 1) as CollectionPlan),
      );
      expect(c.active, isNotNull);
      await open(
        tester,
        reviewed: 40,
        training: c,
        profile: Profile(site: ChessSite.lichess, username: 'Ann'),
      );
      await tester.ensureVisible(find.text('Train this'));
      await tester.tap(find.text('Train this'));
      await tester.pumpAndSettle();
      expect(find.text('Custom collection'), findsWidgets);
    });

    testWidgets('puzzle results show beside the weaknesses of the games, and '
        'both steer the next collection', (tester) async {
      ignoreOverflow();
      final c = await trained(tester, profile: true);
      final all = c.catalogue.all;
      final forks = all.where((p) => p.themes.contains('fork'));
      final others = all.where((p) => !p.themes.contains('fork'));
      c.profile!.calibration.addAll([
        for (final p in forks.take(10)) attempt(p, solved: false),
        for (final p in others.take(20)) attempt(p),
      ]);
      await open(
        tester,
        reviewed: 40,
        training: c,
        profile: Profile(site: ChessSite.lichess, username: 'Ann'),
      );
      await tester.scrollUntilVisible(
        find.byTooltip('Train fork'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Puzzle themes'), findsOneWidget);
      expect(find.text('20 of 30 puzzles solved first try (67%)'), findsOne);
      expect(find.text('Weak'), findsWidgets);
      expect(find.textContaining('In puzzles: '), findsWidgets);

      expect(c.gameWeaknesses, ['Defence']);
      final next = c.planCollection(50, seed: 1) as CollectionPlan;
      expect(next.targetThemes, containsAll(['fork', 'defensiveMove']));

      await tester.ensureVisible(find.byTooltip('Train fork'));
      await tester.tap(find.byTooltip('Train fork'));
      await tester.pumpAndSettle();
      bool on(String chip) => tester
          .widget<FilterChip>(find.widgetWithText(FilterChip, chip))
          .selected;
      expect(on('Fork'), isTrue);
      expect(on('Pin'), isFalse);
    });

    testWidgets('no puzzle section before the first puzzle', (tester) async {
      ignoreOverflow();
      await open(tester, reviewed: 5);
      expect(find.text('Puzzle themes'), findsNothing);
    });

    testWidgets('only recurring weaknesses offer Train this', (tester) async {
      ignoreOverflow();
      final c = await trained(tester, profile: true);
      await open(tester, reviewed: 5, training: c);
      expect(find.text('Train this'), findsNothing);
    });

    testWidgets('without a training profile it explains and goes to Training', (
      tester,
    ) async {
      ignoreOverflow();
      final c = await trained(tester, profile: false);
      await open(
        tester,
        reviewed: 40,
        training: c,
        profile: Profile(site: ChessSite.lichess, username: 'Ann'),
      );
      await tester.ensureVisible(find.text('Train this'));
      await tester.tap(find.text('Train this'));
      await tester.pump();
      expect(
        find.textContaining('Set up Puzzle Training first'),
        findsOneWidget,
      );
      expect(tab.value, 1);
    });
  });
}
