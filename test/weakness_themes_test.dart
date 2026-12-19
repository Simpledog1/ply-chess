import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/custom_collection.dart';
import 'package:ply/training/weakness_themes.dart';

void main() {
  group('criteriaForThemes', () {
    test('asks for 50 puzzles from 200 below to 100 above, to 50', () {
      final c = criteriaForThemes({'fork'}, 1500);
      expect(c.size, 50);
      expect(c.minRating, 1300);
      expect(c.maxRating, 1600);
      expect(c.themes, {'fork'});
    });

    test('stays inside the rating bounds', () {
      expect(criteriaForThemes({'fork'}, 450).minRating, 400);
      expect(criteriaForThemes({'fork'}, 3300).maxRating, 3200);
    });

    test('keeps the size inside the collection limits', () {
      expect(criteriaForThemes({'fork'}, 1500, size: 5).size, 10);
      expect(criteriaForThemes({'fork'}, 1500, size: 5000).size, 1000);
    });

    test('a weakness uses the same rule', () {
      expect(criteriaForWeakness('Unknown', 1500), isNull);
      final c = criteriaForWeakness('Tactics', 1500)!;
      final d = criteriaForThemes(themesForWeakness('Tactics'), 1500);
      expect((c.size, c.minRating, c.maxRating, c.themes), (
        d.size,
        d.minRating,
        d.maxRating,
        d.themes,
      ));
      expect(CustomCriteria.minSize, 10);
    });
  });

  test('each Insights weakness maps to its puzzle themes', () {
    expect(themesForWeakness('Tactics'), {
      'fork',
      'pin',
      'skewer',
      'discoveredAttack',
      'discoveredCheck',
      'hangingPiece',
      'mate',
      'doubleCheck',
    });
    expect(themesForWeakness('Defence'), {
      'defensiveMove',
      'trappedPiece',
    });
    expect(themesForWeakness('Converting advantages'), {
      'advantage',
      'crushing',
    });
    expect(themesForWeakness('Opening'), {'opening'});
    expect(themesForWeakness('Quiet middlegames'), {
      'quietMove',
      'middlegame',
    });
    expect(themesForWeakness('Endgame'), {'endgame'});
  });

  test('an unknown weakness has no themes and no criteria', () {
    expect(themesForWeakness('Time trouble'), isEmpty);
    expect(criteriaForWeakness('Time trouble', 1500), isNull);
  });

  test('criteria: 50 puzzles around the puzzle rating, rounded to 50', () {
    final c = criteriaForWeakness('Defence', 1480)!;
    expect(c.size, 50);
    expect((c.minRating, c.maxRating), (1300, 1600));
    expect(c.themes, themesForWeakness('Defence'));
    expect(c.allowReuse, isFalse);
    expect(c.problem, isNull);
  });

  test('criteria stay valid at the extremes of the rating scale', () {
    expect(criteriaForWeakness('Endgame', 500)!.problem, isNull);
    expect(criteriaForWeakness('Endgame', 3100)!.problem, isNull);
  });
}
