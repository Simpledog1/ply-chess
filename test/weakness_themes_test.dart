import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/puzzle.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/training/weakness_themes.dart';

import 'training_test.dart' show attempt;

List<Attempt> tries(String theme, int n, {required int solved}) => [
  for (var i = 0; i < n; i++)
    attempt(
      Puzzle(
        id: 'x:$theme$i',
        source: 'x',
        fen: '',
        moves: const [],
        rating: 1500,
        themes: [theme],
      ),
      solved: i < solved,
    ),
];

void main() {
  test('each Insights weakness maps to its puzzle themes', () {
    expect(themesForWeakness('Tactics'), {
      'fork',
      'pin',
      'skewer',
      'discoveredAttack',
      'hangingPiece',
      'mate',
      'doubleCheck',
    });
    expect(themesForWeakness('Defence'), {
      'defensiveMove',
      'escape',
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

  test('themes to train come from puzzles and games in turn', () {
    final first = [
      ...tries('deflection', 10, solved: 1),
      ...tries('clearance', 10, solved: 2),
      ...tries('attraction', 10, solved: 3),
      ...tries('pin', 10, solved: 5),
      ...tries('sacrifice', 40, solved: 40),
    ];
    expect(themesToTrain(first, const []), [
      'deflection',
      'clearance',
      'attraction',
    ]);
    // Of the tactics, pins go worst in puzzles.
    expect(themesToTrain(first, ['Tactics', 'Endgame']), [
      'deflection',
      'pin',
      'clearance',
    ]);
    // Games alone are enough, and an unknown weakness is skipped.
    expect(themesToTrain(const [], ['Time trouble', 'Endgame']), ['endgame']);
    expect(themesToTrain(const [], const []), isEmpty);
  });

  test('puzzle results are matched to a weakness by telling themes only', () {
    final first = [
      ...tries('fork', 4, solved: 1),
      ...tries('advantage', 6, solved: 6),
    ];
    final s = puzzlesForWeakness('Tactics', first);
    expect((s.attempted, s.firstTry), (4, 1));
    expect(puzzlesForWeakness('Converting advantages', first).attempted, 0);
  });

  test('an unknown weakness has no themes', () {
    expect(themesForWeakness('Time trouble'), isEmpty);
  });

  test('criteria: 50 puzzles around the puzzle rating, rounded to 50', () {
    final c = criteriaForThemes(themesForWeakness('Defence'), 1480);
    expect(c.size, 50);
    expect((c.minRating, c.maxRating), (1300, 1600));
    expect(c.themes, themesForWeakness('Defence'));
    expect(c.allowReuse, isFalse);
    expect(c.problem, isNull);
  });

  test('criteria stay valid at the extremes of the rating scale', () {
    expect(criteriaForThemes({'endgame'}, 500).problem, isNull);
    expect(criteriaForThemes({'endgame'}, 3100).problem, isNull);
  });
}
