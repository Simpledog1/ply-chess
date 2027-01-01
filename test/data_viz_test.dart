// The shared chart widgets: honest scales, labels that never collide, and
// charts that answer the pointer.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/theme/ply_data_viz.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/theme/widgets.dart';
import 'package:ply/ui/insights_cards.dart' show phaseExtremes;
import 'package:ply/ui/insights_charts.dart' show TrendChart;
import 'package:ply/ui/insights_focus.dart' show RateBars;

import 'real_fonts.dart';

Future<void> show(
  WidgetTester tester,
  Widget child, {
  Brightness theme = Brightness.dark,
  double width = 400,
  bool still = false,
}) => tester.pumpWidget(
  MaterialApp(
    theme: plyTheme(theme),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  ),
);

/// The width of [bar]'s coloured part, as painted.
double filled(WidgetTester tester, Finder bar) {
  final rects = <RRect>[];
  final paint = tester.renderObject(
    find.descendant(of: bar, matching: find.byType(CustomPaint)),
  );
  expect(
    paint,
    paints..everything((method, args) {
      if (method == #drawRRect) rects.add(args.first as RRect);
      return true;
    }),
  );
  return rects[1].width;
}

Future<TestGesture> mouse(WidgetTester tester, Offset at) async {
  final m = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(m.removePointer);
  await m.addPointer(location: Offset.zero);
  await m.moveTo(at);
  await tester.pump();
  return m;
}

void main() {
  setUpAll(loadRealFonts);

  group('bars', () {
    testWidgets('the track ends at the shared ceiling, which is written out', (
      tester,
    ) async {
      await show(
        tester,
        still: true,
        const RateBars([
          ('Before', 0.16, Colors.grey),
          ('Now', 0.60, Colors.blue),
        ], reference: 0.1),
      );
      final bars = find.byType(PlyComparisonBar);
      final track = tester.getSize(bars.first).width;
      expect(filled(tester, bars.at(0)) / track, closeTo(0.16 / 0.8, 0.001));
      expect(filled(tester, bars.at(1)) / track, closeTo(0.60 / 0.8, 0.001));
      expect(find.text('0–80%'), findsOneWidget);
      expect(find.text('10% other moves'), findsOneWidget);
    });

    test('the ceiling leaves room but never cuts a bar short', () {
      for (final (rates, ceiling) in [
        ([0.16, 0.14, 0.11], 0.4),
        ([0.35], 0.4),
        ([0.36], 0.5),
        ([0.10, 0.41], 0.5),
        ([0.52], 0.6),
        ([0.60], 0.8),
        ([0.76], 1.0),
        ([1.0], 1.0),
        (<double>[], 0.4),
      ]) {
        expect(barCeiling(rates), ceiling, reason: '$rates');
      }
      for (var i = 0; i <= 100; i++) {
        expect(barCeiling([i / 100]), greaterThanOrEqualTo(i / 100));
      }
    });

    testWidgets('they grow into place, or stand at once without animations', (
      tester,
    ) async {
      const bar = PlyComparisonBar(fraction: 0.5, color: Colors.blue);
      await show(tester, bar);
      await tester.pump(const Duration(milliseconds: 40));
      final early = filled(tester, find.byType(PlyComparisonBar));
      await tester.pumpAndSettle();
      expect(early, lessThan(200));
      expect(filled(tester, find.byType(PlyComparisonBar)), 200);
      await tester.pumpWidget(const SizedBox());
      await show(tester, bar, still: true);
      expect(filled(tester, find.byType(PlyComparisonBar)), 200);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('the delta badge', () {
    testWidgets('agrees with the rounded figures beside it', (tester) async {
      for (final (from, to, text, icon) in [
        (0.16, 0.17, '1 pt', Icons.arrow_upward),
        (0.20, 0.16, '4 pts', Icons.arrow_downward),
        (0.161, 0.164, '0 pts', Icons.remove), // both read 16%
        (0.164, 0.166, '1 pt', Icons.arrow_upward), // 16% and 17%
      ]) {
        await show(
          tester,
          Center(
            child: PlyDeltaBadge(from: from, to: to),
          ),
        );
        expect(find.text(text), findsOneWidget, reason: '$from to $to');
        expect(find.byIcon(icon), findsOneWidget, reason: '$from to $to');
      }
    });

    for (final b in Brightness.values) {
      testWidgets('reads on a card in ${b.name} mode', (tester) async {
        final panel =
            (b == Brightness.dark ? PlyPalette.dark : PlyPalette.light).panel;
        for (final to in [0.1, 0.2, 0.3]) {
          await show(
            tester,
            Center(child: PlyDeltaBadge(from: 0.2, to: to)),
            theme: b,
          );
          final box = tester
              .widgetList<Container>(
                find.descendant(
                  of: find.byType(PlyDeltaBadge),
                  matching: find.byType(Container),
                ),
              )
              .first;
          final fill = Color.alphaBlend(
            (box.decoration! as BoxDecoration).color!,
            panel,
          );
          final ink = tester
              .widget<Text>(
                find.descendant(
                  of: find.byType(PlyDeltaBadge),
                  matching: find.byType(Text),
                ),
              )
              .style!
              .color!;
          expect(contrastRatio(ink, fill), greaterThanOrEqualTo(4.5));
        }
      });
    }
  });

  test('the accent reads on its buttons and against the page', () {
    for (final b in Brightness.values) {
      final scheme = plyTheme(b).colorScheme;
      expect(contrastRatio(scheme.onPrimary, scheme.primary), greaterThan(4.5));
      expect(contrastRatio(scheme.primary, scheme.surface), greaterThan(3));
    }
  });

  test('the smooth line never leaves the range of its points', () {
    const ys = [40.0, 10.0, 90.0, 90.0, 5.0, 60.0, 61.0, 0.0, 100.0];
    final path = monotonePath([
      for (final (i, y) in ys.indexed) Offset(i * 20.0, y),
    ]);
    final m = path.computeMetrics().single;
    for (var d = 0.0; d <= m.length; d += 0.5) {
      final p = m.getTangentForOffset(d)!.position;
      final i = (p.dx / 20).floor().clamp(0, ys.length - 2);
      final lo = ys[i] < ys[i + 1] ? ys[i] : ys[i + 1];
      final hi = ys[i] < ys[i + 1] ? ys[i + 1] : ys[i];
      expect(p.dy, inInclusiveRange(lo - 0.01, hi + 0.01), reason: 'at $p');
    }
  });

  group('accuracy over time', () {
    List<(DateTime, double, String?)> games(List<double> values) => [
      for (final (i, v) in values.indexed)
        (DateTime(2026, 12, i + 1), v, i == 1 ? 'Moreia' : null),
    ];

    testWidgets('the latest value covers neither the line nor another label', (
      tester,
    ) async {
      for (final last in [60.0, 87.8, 100.0]) {
        await show(tester, TrendChart(games([100, 60, 95, 88, last])));
        await tester.pumpAndSettle();
        final pill = tester.getRect(
          find.byKey(const ValueKey('latest accuracy')),
        );
        final chart = tester.getRect(find.byType(PlySparklineChart));
        // The plot ends 62 px from the right; its last dot is 4 px wide.
        expect(pill.left, greaterThan(chart.right - 62 + 4), reason: '$last');
        expect(chart.contains(pill.topLeft), isTrue);
        expect(chart.contains(pill.bottomRight - const Offset(1, 1)), isTrue);
        for (final t in find.byType(Text).evaluate()) {
          final r = tester.getRect(find.byWidget(t.widget));
          if (pill.contains(r.center)) continue;
          expect(r.overlaps(pill), isFalse, reason: '${t.widget}');
        }
      }
    });

    testWidgets('pointing at a game names it', (tester) async {
      await show(tester, TrendChart(games([80, 91.25, 85])));
      await tester.pumpAndSettle();
      final chart = tester.getRect(find.byType(PlySparklineChart));
      final m = await mouse(
        tester,
        Offset(chart.left + 40 + (chart.width - 102) / 2, chart.center.dy),
      );
      expect(find.text('91.3%'), findsOneWidget);
      expect(find.text('2 Dec · vs. Moreia'), findsOneWidget);
      await m.moveTo(Offset.zero);
      await tester.pump();
      expect(find.text('2 Dec · vs. Moreia'), findsNothing);
    });
  });

  testWidgets('dragging a chart reports each value once, a click just one', (
    tester,
  ) async {
    final clicks = <int>[], scrubs = <int>[];
    await show(
      tester,
      SizedBox(
        height: 90,
        child: PlySparklineChart(
          values: const [0.5, 0.6, 0.2, 0.9, 0.4],
          semanticLabel: 'test',
          insets: EdgeInsets.zero,
          onSelect: clicks.add,
          onScrub: scrubs.add,
        ),
      ),
    );
    final r = tester.getRect(find.byType(PlySparklineChart));
    await tester.tapAt(Offset(r.left + r.width / 4, r.center.dy));
    expect(clicks, [1]);
    expect(scrubs, isEmpty);
    final g = await tester.startGesture(
      r.centerLeft + const Offset(1, 0),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 40; i++) {
      await g.moveBy(const Offset(9.9, 0));
    }
    await g.up();
    expect(scrubs, [0, 1, 2, 3, 4]);
    expect(clicks, [1]);
  });

  testWidgets('a gauge paints its value in full colour over the faint track', (
    tester,
  ) async {
    await show(
      tester,
      still: true,
      const Center(child: PlyRadialGauge(value: 0.9, color: Colors.green)),
    );
    late Paint last;
    expect(
      tester.renderObject(
        find.descendant(
          of: find.byType(PlyRadialGauge),
          matching: find.byType(CustomPaint),
        ),
      ),
      paints..everything((method, args) {
        if (method == #drawArc) last = args.last as Paint;
        return true;
      }),
    );
    expect(last.shader, isNotNull);
    expect(last.color.a, 1);
  });

  testWidgets('pointing at a share of the ring puts it in the middle', (
    tester,
  ) async {
    await show(
      tester,
      const PlyDonutChart(
        figure: '63',
        caption: 'score',
        segments: [
          (label: 'Wins', value: 5, color: Colors.green),
          (label: 'Draws', value: 0, color: Colors.grey),
          (label: 'Losses', value: 3, color: Colors.red),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('63%'), findsOneWidget);
    final ring = tester.getRect(find.byType(PlyDonutChart));
    // Halfway down the right side lie the wins, the left side the losses.
    final m = await mouse(tester, ring.centerLeft + const Offset(92, 0));
    expect(find.text('wins'), findsOneWidget);
    await m.moveTo(ring.centerLeft + const Offset(4, 0));
    await tester.pump();
    expect(find.text('losses'), findsOneWidget);
    expect(find.text('38%'), findsOneWidget);
    await m.moveTo(Offset.zero);
    await tester.pump();
    expect(find.text('score'), findsOneWidget);
  });

  testWidgets('the puzzle matrix tells results apart without colour', (
    tester,
  ) async {
    await show(
      tester,
      const PlyPuzzleMatrix(
        current: 2,
        tiles: [
          (tooltip: 'a', outcome: (Colors.green, null)),
          (tooltip: 'b', outcome: (Colors.red, Icons.close)),
          (tooltip: 'c', outcome: null),
          (tooltip: 'd', outcome: null),
        ],
      ),
    );
    expect(find.byIcon(Icons.close), findsOneWidget);
    final tiles = tester.widgetList<ResultSquare>(find.byType(ResultSquare));
    expect([for (final t in tiles) t.current], [false, false, true, false]);
  });

  test('phases are ranked only on enough moves and a real gap', () {
    const moves = {
      Phase.opening: 150,
      Phase.middlegame: 300,
      Phase.endgame: 180,
    };
    const accuracy = {
      Phase.opening: 89.3,
      Phase.middlegame: 87.3,
      Phase.endgame: 91.7,
    };
    expect(phaseExtremes(accuracy, moves), (Phase.endgame, Phase.middlegame));
    expect(phaseExtremes(accuracy, {...moves, Phase.endgame: 2}), (
      Phase.opening,
      Phase.middlegame,
    ));
    expect(phaseExtremes({for (final p in Phase.values) p: 88.0}, moves), (
      null,
      null,
    ));
    expect(phaseExtremes({Phase.opening: 80.0}, moves), (null, null));
  });
}
