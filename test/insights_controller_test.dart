import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/insights_controller.dart';
import 'package:ply/analysis/review.dart';

import 'insights_test.dart' show scholarsMate;

Future<void> settle(InsightsController c) async {
  while (c.working) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  const t = Thresholds();
  const o = ClassOptions();

  test(
    'games are analysed in slices and the report appears when done',
    () async {
      final c = InsightsController(sliceMs: 0);
      final games = [for (var i = 0; i < 6; i++) scholarsMate('$i')];
      c.refresh(games, t);
      expect(c.working, isTrue);
      expect(c.insights, isNull); // never half a report
      await settle(c);
      expect(c.insights!.reviewedGames, 6);
    },
  );

  test('a new game does not repeat the analysis of the others', () async {
    final c = InsightsController(sliceMs: 0);
    final games = [for (var i = 0; i < 4; i++) scholarsMate('$i')];
    c.refresh(games, t);
    await settle(c);
    final before = [for (final g in games) c.cache.peek(g, t, o, null)];
    expect(before.every((x) => x != null), isTrue);
    final more = [...games, scholarsMate('9')];
    c.refresh(more, t);
    await settle(c);
    expect(c.insights!.reviewedGames, 5);
    for (var i = 0; i < 4; i++) {
      expect(identical(c.cache.peek(games[i], t, o, null), before[i]), isTrue);
    }
  });

  test('a newer refresh replaces one still running', () async {
    final c = InsightsController(sliceMs: 0);
    final games = [for (var i = 0; i < 6; i++) scholarsMate('$i')];
    c.refresh(games, t);
    c.refresh(games.take(3).toList(), t);
    await settle(c);
    expect(c.insights!.reviewedGames, 3);
  });

  test('a removed game is forgotten by the cache', () async {
    final c = InsightsController();
    final games = [for (var i = 0; i < 3; i++) scholarsMate('$i')];
    c.refresh(games, t);
    await settle(c);
    c.refresh(games.take(1).toList(), t);
    await settle(c);
    expect(c.cache.peek(games[2], t, o, null), isNull);
  });
}
