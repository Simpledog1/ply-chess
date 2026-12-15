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
      for (var i = 0; i < 20; i++) p('a$i', 1200, i.isEven ? ['fork'] : ['pin']),
    ];
    final r = buildCustomCollection(catalogue: cat, criteria: crit());
    expect(r, isA<CollectionPlan>());
    expect((r as CollectionPlan).puzzles, hasLength(10));
  });

  test('themes filter keeps only matching puzzles', () {
    final cat = [
      for (var i = 0; i < 20; i++) p('a$i', 1200, i.isEven ? ['fork'] : ['pin']),
    ];
    final r =
        buildCustomCollection(
              catalogue: cat,
              criteria: crit(size: 5, themes: {'fork'}),
            )
            as CollectionPlan;
    expect(r.puzzles.every((x) => x.themes.contains('fork')), isTrue);
    expect(r.targetThemes, ['fork']);
  });

  test('rating range is inclusive', () {
    final cat = [p('lo', 1000), p('hi', 1400), p('under', 999), p('over', 1401)];
    final ids = matchingPuzzles(cat, crit(), {}).map((x) => x.id).toSet();
    expect(ids, {'lichess:lo', 'lichess:hi'});
  });

  test('earlier puzzles are excluded unless reuse is allowed', () {
    final cat = [for (var i = 0; i < 12; i++) p('a$i', 1200)];
    final used = {'lichess:a0', 'lichess:a1'};
    expect(matchingPuzzles(cat, crit(), used), hasLength(10));
    final r =
        buildCustomCollection(
              catalogue: cat,
              criteria: crit(size: 12, reuse: true),
              used: used,
            )
            as CollectionPlan;
    expect(r.reusesOldPuzzles, isTrue);
  });

  test('a shortage reports the real counts', () {
    final cat = [for (var i = 0; i < 8; i++) p('a$i', 1200)];
    final used = {'lichess:a0', 'lichess:a1'};
    final r =
        buildCustomCollection(catalogue: cat, criteria: crit(), used: used)
            as Shortage;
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
    List<String> ids(int seed) =>
        (buildCustomCollection(catalogue: cat, criteria: crit(), seed: seed)
                as CollectionPlan)
            .puzzles
            .map((x) => x.id)
            .toList();
    expect(ids(1), ids(1));
    expect(ids(1), isNot(ids(2)));
  });
}
