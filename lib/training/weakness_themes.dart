import 'custom_collection.dart';
import 'recommender.dart';
import 'training_stats.dart';
import 'training_store.dart';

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

/// Tags carried by most puzzles, whatever they teach.
const _broad = {'advantage', 'crushing', 'middlegame'};

/// Results of the [attempts] that practise an Insights weakness. Empty for
/// one that only broad tags stand for: that would just be the overall rate.
AttemptSummary puzzlesForWeakness(String title, List<Attempt> attempts) {
  final themes = themesForWeakness(title).difference(_broad);
  return AttemptSummary([
    for (final a in attempts)
      if (a.themes.any(themes.contains)) a,
  ]);
}

/// The themes to train next: those weak in puzzles and, for each weakness in
/// the player's games ([gameWeaknesses], clearest first), its theme that goes
/// worst in puzzles. The two take turns, so neither crowds the other out.
List<String> themesToTrain(
  List<Attempt> firstExposures,
  List<String> gameWeaknesses, {
  RecommenderConfig config = const RecommenderConfig(),
}) {
  final fromPuzzles = weakThemes(firstExposures, config: config);
  final stats = themeStats(firstExposures, motifsOnly: false);
  final overall = (AttemptSummary(firstExposures).firstTryRate ?? 0) / 100;
  // Without a fair sample a theme counts as average.
  double rate(String theme) {
    final s = stats[theme];
    return s == null || s.attempts < config.minThemeAttempts
        ? overall
        : s.firstTryRate;
  }

  final fromGames = [
    for (final w in gameWeaknesses)
      if (themesForWeakness(w).isNotEmpty)
        themesForWeakness(w).reduce((a, b) => rate(b) < rate(a) ? b : a),
  ];
  final out = <String>{};
  for (var i = 0; i < config.maxWeakThemes; i++) {
    if (i < fromPuzzles.length) out.add(fromPuzzles[i]);
    if (i < fromGames.length) out.add(fromGames[i]);
  }
  return out.take(config.maxWeakThemes).toList();
}

/// A custom collection of [size] puzzles (50 unless asked) with any of
/// [themes], from 200 below to 100 above [estimate] (the puzzle rating),
/// rounded to 50 and kept inside the allowed ratings and sizes.
CustomCriteria criteriaForThemes(
  Set<String> themes,
  double estimate, {
  int size = 50,
}) {
  int round50(double v) => ((v / 50).round() * 50).clamp(
    CustomCriteria.lowestRating,
    CustomCriteria.highestRating,
  );
  return CustomCriteria(
    size: size.clamp(CustomCriteria.minSize, CustomCriteria.maxSize),
    minRating: round50(estimate - 200),
    maxRating: round50(estimate + 100),
    themes: themes,
  );
}

/// The Insights weakness titles that have puzzle themes.
Iterable<String> get weaknessTitles => _themesByWeakness.keys;
