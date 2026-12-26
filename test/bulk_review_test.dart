import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/bulk_review.dart';
import 'package:ply/engine/uci.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/storage/game_store.dart';

import 'online_feed_test.dart' show FakeApi, json, lichessGame;
import 'uci_test.dart' show FakeEngine;

void main() {
  late Directory dir;
  late GameStore store;
  late FakeEngine transport;
  late UciEngine engine;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ply_bulk');
    store = GameStore(dir);
    transport = FakeEngine()
      ..searchOutput = ['info depth 8 score cp 10 pv e2e4'];
    engine = UciEngine(transport);
    await engine.init();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  FakeApi api(List<String> pgns) => FakeApi({
    '/api/user/ply_tester': (_) => json({'username': 'Ply_Tester'}),
    '/api/games/user/ply_tester': (_) => HttpReply(200, pgns.join('\n\n')),
  });

  BulkReviewer reviewer(
    FakeApi a, {
    bool Function()? busy,
    Future<void> Function(SavedGame)? onReviewed,
  }) => BulkReviewer(
    store: store,
    engine: () async => engine,
    depth: () => 8,
    busy: busy,
    onReviewed: onReviewed,
    get: a.call,
  );

  final games = [lichessGame('g1', '10:00:00'), lichessGame('g2', '11:00:00')];

  test('downloads, saves and reviews every game', () async {
    final r = reviewer(api(games));
    await r.start(ChessSite.lichess, 'Ply_Tester', 10);
    expect(r.phase, BulkPhase.done);
    expect(r.total, 2);
    expect(r.reviewed, 2);
    expect(store.games, hasLength(2));
    expect(store.games.every((g) => g.review?.complete == true), isTrue);
    expect(store.games.every((g) => g.myColor != null), isTrue);
    expect(store.games.every((g) => g.profile == 'lichess:ply_tester'), isTrue);
  });

  test('each newly reviewed game is handed on once, after saving', () async {
    final seen = <String>[];
    Future<void> note(SavedGame g) async {
      expect(store.byId(g.id)!.review!.complete, isTrue);
      seen.add(g.id);
    }

    final r = reviewer(api(games), onReviewed: note);
    await r.start(ChessSite.lichess, 'Ply_Tester', 10);
    expect(seen.toSet(), {for (final g in store.games) g.id});
    expect(seen, hasLength(2));
    await r.update(ChessSite.lichess, 'Ply_Tester', 10);
    expect(seen, hasLength(2));
  });

  test('a game limit is respected', () async {
    final r = reviewer(api(games));
    await r.start(ChessSite.lichess, 'Ply_Tester', 1);
    expect(store.games, hasLength(1));
    expect(r.reviewed, 1);
  });

  test('a second run with nothing new says up to date', () async {
    final a = api(games);
    final r = reviewer(a);
    await r.start(ChessSite.lichess, 'Ply_Tester', 10);
    transport.sent.clear();
    await r.update(ChessSite.lichess, 'Ply_Tester', 10);
    expect(r.phase, BulkPhase.done);
    expect(r.message, 'Up to date');
    expect(store.games, hasLength(2));
    expect(transport.sent.where((s) => s.startsWith('go')), isEmpty);
  });

  test('a game saved without a review is reviewed, not duplicated', () async {
    final first = reviewer(api([games.first]));
    await first.start(ChessSite.lichess, 'Ply_Tester', 10);
    final saved = store.games.single;
    await store.upsert(saved.copyWith(clearReview: true));
    await reviewer(api(games)).start(ChessSite.lichess, 'Ply_Tester', 10);
    expect(store.games, hasLength(2));
    expect(store.games.every((g) => g.review?.complete == true), isTrue);
  });

  test('stop keeps finished games and stores no incomplete review', () async {
    late BulkReviewer r;
    r = reviewer(api(games));
    store.addListener(() {
      // Stop as soon as the first review has been saved.
      if (store.games.any((g) => g.review != null)) r.stop();
    });
    await r.start(ChessSite.lichess, 'Ply_Tester', 10);
    expect(r.phase, BulkPhase.stopped);
    expect(store.games.where((g) => g.review?.complete == true), hasLength(1));
    expect(store.games.where((g) => g.review != null), hasLength(1));
  });

  test('no games found fails with a message', () async {
    final r = reviewer(api(const []));
    await r.start(ChessSite.lichess, 'Ply_Tester', 10);
    expect(r.phase, BulkPhase.failed);
    expect(r.message, contains('No games found'));
  });

  test('an unknown user fails with the feed message, not stuck', () async {
    final r = reviewer(FakeApi({}));
    await r.start(ChessSite.lichess, 'Ply_Tester', 10);
    expect(r.phase, BulkPhase.failed);
    expect(r.running, isFalse);
    expect(r.message, isNotEmpty);
  });

  test('refuses while the Analyse screen is reviewing', () async {
    final r = reviewer(api(games), busy: () => true);
    await r.start(ChessSite.lichess, 'Ply_Tester', 10);
    expect(r.phase, BulkPhase.failed);
    expect(r.message, contains('Analyse'));
    expect(store.games, isEmpty);
  });

  test('a search stopped by other analysis is retried, not skipped', () async {
    final r = reviewer(api([games.first]));
    transport.holdSearch = true;
    final run = r.start(ChessSite.lichess, 'Ply_Tester', 10);
    // Wait for the first search, then interrupt it as live analysis would.
    while (!transport.sent.any((c) => c.startsWith('go'))) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    // Only the first search is held: release as soon as it is stopped.
    transport.lines.listen((l) {
      if (l == 'bestmove d2d4') transport.holdSearch = false;
    });
    engine.stop();
    await run;
    expect(r.phase, BulkPhase.done);
    expect(r.reviewed, 1);
    expect(store.games.single.review?.complete, isTrue);
  });

  test('a game that keeps being interrupted ends as a failure', () async {
    final r = reviewer(api([games.first]));
    transport.holdSearch = true;
    final run = r.start(ChessSite.lichess, 'Ply_Tester', 10);
    var seen = 0;
    while (r.running) {
      final goes = transport.sent.where((c) => c.startsWith('go')).length;
      if (goes > seen) {
        seen = goes;
        engine.stop();
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    await run;
    expect(r.phase, BulkPhase.failed);
    expect(r.message, contains('another analysis'));
    expect(store.games.where((g) => g.review != null), isEmpty);
  });

  test('games saved without clocks get them on update, review kept', () async {
    final first = reviewer(api([games.first]));
    await first.start(ChessSite.lichess, 'Ply_Tester', 10);
    final before = store.games.single;
    expect(before.game.clocks, isEmpty);
    expect(before.review?.complete, isTrue);

    final withClocks = games.first.replaceFirst(
      '1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6 1-0',
      '1. e4 {[%clk 0:03:02]} e5 {[%clk 0:03:02]} 2. Nf3 {[%clk 0:03:03]} '
          'Nc6 {[%clk 0:03:03]} 3. Bc4 {[%clk 0:03:04]} Nf6 {[%clk 0:03:03]} '
          '1-0',
    );
    transport.sent.clear();
    await reviewer(api([withClocks]))
        .update(ChessSite.lichess, 'Ply_Tester', 10);
    final after = store.games.single;
    expect(after.id, before.id);
    expect(after.game.clocks, hasLength(6));
    expect(after.review?.complete, isTrue);
    expect(transport.sent.where((s) => s.startsWith('go')), isEmpty);
  });

  test('a Lichess download asks for clock times', () async {
    final a = api([games.first]);
    await reviewer(a).start(ChessSite.lichess, 'Ply_Tester', 1);
    expect(a.calls.any((u) => u.queryParameters['clocks'] == 'true'), isTrue);
  });
}
