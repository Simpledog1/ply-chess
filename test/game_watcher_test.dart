import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/bulk_review.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/engine/uci.dart';
import 'package:ply/online/game_watcher.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/games_screen.dart' show profileLabel;
import 'package:ply/ui/services.dart';
import 'package:ply/ui/settings_screen.dart';
import 'package:ply/ui/tray.dart';

import 'uci_test.dart' show FakeEngine;

/// A Chess.com archive entry that ended at [end].
Map<String, Object> archived(
  int id,
  DateTime end, {
  String rules = 'chess',
  String opponent = 'Rival',
}) {
  final day =
      '${end.year}.${'${end.month}'.padLeft(2, '0')}.'
      '${'${end.day}'.padLeft(2, '0')}';
  final url = 'https://www.chess.com/game/live/$id';
  return {
    'url': 'https://www.chess.com/game/live/other-$id',
    'rules': rules,
    'end_time': end.millisecondsSinceEpoch ~/ 1000,
    'pgn':
        '[White "Me_1"]\n[Black "$opponent"]\n[Result "1-0"]\n'
        '[UTCDate "$day"]\n[UTCTime "${end.toIso8601String().substring(11, 19)}"]\n'
        '[Link "$url"]\n\n1. e4 e5 2. Nf3 1-0\n',
  };
}

void main() {
  late Directory dir;
  late GameStore store;
  late Settings settings;
  late UciEngine engine;
  late DateTime now;
  late HttpReply Function(Uri uri, Map<String, String> headers) answer;
  final calls = <(Uri, Map<String, String>)>[];
  var open = 0, mostOpen = 0;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ply_watch');
    store = GameStore(dir);
    settings = Settings(dir)..saveHistory = true;
    engine = UciEngine(
      FakeEngine()..searchOutput = ['info depth 8 score cp 10 pv e2e4'],
    );
    await engine.init();
    now = DateTime.utc(2026, 12, 26, 12);
    calls.clear();
    open = mostOpen = 0;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> watch(ChessSite site) async {
    await settings.useProfile(site, 'Me_1');
    await settings.update((s) => s.watched[profileKey(site, 'Me_1')] = true);
  }

  GameWatcher watcher({
    bool Function()? busy,
    List<List<SavedGame>>? reviewed,
  }) => GameWatcher(
    store: store,
    settings: settings,
    reviewer: BulkReviewer(
      store: store,
      engine: () async => engine,
      depth: () => 8,
    ),
    busy: busy,
    onReviewed: (g) async => reviewed?.add(g),
    clock: () => now,
    get: (uri, accept, {headers = const {}}) async {
      calls.add((uri, headers));
      if (++open > mostOpen) mostOpen = open;
      await Future<void>.delayed(Duration.zero);
      open--;
      return answer(uri, headers);
    },
  );

  HttpReply archive(List<Map<String, Object>> games, {String? etag}) =>
      HttpReply(200, jsonEncode({'games': games}), etag: etag);

  test('imports and reviews new Chess.com games once, then asks with the '
      'ETag', () async {
    await watch(ChessSite.chessCom);
    final key = settings.profiles.single.key;
    await settings.update(
      (s) => s.watchedUntil[key] = DateTime.utc(2026, 12, 26, 10),
    );
    final games = [
      archived(1, DateTime.utc(2026, 12, 25)), // before the cutoff
      archived(2, DateTime.utc(2026, 12, 26, 11)),
      archived(3, DateTime.utc(2026, 12, 26, 11, 30), rules: 'chess960'),
      archived(4, DateTime.utc(2026, 12, 26, 11, 45)),
    ];
    answer = (uri, headers) => headers['if-none-match'] == 'W/"a"'
        ? const HttpReply(304, '')
        : archive(games, etag: 'W/"a"');
    final reviewed = <List<SavedGame>>[];
    final w = watcher(reviewed: reviewed);
    await w.check();
    expect(w.problem, isNull);
    expect(calls.single.$1.path, '/pub/player/me_1/games/2026/12');
    expect(calls.single.$2, isEmpty);
    expect(reviewed.single.map((g) => g.headers['Link']!.split('/').last), [
      '4',
      '2',
    ]);
    expect(store.games.every((g) => g.review!.complete), isTrue);
    expect(settings.watchedUntil[key], DateTime.utc(2026, 12, 26, 11, 45));

    // Too soon: no request at all.
    await w.check();
    expect(calls, hasLength(1));

    now = now.add(const Duration(seconds: 61));
    await w.check();
    expect(calls.last.$2, {'if-none-match': 'W/"a"'});
    expect(reviewed, hasLength(1));

    // Deleted from history: it does not come back, even without the ETag.
    await store.deleteProfile(key);
    now = now.add(const Duration(seconds: 61));
    await watcher(reviewed: reviewed).check();
    expect(store.games, isEmpty);
  });

  test('just after a month change the last month is checked too', () async {
    await watch(ChessSite.chessCom);
    final key = settings.profiles.single.key;
    await settings.update(
      (s) => s.watchedUntil[key] = DateTime.utc(2026, 12, 31, 20),
    );
    now = DateTime.utc(2027, 1, 1, 0, 5);
    answer = (uri, _) => uri.path.endsWith('2026/12')
        ? archive([archived(9, DateTime.utc(2026, 12, 31, 23, 59))])
        : const HttpReply(404, '{}');
    await watcher().check();
    expect(calls.map((c) => c.$1.path.substring(c.$1.path.length - 7)), [
      '2026/12',
      '2027/01',
    ]);
    expect(mostOpen, 1); // one request at a time
    expect(store.games, hasLength(1));
  });

  test('Lichess is only asked for finished games, and an unfinished one is '
      'never saved', () async {
    await watch(ChessSite.lichess);
    String game(String id, String result) =>
        '[Event "Blitz"]\n[Site "https://lichess.org/$id"]\n[White "Me_1"]\n[Black "Rival"]\n'
        '[Result "$result"]\n[UTCDate "2026.12.26"]\n[UTCTime "11:00:00"]\n\n'
        '1. e4 e5 $result\n';
    answer = (_, _) =>
        HttpReply(200, '${game('live', '*')}\n\n${game('done', '0-1')}');
    final w = watcher();
    await w.check();
    final q = calls.single.$1.queryParameters;
    expect(q['finished'], 'true');
    expect(q['ongoing'], 'false');
    expect(store.games.single.headers['Site'], 'https://lichess.org/done');

    now = now.add(const Duration(minutes: 2));
    await w.check();
    expect(
      calls.last.$1.queryParameters['since'],
      '${DateTime.utc(2026, 12, 26, 11, 0, 1).millisecondsSinceEpoch}',
    );
    expect(store.games, hasLength(1));
  });

  test('after "too many requests" it stays away for ten minutes', () async {
    await watch(ChessSite.chessCom);
    answer = (_, _) => const HttpReply(429, '');
    final w = watcher();
    await w.check();
    final n = calls.length;
    expect(w.problem, contains('asked kiv to wait'));
    now = now.add(const Duration(minutes: 9));
    await w.check();
    expect(calls, hasLength(n));
    now = now.add(const Duration(minutes: 2));
    answer = (_, _) => archive([]);
    await w.check();
    expect(w.problem, isNull);
  });

  test('nothing is asked while busy, without history or an account', () async {
    answer = (_, _) => archive([]);
    await watcher().check(); // no accounts
    await watch(ChessSite.chessCom);
    await watcher(busy: () => true).check();
    settings.saveHistory = false;
    await watcher().check();
    expect(calls, isEmpty);
  });

  test('an account that was only looked up is not watched', () async {
    await settings.useProfile(ChessSite.chessCom, 'Opponent');
    expect(watcher().accounts, isEmpty);
  });

  test('watch settings survive a restart', () async {
    await watch(ChessSite.lichess);
    final until = DateTime.utc(2026, 12, 1);
    await settings.update(
      (s) => s
        ..watchedUntil['x'] = until
        ..trayWatch = false,
    );
    final again = Settings(dir);
    await again.load();
    expect(again.watched, settings.watched);
    expect(again.watchedUntil, {'x': until});
    expect(again.trayWatch, isFalse);
  });

  test('many saves at once all land', () async {
    await Future.wait([
      for (var i = 0; i < 20; i++)
        store.upsert(
          SavedGame(
            id: '$i',
            pgn: '1. e4 *',
            addedAt: now,
            myColor: Side.white,
          ),
        ),
    ]);
    final again = GameStore(dir);
    await again.load();
    expect(again.games, hasLength(20));
  });

  testWidgets('Settings turns an account and the tray on and off', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1366, 768)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    answer = (_, _) => archive([]);
    final idle = EngineService(connect: () async => FakeEngine());
    late final TrainingController training;
    await tester.runAsync(() async {
      await settings.useProfile(ChessSite.chessCom, 'Me_1');
      training = TrainingController(
        catalogue: PuzzleCatalogue(dir),
        store: TrainingStore(dir),
      );
    });
    final w = watcher();
    await tester.pumpWidget(
      Services(
        store: store,
        settings: settings,
        engine: idle,
        analysis: AnalysisController(
          engine: idle,
          store: store,
          settings: settings,
        ),
        browser: GamesBrowser(settings: settings),
        training: training,
        watcher: w,
        tab: ValueNotifier(4),
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    final tray = find.widgetWithText(
      SwitchListTile,
      'Minimize to tray and watch for games',
    );
    await tester.scrollUntilVisible(tray, 200);
    SwitchListTile tile(Finder f) => tester.widget(f);
    expect(tile(tray).onChanged, isNull); // no account yet
    final account = find.widgetWithText(
      SwitchListTile,
      'Import new games of ${profileLabel(settings.profiles.single.key)}',
    );
    expect(tile(account).value, isFalse);
    settings.saveHistory = false;
    await tester.runAsync(() async {
      tile(account).onChanged!(true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(settings.saveHistory, isTrue);
    expect(calls, isNotEmpty); // checked straight away
    expect(tile(tray).value, isTrue);
    await tester.runAsync(() async {
      tile(tray).onChanged!(false);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(tile(tray).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('notification texts', () {
    SavedGame g(String pgn, Side me) =>
        SavedGame(id: 'a', pgn: pgn, addedAt: now, myColor: me);
    final one = g('[White "Ann"]\n[Black "Me_1"]\n\n1. e4 1-0', Side.black);
    expect(reviewNote([one], habits: 0, accuracy: 81.6), (
      'Game vs. Ann analysed',
      '82% accuracy. Ready to review.',
    ));
    expect(
      reviewNote([one], habits: 1, accuracy: 60).$2,
      '60% accuracy. 1 recurring habit spotted.',
    );
    expect(reviewNote([one, one], habits: 2, accuracy: null), (
      '2 new games analysed',
      'Latest vs. Ann: 2 recurring habits spotted.',
    ));
  });
}
