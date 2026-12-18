import 'package:flutter/foundation.dart';

import '../storage/game_store.dart';
import 'insights.dart';
import 'review.dart';

/// Keeps the Insights report up to date without doing the work while a screen
/// builds. Each game is analysed once (see [InsightsCache]); new games are
/// analysed in short slices so the screen stays responsive, and the report is
/// published after each slice.
class InsightsController extends ChangeNotifier {
  InsightsController({InsightsCache? cache, this.sliceMs = 12})
    : cache = cache ?? InsightsCache();

  final InsightsCache cache;

  /// How long one slice may run before it yields to the UI.
  final int sliceMs;

  /// The latest complete report; null until the first one is ready.
  Insights? insights;

  /// True while games are still being analysed.
  bool working = false;

  int _run = 0;
  bool _disposed = false;

  /// Starts (or restarts) a refresh for [games]. The first slice runs now, so
  /// small sets of games are ready immediately.
  void refresh(
    List<SavedGame> games,
    Thresholds t, {
    ClassOptions options = const ClassOptions(),
    OpeningLookup? book,
  }) {
    final run = ++_run;
    final usable = [
      for (final g in games)
        if (g.myColor != null &&
            g.review != null &&
            g.review!.complete &&
            g.review!.matches(g.game))
          g,
    ];
    cache.keepOnly({for (final g in usable) cache.keyOf(g, t, options, book)});
    _slice(run, usable, t, options, book);
  }

  void _slice(
    int run,
    List<SavedGame> usable,
    Thresholds t,
    ClassOptions options,
    OpeningLookup? book,
  ) {
    if (_disposed || run != _run) return;
    final clock = Stopwatch()..start();
    var done = true;
    for (final g in usable) {
      if (cache.peek(g, t, options, book) != null) continue;
      cache.get(g, t, options, book);
      if (clock.elapsedMilliseconds >= sliceMs) {
        done = false;
        break;
      }
    }
    working = !done;
    // The report is only replaced once every game is analysed, so it never
    // shows a half-finished picture.
    if (done) {
      insights = Insights.compute(
        usable,
        t,
        options: options,
        book: book,
        analyse: (g) => cache.peek(g, t, options, book)!,
      );
    }
    notifyListeners();
    if (!done) {
      Future<void>.delayed(
        Duration.zero,
        () => _slice(run, usable, t, options, book),
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Analyses kept for the whole run of the app, so leaving and re-opening
/// Insights does not repeat the work.
final sharedInsightsCache = InsightsCache();
