/// What the Today screen shows, worked out from saved games and training.
library;

import '../analysis/habits.dart';
import '../online/online_games.dart' show OnlineGame;
import '../storage/game_store.dart';
import 'training_store.dart';

/// Woodpecker puzzles suggested for one day.
const woodpeckerBlock = 15;

/// What the first cycle of [size] puzzles asks for at [woodpeckerBlock] a day:
/// minutes a day, at half a minute to a minute each, and how many days.
({int from, int to, int days}) woodpeckerPace(int size) {
  final block = size < woodpeckerBlock ? size : woodpeckerBlock;
  return (
    from: (block / 2).ceil(),
    to: block,
    days: (size / woodpeckerBlock).ceil(),
  );
}

/// Games the "recent" rate of a habit is measured over.
const recentHabitGames = 10;

/// Games searched for an opening that keeps going wrong, and how many of them
/// it must have gone wrong in.
const openingLeakGames = 20;
const openingLeakMin = 3;

bool sameDay(DateTime a, DateTime b) {
  final x = a.toLocal(), y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// The game played last. Games whose side is unknown count only when there is
/// nothing else.
SavedGame? latestGame(Iterable<SavedGame> games) {
  final mine = games.where((g) => g.myColor != null);
  SavedGame? last;
  DateTime? at;
  for (final g in mine.isEmpty ? games : mine) {
    final t = OnlineGame(g.game).playedAt ?? g.addedAt;
    // The same start time (only a date is known): the one added last.
    if (at == null ||
        t.isAfter(at) ||
        t.isAtSameMomentAs(at) && g.addedAt.isAfter(last!.addedAt)) {
      last = g;
      at = t;
    }
  }
  return last;
}

List<T> _last<T>(List<T> l, int n) =>
    l.length <= n ? l : l.sublist(l.length - n);

/// How often the habit went wrong in the last [recentHabitGames] of [games]
/// (oldest first), and how many games that was.
({int games, int exposed, int hits}) recentHabit(
  List<(SavedGame, GameHabits)> games,
  HabitId habit,
  String key,
) {
  final last = _last(games, recentHabitGames);
  var exposed = 0, hits = 0;
  for (final (_, h) in last) {
    for (final o in h[habit] ?? const <Obs>[]) {
      if (!o.trigger || o.key != key) continue;
      exposed++;
      if (o.hit) hits++;
    }
  }
  return (games: last.length, exposed: exposed, hits: hits);
}

/// The opening whose first moves out of theory went wrong in at least
/// [openingLeakMin] of the last [openingLeakGames] of [games] (oldest first).
HabitStat? openingLeak(List<(SavedGame, GameHabits)> games) {
  HabitStat? worst;
  final last = _last(games, openingLeakGames);
  for (final s in aggregateHabits([for (final (g, h) in last) (g.id, h)])) {
    if (s.habit != HabitId.outOfBook || s.games < openingLeakMin) continue;
    if (s.key.endsWith('|Unnamed opening')) continue;
    if (worst == null || s.games > worst.games) worst = s;
  }
  return worst;
}

/// The day's Woodpecker block: puzzles of [c] done today and still to do.
({int done, int left}) woodpeckerToday(TrainingCollection c, DateTime now) {
  final done = [
    for (final cycle in c.cycles)
      for (final a in cycle.attempts)
        if (sameDay(a.completedAt, now)) a,
  ].length;
  final remaining = c.currentCycle?.remaining ?? 0;
  return (done: done, left: (woodpeckerBlock - done).clamp(0, remaining));
}
