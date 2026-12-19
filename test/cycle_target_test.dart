// Time targets for cycles two and three: shown, never enforced.
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/puzzle.dart';
import 'package:ply/training/recommender.dart';
import 'package:ply/training/training_store.dart';

import 'training_test.dart' show attempt, pack;

void main() {
  final ps = pack.take(10).toList();

  /// A collection whose cycle 1 holds [made] attempts, in play order.
  TrainingCollection collection(
    Attempt Function(Puzzle p, int i) made, {
    int solvedCount = 10,
  }) {
    final order = cycleOrder(ps, 1);
    final byId = {for (final p in ps) p.id: p};
    return TrainingCollection(
      id: 'c1',
      number: 1,
      puzzles: ps,
      targetRating: 1400,
      cycles: [
        TrainingCycle(
          number: 1,
          seed: 1,
          order: order,
          status: CycleStatus.completed,
          attempts: [
            for (var i = 0; i < solvedCount; i++) made(byId[order[i]]!, i),
          ],
        ),
      ],
    );
  }

  test('cycle 2 aims for 60% of the cycle-1 median, cycle 3 for 40%', () {
    final c = collection((p, i) => attempt(p, ms: 20000));
    expect(cycleTimeTarget(c, 1), isNull);
    expect(cycleTimeTarget(c, 2), const Duration(seconds: 12));
    expect(cycleTimeTarget(c, 3), const Duration(seconds: 8));
  });

  test('no target when cycle 1 has too few solved puzzles', () {
    final few = collection(
      (p, i) => attempt(p, solved: i < 4, skipped: i >= 4),
    );
    expect(cycleTimeTarget(few, 2), isNull);
    final none = collection((p, i) => attempt(p), solvedCount: 0);
    expect(cycleTimeTarget(none, 2), isNull);
    final noCycle = TrainingCollection(
      id: 'c2',
      number: 2,
      puzzles: ps,
      targetRating: 1400,
    );
    expect(cycleTimeTarget(noCycle, 2), isNull);
  });

  test('a target is never below five seconds', () {
    final c = collection((p, i) => attempt(p, ms: 6000));
    expect(cycleTimeTarget(c, 3), const Duration(seconds: 5));
  });

  test('on target counts only first-try solves within the target', () {
    final ps3 = ps.take(4).toList();
    final attempts = [
      attempt(ps3[0], ms: 10000),
      attempt(ps3[1], ms: 12000),
      attempt(ps3[2], ms: 13000),
      attempt(ps3[3], first: false, ms: 5000),
    ];
    expect(onTargetCount(attempts, const Duration(seconds: 12)), 2);
  });

  test('the summary line says how the cycle is going', () {
    final c = collection((p, i) => attempt(p, ms: 20000));
    final cycle2 = TrainingCycle(number: 2, seed: 2, order: cycleOrder(ps, 2));
    expect(
      cycleTargetSummary(c, cycle2),
      'Aim for 12 s or less per puzzle.',
    );
    for (var i = 0; i < 10; i++) {
      final p = ps.firstWhere((x) => x.id == cycle2.order[i]);
      cycle2.attempts.add(attempt(p, ms: i < 3 ? 9000 : 15000));
    }
    expect(
      cycleTargetSummary(c, cycle2),
      'Aim for 12 s or less per puzzle: 3 of 10 on target.',
    );
    expect(cycleTargetSummary(c, c.cycles.first), isNull);
  });
}
