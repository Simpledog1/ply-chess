import 'puzzle.dart';
import 'training_store.dart';

/// Puzzles of [c] that were not solved first try in at least two attempts
/// (so in two cycles), in the collection's order, minus the ones the leech
/// drill has already cleared (`meta['leechCleared']`).
List<Puzzle> leeches(TrainingCollection c) {
  final cleared = {
    if (c.meta['leechCleared'] case final List l) ...l.whereType<String>(),
  };
  final misses = <String, int>{};
  for (final cycle in c.cycles) {
    for (final a in cycle.attempts) {
      if (a.firstTryCorrect) continue;
      misses[a.puzzleId] = (misses[a.puzzleId] ?? 0) + 1;
    }
  }
  return [
    for (final p in c.puzzles)
      if ((misses[p.id] ?? 0) >= 2 && !cleared.contains(p.id)) p,
  ];
}

/// A short drill over leeches: each puzzle must be solved first try [clean]
/// times in a row. A miss resets its count and puts it back after [gap]
/// other puzzles (at the end when fewer are left).
class LeechRun {
  LeechRun(List<Puzzle> puzzles, {this.gap = 3, this.clean = 2})
    : total = puzzles.length,
      _queue = [...puzzles];

  final int gap;
  final int clean;

  /// How many puzzles the run started with.
  final int total;
  final List<Puzzle> _queue;
  final _streak = <String, int>{};
  final cleared = <String>{};

  Puzzle? get current => _queue.isEmpty ? null : _queue.first;

  /// Ids still to clear, the current one first.
  List<String> get queue => [for (final p in _queue) p.id];

  bool get done => _queue.isEmpty;

  /// Records how the current puzzle went.
  void record(bool firstTry) {
    if (_queue.isEmpty) return;
    final p = _queue.removeAt(0);
    if (firstTry) {
      final n = (_streak[p.id] ?? 0) + 1;
      _streak[p.id] = n;
      if (n >= clean) {
        cleared.add(p.id);
        return;
      }
    } else {
      _streak[p.id] = 0;
    }
    _queue.insert(gap < _queue.length ? gap : _queue.length, p);
  }
}
