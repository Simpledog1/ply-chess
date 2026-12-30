import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habit_copy.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/analysis/insights.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/ui/insights_habits.dart';

import 'real_fonts.dart';

HabitStat stat(HabitId h, [String key = '']) => HabitStat(
  habit: h,
  key: key,
  exposed: 20,
  hits: 8,
  games: 6,
  exposedGames: 6,
  compN: 100,
  compHits: 10,
  compGames: 6,
);

void main() {
  setUpAll(loadRealFonts);

  final stats = [
    stat(HabitId.outOfBook, 'White|Italian Game'),
    stat(HabitId.pieceBlindSpot, 'knight'),
    stat(HabitId.domino),
  ];

  Future<void> show(WidgetTester tester, double width, double scale) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: plyTheme(Brightness.dark),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: Column(
                    children: [
                      for (final s in stats)
                        HabitRow(
                          stat: s,
                          focus: null,
                          reviewedGames: 20,
                          open: false,
                          onToggle: () {},
                        ),
                      GatheringList(
                        stats: stats,
                        ins: Insights.compute(const [], const Thresholds()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.textContaining('Still gathering data'));
    await tester.pumpAndSettle();
  }

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('habit names show whole on a phone at $scale times the text', (
      tester,
    ) async {
      await show(tester, 300, scale);
      for (final s in stats) {
        final names = find.text(habitTitle(s));
        // Once in its row, once under "Still gathering data".
        expect(names, findsNWidgets(2));
        for (final e in names.evaluate()) {
          final text = e.findRenderObject()! as RenderParagraph;
          expect(text.didExceedMaxLines, isFalse, reason: habitTitle(s));
        }
      }
    });
  }

  testWidgets('on a wide window the numbers stay beside the name', (
    tester,
  ) async {
    await show(tester, 720, 1);
    final row = find.byType(HabitRow).first;
    final name = find.descendant(
      of: row,
      matching: find.text(habitTitle(stats.first)),
    );
    final rates = find.descendant(of: row, matching: find.text('40% vs 10%'));
    expect(
      tester.getCenter(rates).dy,
      moreOrLessEquals(tester.getCenter(name).dy, epsilon: 2),
    );
    expect(tester.getRect(rates).left, greaterThan(tester.getRect(name).right));
  });
}
