import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/weakness_themes.dart';

void main() {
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
