// The bundled puzzles come in two files: the starter pack, which mixed sets
// draw from, and the genre pack, which tops every theme up for themed sets.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/custom_collection.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/recommender.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/training/weakness_themes.dart';

import 'training_test.dart' show starterCsv;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_genre'));
  tearDown(() => dir.deleteSync(recursive: true));

  // Real rows near 1500, split into an everyday part and an extra part.
  final lines = starterCsv.split('\n');
  final near = [
    for (final l in lines.skip(1))
      if (l.isNotEmpty)
        if (int.parse(l.split(',')[3]) case final r when r > 1300 && r < 1500)
          l,
  ];
  String csv(Iterable<String> rows) => [lines.first, ...rows].join('\n');
  Set<String> ids(Iterable<String> rows) => {
    for (final l in rows) 'lichess:${l.split(',').first}',
  };

  Future<TrainingController> at1500(
    Iterable<String> starter,
    Iterable<String> genre,
  ) async {
    final catalogue = PuzzleCatalogue(dir);
    await catalogue.load(starterCsv: csv(starter), genreCsv: csv(genre));
    final t = TrainingController(
      catalogue: catalogue,
      store: TrainingStore(dir),
    );
    await t.createProfile(source: RatingSource.lichess, rating: 1500);
    return t;
  }

  test('a mixed set uses the starter pack while it can fill the set', () async {
    final starter = near.take(200), genre = near.skip(200).take(200);
    final t = await at1500(starter, genre);
    expect(t.catalogue.size, 400);
    for (final plan in [
      t.planCollection(50, seed: 1),
      t.planCustom(
        const CustomCriteria(size: 50, minRating: 400, maxRating: 3200),
        seed: 1,
      ),
    ]) {
      final picked = (plan as CollectionPlan).puzzles.map((p) => p.id);
      expect(ids(starter).containsAll(picked), isTrue);
    }
  });

  test('a mixed set reaches into the genre pack when the starter pack '
      'cannot fill it', () async {
    final t = await at1500(near.take(20), near.skip(20).take(200));
    final plan = t.planCollection(50, seed: 1) as CollectionPlan;
    expect(plan.puzzles, hasLength(50));
  });

  test('a themed set draws from both', () async {
    final forks = [
      for (final l in near)
        if (l.split(',')[7].split(' ').contains('fork')) l,
    ];
    final starter = forks.take(5), genre = forks.skip(5).take(20);
    final t = await at1500(starter, genre);
    const criteria = CustomCriteria(
      size: 25,
      minRating: 400,
      maxRating: 3200,
      themes: {'fork'},
    );
    final plan = t.planCustom(criteria, seed: 1) as CollectionPlan;
    expect(plan.puzzles.map((p) => p.id).toSet(), ids([...starter, ...genre]));
    expect(t.countMatching(criteria), 25);
  });

  test('both bundled files validate and share no puzzle', () {
    final a = parsePuzzleCsv(starterCsv);
    final b = parsePuzzleCsv(
      File('assets/puzzles/lichess_genres.csv').readAsStringSync(),
    );
    expect(a.rejected + b.rejected, 0);
    final all = {for (final p in a.puzzles) p.id};
    expect(all.intersection({for (final p in b.puzzles) p.id}), isEmpty);
  });

  test('the app loads both files from its assets', () async {
    final catalogue = PuzzleCatalogue(dir);
    await catalogue.load();
    expect(catalogue.loadError, isNull);
    expect(catalogue.size, 38770);
    expect(catalogue.mix.length, 8323);
  });

  test('every genre makes a set of 100 from level 1100 to 1900', () async {
    final catalogue = PuzzleCatalogue(dir);
    await catalogue.load();
    const notGenres = {
      'master',
      'masterVsMaster',
      'superGM',
      'oneMove',
      'short',
      'long',
      'veryLong',
    };
    final genres = {for (final p in catalogue.all) ...p.themes}
      ..removeAll(notGenres);
    for (final level in [1100.0, 1500.0, 1900.0]) {
      for (final genre in genres) {
        expect(
          buildWidenedCollection(
            catalogue: catalogue.all,
            criteria: criteriaForThemes({genre}, level, size: 100),
          ),
          isA<CollectionPlan>(),
          reason: '$genre at $level',
        );
      }
    }
  });
}
