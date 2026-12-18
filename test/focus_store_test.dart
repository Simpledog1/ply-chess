import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/training/focus_store.dart';

const habit = HabitId.reflexiveTrade;

/// A game played at [when] ("2026.12.10 10:00:00", or just the date).
SavedGame played(String id, String when) {
  final parts = when.split(' ');
  return SavedGame(
    id: id,
    pgn:
        '[UTCDate "${parts[0]}"]\n'
        '${parts.length > 1 ? '[UTCTime "${parts[1]}"]\n' : ''}\n1. e4 e5 *',
    addedAt: DateTime(2026, 12, 20),
  );
}

/// Observations of one game: [n] exposed moves, [hits] of them bad, and a
/// comparison group of [n] moves with [compHits] bad.
GameHabits obs(int n, int hits, {int compHits = 0}) => {
  habit: [
    for (var i = 0; i < n; i++) Obs(i, true, i < hits),
    for (var i = 0; i < n; i++) Obs(i, false, i < compHits),
  ],
};

HabitStat stat() => HabitStat(
  habit: habit,
  exposed: 50,
  hits: 17,
  games: 8,
  exposedGames: 10,
  compN: 200,
  compHits: 20, // 10% elsewhere
);

void main() {
  late Directory dir;
  final start = DateTime.utc(2026, 12, 5, 12);
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_focus'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<(FocusStore, Focus)> started() async {
    final store = FocusStore(dir, () => start);
    final f = await store.start(stat(), 10);
    return (store, f);
  }

  List<(SavedGame, GameHabits)> newGames(int count, int hitsEach) => [
    for (var i = 0; i < count; i++)
      (played('n$i', '2026.12.${10 + i} 10:00:00'), obs(5, hitsEach)),
  ];

  test(
    'starting records the rate it began at and survives a restart',
    () async {
      final (store, f) = await started();
      expect(f.baselineRate, closeTo(0.34, 1e-9));
      expect(f.baselineGames, 10);
      expect(f.startedAt, start);
      await store.drillDone(habit);
      await store.drillDone(HabitId.domino); // another habit: not counted
      final again = FocusStore(dir);
      expect(again.active!.habit, habit);
      expect(again.active!.drillsCompleted, 1);
      expect(again.active!.baselineHits, 17);
      expect(File('${dir.path}/focus.json.tmp').existsSync(), isFalse);
    },
  );

  test('only games played after the focus began are looked at', () async {
    final (_, f) = await started();
    final games = [
      (played('old', '2026.12.05 11:59:59'), obs(5, 5)), // just before
      (played('same-day', '2026.12.05'), obs(5, 5)), // date only: not later
      (played('next-day', '2026.12.06'), obs(5, 0)),
      (played('after', '2026.12.05 12:00:01'), obs(5, 0)),
    ];
    final p = focusProgress(f, games);
    expect(p.newGames, 2);
    expect(p.exposed, 10);
    expect(p.hits, 0);
  });

  test('a few new games only say how many are still needed', () async {
    final (_, f) = await started();
    final p = focusProgress(f, newGames(3, 1));
    expect(p.state, FocusState.gathering);
    expect(p.line, contains('3 of 5 new games'));
  });

  test(
    'a clearly lower rate over enough games is improved, with its line',
    () async {
      final (store, f) = await started();
      await store.drillDone(habit);
      await store.drillDone(habit);
      // 9 games of 5 exposed moves, 8 bad in all: 18% against 34%.
      final games = [
        for (var i = 0; i < 9; i++)
          (played('n$i', '2026.12.${10 + i} 10:00:00'), obs(5, i < 8 ? 1 : 0)),
      ];
      final p = focusProgress(f, games);
      expect(p.state, FocusState.improved);
      expect(
        p.line,
        'Releasing tension early: 34% → 18% over 9 new games · 2 drills done',
      );
      final done = await store.refresh(games);
      expect(done!.state, FocusState.improved);
      expect(store.active!.status, FocusStatus.improved);
    },
  );

  test(
    'back to normal over 8 games resolves it and moves it to history',
    () async {
      final (store, _) = await started();
      final games = [
        for (var i = 0; i < 9; i++)
          (played('n$i', '2026.12.${10 + i} 10:00:00'), obs(5, i == 0 ? 1 : 0)),
      ];
      final p = await store.refresh(games);
      expect(p!.state, FocusState.resolved);
      expect(store.active, isNull);
      expect(store.history.single.status, FocusStatus.resolved);
      expect(store.finished, {'${habit.name}|'});
      final again = FocusStore(dir);
      expect(again.active, isNull);
      expect(again.history, hasLength(1));
    },
  );

  test(
    'about the same rate is no change, and short samples are not judged',
    () async {
      final (_, f) = await started();
      expect(
        focusProgress(f, newGames(9, 2)).state,
        FocusState.noChange,
      ); // 40%
      // 5 games but only a trickle of the situation: not enough to compare.
      final thin = [
        for (var i = 0; i < 5; i++)
          (played('t$i', '2026.12.${10 + i} 10:00:00'), obs(1, 0)),
      ];
      expect(focusProgress(f, thin).state, FocusState.gathering);
    },
  );

  test('improvement needs 5 games even when the rate is far lower', () async {
    final (_, f) = await started();
    expect(focusProgress(f, newGames(4, 0)).state, FocusState.gathering);
  });

  test(
    'dropping a focus keeps it out of suggestions without solving it',
    () async {
      final (store, _) = await started();
      await store.drop();
      expect(store.active, isNull);
      expect(store.history.single.status, FocusStatus.dropped);
    },
  );

  test('an unreadable file is kept aside and the store starts empty', () async {
    File('${dir.path}/focus.json').writeAsStringSync('not json');
    final store = FocusStore(dir);
    expect(store.active, isNull);
    expect(File('${dir.path}/focus.json.bad').existsSync(), isTrue);
  });
}
