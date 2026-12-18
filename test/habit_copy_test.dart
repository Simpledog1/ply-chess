import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habit_copy.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/ui/insights_habits.dart';

HabitStat stat(
  HabitId h, {
  String key = '',
  int exposed = 20,
  int hits = 8,
  int games = 6,
  int compN = 100,
  int compHits = 10,
}) => HabitStat(
  habit: h,
  key: key,
  exposed: exposed,
  hits: hits,
  games: games,
  exposedGames: games,
  compN: compN,
  compHits: compHits,
  compGames: games,
);

void main() {
  test('every habit has a headline built from its own numbers', () {
    for (final h in HabitId.values) {
      final key = switch (h) {
        HabitId.outOfBook => 'White|Italian Game',
        HabitId.pieceBlindSpot => 'knight',
        HabitId.colourGap => 'Black',
        _ => '',
      };
      final text = habitHeadline(stat(h, key: key));
      expect(text, isNotEmpty, reason: h.name);
      expect(text, isNot(contains('null')), reason: h.name);
    }
    expect(
      habitHeadline(stat(HabitId.impulse, hits: 7, games: 6)),
      'You rush critical moves: 7 errors in under 5 seconds across 6 games.',
    );
    expect(
      habitHeadline(stat(HabitId.impulse, hits: 1, games: 1)),
      'You rush critical moves: 1 error in under 5 seconds across 1 game.',
    );
  });

  test('titles name the bucket, and rates read as plain percentages', () {
    expect(
      habitTitle(stat(HabitId.outOfBook, key: 'White|Italian Game')),
      'First moves out of theory · White · Italian Game',
    );
    expect(
      habitTitle(stat(HabitId.pieceBlindSpot, key: 'knight')),
      'Piece blind spot · Knight',
    );
    expect(habitTitle(stat(HabitId.domino)), 'Second mistakes');
    expect(
      habitRateLine(
        stat(HabitId.domino, exposed: 20, hits: 8, compN: 100, compHits: 10),
      ),
      '40% (8 of 20) against 10% in comparable moves',
    );
  });

  test('estimated habits say so, and clock habits are honest about drills', () {
    expect(habitExplain(stat(HabitId.ignoredThreat)), contains('Estimated'));
    expect(
      habitExplain(stat(HabitId.reflexiveTrade)),
      isNot(contains('Estimated')),
    );
    expect(
      habitExplain(stat(HabitId.timeTrouble)),
      contains('does not train clock management'),
    );
    expect(habitExplain(stat(HabitId.domino)), contains('not how you react'));
  });

  test('gathering progress shows what is still missing', () {
    expect(
      gatherProgress(stat(HabitId.domino, exposed: 4), 8, 0).text,
      '4 / 10 positions',
    );
    expect(
      gatherProgress(stat(HabitId.impulse, exposed: 4), 8, 0).text,
      'needs clock times',
    );
    expect(
      gatherProgress(stat(HabitId.impulse, exposed: 4), 8, 3).text,
      '4 / 10 positions',
    );
    expect(
      gatherProgress(stat(HabitId.domino, exposed: 30, compN: 7), 8, 0).text,
      'comparison 7 / 20 moves',
    );
    expect(gatherProgress(stat(HabitId.domino), 3, 0).text, '3 / 5 games');
    expect(
      gatherProgress(stat(HabitId.domino, exposed: 5), 8, 0).fraction,
      0.5,
    );
  });
}
