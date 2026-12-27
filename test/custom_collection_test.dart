import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/custom_collection.dart';
import 'package:ply/training/puzzle.dart';
import 'package:ply/training/recommender.dart';

Puzzle p(String id, int rating, [List<String> themes = const ['fork']]) =>
    Puzzle(
      id: 'lichess:$id',
      source: 'lichess',
      fen: '8/8/8/8/8/8/8/8 w - - 0 1',
      moves: const ['e2e4', 'e7e5'],
      rating: rating,
      themes: themes,
    );

CustomCriteria crit({
  int size = 10,
  int min = 1000,
  int max = 1400,
  Set<String> themes = const {},
  bool reuse = false,
}) => CustomCriteria(
  size: size,
  minRating: min,
  maxRating: max,
  themes: themes,
  allowReuse: reuse,
);

void main() {
  test('empty themes means any theme', () {
    final cat = [
      for (var i = 0; i < 20; i++)
        p('a$i', 1200, i.isEven ? ['fork'] : ['pin']),
    ];
    final r = buildCustomCollection(catalogue: cat, criteria: crit());
    expect(r, isA<CollectionPlan>());
    expect((r as CollectionPlan).puzzles, hasLength(10));
  });

  test('themes filter keeps only matching puzzles', () {
    final cat = [
      for (var i = 0; i < 20; i++)
        p('a$i', 1200, i.isEven ? ['fork'] : ['pin']),
    ];
    final r = buildCustomCollection(
      catalogue: cat,
      criteria: crit(size: 5, themes: {'fork'}),
    ) as CollectionPlan;
    expect(r.puzzles.every((x) => x.themes.contains('fork')), isTrue);
    expect(r.targetThemes, ['fork']);
  });

  test('rating range is inclusive', () {
    final cat = [
      p('lo', 1000),
      p('hi', 1400),
      p('under', 999),
      p('over', 1401),
    ];
    final ids = matchingPuzzles(cat, crit(), {}).map((x) => x.id).toSet();
    expect(ids, {'lichess:lo', 'lichess:hi'});
  });

  test('earlier puzzles are excluded unless reuse is allowed', () {
    final cat = [for (var i = 0; i < 12; i++) p('a$i', 1200)];
    final used = {'lichess:a0', 'lichess:a1'};
    expect(matchingPuzzles(cat, crit(), used), hasLength(10));
    final r = buildCustomCollection(
      catalogue: cat,
      criteria: crit(size: 12, reuse: true),
      used: used,
    ) as CollectionPlan;
    expect(r.reusesOldPuzzles, isTrue);
  });

  test('a shortage reports the real counts', () {
    final cat = [for (var i = 0; i < 8; i++) p('a$i', 1200)];
    final used = {'lichess:a0', 'lichess:a1'};
    final r = buildCustomCollection(
      catalogue: cat,
      criteria: crit(),
      used: used,
    ) as Shortage;
    expect(r.wanted, 10);
    expect(r.available, 6);
    expect(r.availableWithReuse, 8);
  });

  test('problem describes unusable criteria', () {
    expect(crit(size: 5).problem, isNotNull);
    expect(crit(size: 5000).problem, isNotNull);
    expect(crit(min: 1500, max: 1200).problem, isNotNull);
    expect(crit(min: 100, max: 1200).problem, isNotNull);
    expect(crit().problem, isNull);
  });

  test('same seed gives the same collection, another seed another order', () {
    final cat = [for (var i = 0; i < 60; i++) p('a$i', 1200 + i)];
    List<String> ids(int seed) => (buildCustomCollection(
      catalogue: cat,
      criteria: crit(),
      seed: seed,
    ) as CollectionPlan).puzzles.map((x) => x.id).toList();
    expect(ids(1), ids(1));
    expect(ids(1), isNot(ids(2)));
  });

  group('a widened themed set', () {
    CollectionPlan widen(
      List<Puzzle> cat,
      CustomCriteria c, [
      Set<String> used = const {},
    ]) =>
        buildWidenedCollection(catalogue: cat, criteria: c, used: used)
            as CollectionPlan;

    List<Puzzle> at(int rating, int n) => [
      for (var i = 0; i < n; i++) p('r$rating-$i', rating),
    ];

    test('keeps the asked range while it can fill the set', () {
      final plan = widen([...at(1200, 10), ...at(1500, 10)], crit());
      expect(plan.puzzles.every((x) => x.rating == 1200), isTrue);
      expect(plan.widened, isFalse);
      expect((plan.center, plan.halfWidth), (1200, 200));
    });

    test('grows by 100 a side until it fills, keeping the close ones', () {
      final cat = [...at(1200, 6), ...at(1550, 20), ...at(1900, 20)];
      final plan = widen(cat, crit());
      expect(plan.puzzles, hasLength(10));
      expect(plan.puzzles.where((x) => x.rating == 1200), hasLength(6));
      expect(plan.puzzles.where((x) => x.rating == 1550), hasLength(4));
      expect(plan.widened, isTrue);
      // 1000-1400 grew by 200 a side.
      expect((plan.center, plan.halfWidth), (1200, 400));
    });

    test('goes no further than 500 past the asked range', () {
      final r = buildWidenedCollection(
        catalogue: [...at(1200, 6), ...at(2000, 20)],
        criteria: crit(),
      );
      expect(r, isA<Shortage>());
      expect((r as Shortage).available, 6);
    });

    test('widens before reusing, and only themed puzzles count', () {
      final cat = [
        ...at(1200, 10),
        ...at(1450, 10),
        for (var i = 0; i < 30; i++) p('pin$i', 1200, ['pin']),
      ];
      final used = {for (final x in at(1200, 10)) x.id};
      final plan = widen(cat, crit(themes: {'fork'}), used);
      expect(plan.puzzles.every((x) => x.rating == 1450), isTrue);
      expect(plan.reusesOldPuzzles, isFalse);
    });
  });
}
