import 'dart:math' as math;

import 'puzzle.dart';
import 'recommender.dart';

/// What a player asks for when building their own collection.
class CustomCriteria {
  const CustomCriteria({
    required this.size,
    required this.minRating,
    required this.maxRating,
    this.themes = const {},
    this.allowReuse = false,
  });

  static const minSize = 10;
  static const maxSize = 1000;
  static const lowestRating = 400;
  static const highestRating = 3200;

  final int size;
  final int minRating;
  final int maxRating;

  /// A puzzle needs at least one of these themes; empty means any theme.
  final Set<String> themes;

  /// Allow puzzles already used in earlier collections.
  final bool allowReuse;

  /// Why these criteria cannot be used, or null when they can.
  String? get problem {
    if (size < minSize || size > maxSize) {
      return 'Choose between $minSize and $maxSize puzzles.';
    }
    if (minRating < lowestRating || maxRating > highestRating) {
      return 'Ratings go from $lowestRating to $highestRating.';
    }
    if (minRating > maxRating) {
      return 'The lowest rating is above the highest.';
    }
    return null;
  }

  CustomCriteria copyWith({
    int? size,
    int? minRating,
    int? maxRating,
    Set<String>? themes,
    bool? allowReuse,
  }) => CustomCriteria(
    size: size ?? this.size,
    minRating: minRating ?? this.minRating,
    maxRating: maxRating ?? this.maxRating,
    themes: themes ?? this.themes,
    allowReuse: allowReuse ?? this.allowReuse,
  );
}

bool _fits(Puzzle p, CustomCriteria c) =>
    p.rating >= c.minRating &&
    p.rating <= c.maxRating &&
    (c.themes.isEmpty || p.themes.any(c.themes.contains));

/// Puzzles that fit [c]; those in [used] only when reuse is allowed.
List<Puzzle> matchingPuzzles(
  Iterable<Puzzle> catalogue,
  CustomCriteria c,
  Set<String> used,
) => [
  for (final p in catalogue)
    if (_fits(p, c) && (c.allowReuse || !used.contains(p.id))) p,
];

/// Builds a collection of exactly `criteria.size` puzzles, or returns a
/// [Shortage] saying how many fit. With no themes chosen the mix is spread
/// like the automatic collections (no main theme above about 12%).
Object buildCustomCollection({
  required Iterable<Puzzle> catalogue,
  required CustomCriteria criteria,
  Set<String> used = const {},
  int seed = 1,
}) {
  final size = criteria.size;
  final pool = matchingPuzzles(catalogue, criteria, used);
  if (pool.length < size) {
    final all = catalogue.where((p) => _fits(p, criteria)).length;
    return Shortage(
      wanted: size,
      available: pool.length,
      availableWithReuse: all,
    );
  }
  final rng = math.Random(seed);
  pool.shuffle(rng);
  final picked = <Puzzle>[];
  if (criteria.themes.isNotEmpty) {
    picked.addAll(pool.take(size));
  } else {
    final cap = math.max(2, (size * 0.12).ceil());
    final perTheme = <String, int>{};
    for (final relax in [false, true]) {
      for (final p in pool) {
        if (picked.length >= size) break;
        if (picked.contains(p)) continue;
        final n = perTheme[p.primaryTheme] ?? 0;
        if (!relax && n >= cap) continue;
        picked.add(p);
        perTheme[p.primaryTheme] = n + 1;
      }
    }
  }
  final targeted = criteria.themes.isEmpty ? 0 : picked.length;
  return CollectionPlan(
    puzzles: picked,
    center: ((criteria.minRating + criteria.maxRating) / 2).round(),
    halfWidth: ((criteria.maxRating - criteria.minRating) / 2).round(),
    general: picked.length - targeted,
    targeted: targeted,
    targetThemes: criteria.themes.toList()..sort(),
    reusesOldPuzzles: picked.any((p) => used.contains(p.id)),
  );
}

/// How far past the asked ratings a widened set may reach, on each side.
const widestExtra = 500;

/// [buildCustomCollection], but when too few puzzles fit the asked ratings the
/// range grows by 100 on both sides, up to [widestExtra], until the collection
/// fills. Every closer puzzle is kept; only the rest comes from further out.
Object buildWidenedCollection({
  required Iterable<Puzzle> catalogue,
  required CustomCriteria criteria,
  Set<String> used = const {},
  int seed = 1,
}) {
  final size = criteria.size;
  var range = criteria;
  var closer = <Puzzle>[];
  for (var extra = 0; ; extra += 100) {
    range = criteria.copyWith(
      minRating: math.max(
        CustomCriteria.lowestRating,
        criteria.minRating - extra,
      ),
      maxRating: math.min(
        CustomCriteria.highestRating,
        criteria.maxRating + extra,
      ),
    );
    final pool = matchingPuzzles(catalogue, range, used);
    if (pool.length >= size) {
      if (extra == 0) break;
      final kept = {for (final p in closer) p.id};
      final further = [
        for (final p in pool)
          if (!kept.contains(p.id)) p,
      ]..shuffle(math.Random(seed));
      final picked = [...closer, ...further.take(size - closer.length)];
      return CollectionPlan(
        puzzles: picked,
        center: ((range.minRating + range.maxRating) / 2).round(),
        halfWidth: ((range.maxRating - range.minRating) / 2).round(),
        general: 0,
        targeted: picked.length,
        targetThemes: criteria.themes.toList()..sort(),
        reusesOldPuzzles: picked.any((p) => used.contains(p.id)),
        widened: true,
      );
    }
    if (extra >= widestExtra) break;
    closer = pool;
  }
  // Fits as asked, or does not fit at all: the plain rules say which.
  return buildCustomCollection(
    catalogue: catalogue,
    criteria: range,
    used: used,
    seed: seed,
  );
}
