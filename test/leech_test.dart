// Leeches: puzzles missed in two cycles, and the drill that clears them.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/leech.dart';
import 'package:ply/training/puzzle.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/recommender.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';

import 'training_test.dart' show attempt, pack, solve, starterCsv;

void main() {
  final ps = pack.take(5).toList();

  /// A collection of [ps] after [cycles] cycles, missing the puzzles that
  /// [missed] lists for each cycle (by index into [ps]).
  TrainingCollection collection(
    List<Set<int>> missed, {
    Map<String, dynamic>? meta,
  }) {
    final byId = {for (final p in ps) p.id: p};
    return TrainingCollection(
      id: 'c1',
      number: 1,
      puzzles: ps,
      targetRating: 1400,
      meta: meta,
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
    );
  }

  group('leeches', () {
    test('a puzzle missed in two cycles is a leech', () {
      final c = collection([
        {1, 3},
        {1},
      ]);
      expect(leeches(c).map((p) => p.id), [ps[1].id]);
    });

    test('missed in one cycle only is not a leech', () {
      expect(
        leeches(
          collection([
            {1},
            <int>{},
          ]),
        ),
        isEmpty,
      );
    });

    test('a cleared leech is not listed again', () {
      final c = collection(
        [
          {1},
          {1},
        ],
        meta: {
          'leechCleared': [ps[1].id],
        },
      );
      expect(leeches(c), isEmpty);
    });

    test('leeches come in the order of the collection', () {
      final c = collection([
        {4, 0, 2},
        {2, 4, 0},
      ]);
      expect(leeches(c).map((p) => p.id), [ps[0].id, ps[2].id, ps[4].id]);
    });
  });

  group('LeechRun', () {
    List<Puzzle> take(int n) => ps.take(n).toList();

    test('a miss sends the puzzle back after three others', () {
      final run = LeechRun(take(5));
      expect(run.queue, [for (final p in take(5)) p.id]);
      run.record(false);
      expect(run.queue, [ps[1].id, ps[2].id, ps[3].id, ps[0].id, ps[4].id]);
    });

    test('two clean solves in a row clear a puzzle', () {
      final run = LeechRun(take(1));
      run.record(true);
      expect(run.done, isFalse);
      expect(run.current, ps[0]);
      run.record(true);
      expect(run.done, isTrue);
      expect(run.cleared, {ps[0].id});
      expect(run.current, isNull);
    });

    test('a miss resets the clean streak', () {
      final run = LeechRun(take(1));
      run.record(true);
      run.record(false);
      run.record(true);
      expect(run.done, isFalse);
      run.record(true);
      expect(run.done, isTrue);
    });

    test('total is the number the run started with', () {
      final run = LeechRun(take(3));
      run.record(true);
      expect(run.total, 3);
    });
  });

  group('markLeechCleared', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('ply_leech'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('survives a restart and never repeats an id', () async {
      final store = TrainingStore(dir);
      await store.load();
      final c = collection([
        {1},
        {1},
      ]);
      await store.addCollection(c);
      await store.markLeechCleared(c, [ps[1].id]);
      await store.markLeechCleared(c, [ps[1].id, ps[2].id]);
      final again = TrainingStore(dir);
      await again.load();
      expect(again.collections.single.meta['leechCleared'], [
        ps[1].id,
        ps[2].id,
      ]);
      expect(leeches(again.collections.single), isEmpty);
    });
  });
  group('leech drill', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('ply_leech_run'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<(TrainingController, TrainingCollection)> start(
      List<Set<int>> missed,
    ) async {
      final catalogue = PuzzleCatalogue(dir);
      await catalogue.load(starterCsv: starterCsv);
      final store = TrainingStore(dir);
      await store.load();
      final c = TrainingController(
        catalogue: catalogue,
        store: store,
        replyDelay: const Duration(milliseconds: 5),
        wrongDelay: const Duration(milliseconds: 10),
        stepDelay: const Duration(milliseconds: 2),
      );
      await c.createProfile(source: RatingSource.lichess, rating: 1500);
      await c.skipCalibration();
      final col = collection(missed);
      await store.addCollection(col);
      return (c, col);
    }

    final twice = [
      {1},
      {1},
    ];

    test('nothing to drill: it does not start', () async {
      final (c, col) = await start([
        {1},
        <int>{},
      ]);
      expect(c.startLeechRun(col), isFalse);
      expect(c.session, isNull);
      expect(c.leechRemaining, 0);
    });

    test('two clean solves clear a leech, saved for next time', () async {
      final (c, col) = await start(twice);
      expect(c.startLeechRun(col), isTrue);
      expect(c.session!.kind, SessionKind.leech);
      expect(c.session!.puzzle.id, ps[1].id);
      expect(c.leechRemaining, 1);
      await solve(c);
      expect(c.nextLeech(), isTrue);
      await solve(c);
      expect(c.leechRemaining, 0);
      expect(c.nextLeech(), isFalse);
      expect(col.meta['leechCleared'], [ps[1].id]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final again = TrainingStore(dir);
      await again.load();
      expect(leeches(again.collections.single), isEmpty);
    });

    test('the drill never changes cycles or the rating', () async {
      final (c, col) = await start(twice);
      final estimate = c.profile!.estimate;
      final deviation = c.profile!.deviation;
      final counts = [for (final cy in col.cycles) cy.attempts.length];
      expect(c.startLeechRun(col), isTrue);
      c.skip();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.nextLeech(), isTrue);
      await solve(c);
      expect(c.nextLeech(), isTrue);
      await solve(c);
      expect(c.nextLeech(), isFalse);
      expect(c.profile!.estimate, estimate);
      expect(c.profile!.deviation, deviation);
      expect([for (final cy in col.cycles) cy.attempts.length], counts);
    });

    test('leaving after one clean solve clears nothing', () async {
      final (c, col) = await start(twice);
      expect(c.startLeechRun(col), isTrue);
      await solve(c);
      c.closeSession();
      expect(col.meta.containsKey('leechCleared'), isFalse);
      expect(leeches(col), hasLength(1));
    });
  });
}
