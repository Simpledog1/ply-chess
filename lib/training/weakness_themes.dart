import 'custom_collection.dart';

const _themesByWeakness = <String, Set<String>>{
  'Tactics': {
    'fork',
    'pin',
    'skewer',
    'discoveredAttack',
    'discoveredCheck',
    'hangingPiece',
    'mate',
    'doubleCheck',
  },
  'Defence': {'defensiveMove', 'trappedPiece'},
  'Converting advantages': {'advantage', 'crushing'},
  'Opening': {'opening'},
  'Quiet middlegames': {'quietMove', 'middlegame'},
  'Endgame': {'endgame'},
};

/// Puzzle themes that practise an Insights weakness (by its title); empty
/// when there is no matching training.
Set<String> themesForWeakness(String title) => _themesByWeakness[title] ?? {};

/// A custom collection for the weakness: 50 puzzles from a little below to a
/// little above [estimate] (the puzzle rating), or null for an unknown
/// weakness.
CustomCriteria? criteriaForWeakness(String title, double estimate) {
  final themes = themesForWeakness(title);
  if (themes.isEmpty) return null;
  int round50(double v) => ((v / 50).round() * 50).clamp(
    CustomCriteria.lowestRating,
    CustomCriteria.highestRating,
  );
  return CustomCriteria(
    size: 50,
    minRating: round50(estimate - 200),
    maxRating: round50(estimate + 100),
    themes: themes,
  );
}

/// The Insights weakness titles that have puzzle themes.
Iterable<String> get weaknessTitles => _themesByWeakness.keys;
