import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/bulk_review.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/insights_screen.dart';
import 'package:ply/ui/services.dart';

import 'bulk_spy.dart';
import 'insights_test.dart' show scholarsMate;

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

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_ins_setup'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<(SpyReviewer, Settings, GameStore)> open(
    WidgetTester tester, {
    int reviewed = 0,
    Profile? profile,
  }) async {
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = EngineService();
    await tester.runAsync(() async {
      if (profile != null) {
        await settings.useProfile(profile.site, profile.username);
      }
      await store.addAll([
        for (var i = 0; i < reviewed; i++) scholarsMate('$i'),
      ]);
    });
    final spy = SpyReviewer(store);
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
        training: TrainingController(
          catalogue: PuzzleCatalogue(dir),
          store: TrainingStore(dir),
        ),
        tab: ValueNotifier(3),
        bulk: spy,
        child: const MaterialApp(home: Scaffold(body: InsightsScreen())),
      ),
    );
    await tester.pump();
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
    await tester.enterText(find.byType(TextField), 'Ann');
    await tester.tap(find.text('50 games'));
    await tester.pump();
    await tester.tap(find.text('Start'));
    await settle(tester, () => spy.calls.isNotEmpty);
    expect(spy.calls, [(ChessSite.lichess, 'Ann', 50)]);
    expect(settings.profile?.username, 'Ann');
    expect(settings.saveHistory, isTrue);
  });

  testWidgets('a bad username is explained and nothing starts', (tester) async {
    final (spy, _, _) = await open(tester);
    await tester.enterText(find.byType(TextField), 'a b');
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

  testWidgets('with enough reviewed games the report shows and Update is offered', (
    tester,
  ) async {
    // The report's stat tiles overflow in the test font (Ahem): not what is
    // being tested here.
    final onError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.exceptionAsString().contains('overflowed')) onError!(d);
    };
    addTearDown(() => FlutterError.onError = onError);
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
  });
}
