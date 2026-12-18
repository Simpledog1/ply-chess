// Light mode: the eval bar is framed, surfaces separate, and class colours,
// badges and text stay readable (WCAG AA, 4.5:1). Dark mode is not touched.
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/theme/widgets.dart';
import 'package:ply/ui/board/eval_bar.dart';

void main() {
  const light = PlyPalette.light, dark = PlyPalette.dark;

  Future<BuildContext> contextOf(WidgetTester tester, Brightness b) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        theme: plyTheme(b),
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    return ctx;
  }

  group('tokens', () {
    test('the light canvas is a warm stone, deeper than before', () {
      final bg = light.background;
      expect(bg.toARGB32(), inInclusiveRange(0xFFE8E5DF, 0xFFECE9E3));
      // White panels now stand off the canvas, and raised sits between.
      expect(contrastRatio(light.panel, bg), greaterThan(1.15));
      expect(contrastRatio(light.raised, light.panel), greaterThan(1.2));
    });

    test('text and muted text read on every light surface', () {
      for (final s in [light.background, light.panel, light.raised]) {
        expect(contrastRatio(light.text, s), greaterThan(7));
        expect(contrastRatio(light.muted, s), greaterThanOrEqualTo(4.5));
      }
    });

    test('hairlines and control edges are stronger on light', () {
      expect(light.line.a, greaterThan(0.12));
      expect(light.edge.a, greaterThan(light.line.a));
    });

    test('dark tokens are unchanged', () {
      expect(dark.background, const Color(0xFF161512));
      expect(dark.panel, const Color(0xFF1F1E1B));
      expect(dark.raised, const Color(0xFF2A2925));
      expect(dark.line, const Color(0x14FFFFFF));
      expect(dark.text, const Color(0xFFECEAE6));
      expect(dark.muted, const Color(0xFFA8A399));
      expect(dark.edge, dark.line);
    });
  });

  group('move-quality colours', () {
    testWidgets('light text is at least 4.5:1 on every light surface', (
      tester,
    ) async {
      final ctx = await contextOf(tester, Brightness.light);
      for (final c in MoveClass.values) {
        final ink = classInk(ctx, c);
        for (final s in [light.background, light.panel, light.raised]) {
          expect(
            contrastRatio(ink, s),
            greaterThanOrEqualTo(4.5),
            reason: '${c.label} on $s',
          );
        }
      }
    });

    testWidgets('light badge symbols are at least 4.5:1 on their fill', (
      tester,
    ) async {
      final ctx = await contextOf(tester, Brightness.light);
      for (final c in MoveClass.values) {
        final (fill, glyph) = badgeColors(ctx, classColor(c));
        expect(
          contrastRatio(glyph, fill),
          greaterThanOrEqualTo(4.5),
          reason: c.label,
        );
        // The badge keeps its hue (forced moves are grey by design).
        if (c == MoveClass.forced) continue;
        expect(
          HSLColor.fromColor(fill).saturation,
          greaterThan(0.05),
          reason: c.label,
        );
      }
    });

    testWidgets('dark mode keeps the colours and the white symbol', (
      tester,
    ) async {
      final ctx = await contextOf(tester, Brightness.dark);
      for (final c in MoveClass.values) {
        expect(classInk(ctx, c), classColor(c));
        expect(badgeColors(ctx, classColor(c)), (classColor(c), Colors.white));
      }
    });
  });

  group('evaluation bar', () {
    Future<void> show(WidgetTester tester, Brightness b, Eval e, Side side) =>
        tester.pumpWidget(
          MaterialApp(
            theme: plyTheme(b),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  height: 400,
                  child: EvalBar(eval: e, orientation: side),
                ),
              ),
            ),
          ),
        );

    BoxDecoration frame(WidgetTester t) =>
        t
                .widget<Container>(
                  find
                      .descendant(
                        of: find.byType(EvalBar),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .foregroundDecoration!
            as BoxDecoration;

    testWidgets('light: a visible 1px frame, and a mark in the middle', (
      tester,
    ) async {
      await show(tester, Brightness.light, const Eval.cp(0), Side.white);
      final border = frame(tester).border! as Border;
      expect(border.top.width, 1);
      expect(border.top.color.a, greaterThan(0.3));
      // The even mark is a 1px line across the middle.
      final mark = tester.getRect(find.byType(ColoredBox).last);
      final bar = tester.getRect(find.byType(EvalBar));
      expect(mark.height, 1);
      expect(mark.center.dy, closeTo(bar.center.dy, 1));
    });

    testWidgets('dark: no frame is drawn, the bar keeps its colours', (
      tester,
    ) async {
      await show(tester, Brightness.dark, const Eval.cp(0), Side.white);
      final border = frame(tester).border! as Border;
      expect(border.top.color.a, 0);
    });

    for (final side in Side.values) {
      testWidgets('the score is readable on its half, board ${side.name} at '
          'the bottom', (tester) async {
        for (final (e, whiteAhead) in [
          (const Eval.cp(300), true),
          (const Eval.cp(-300), false),
        ]) {
          await show(tester, Brightness.light, e, side);
          final text = tester.widget<Text>(find.byType(Text));
          final half = whiteAhead
              ? const Color(0xFFFFFFFF)
              : const Color(0xFF2E2E2E);
          expect(
            contrastRatio(text.style!.color!, half),
            greaterThanOrEqualTo(7),
            reason: 'white ahead: $whiteAhead',
          );
          // It sits inside the half that is ahead: White's end of the bar is
          // the bottom with White at the bottom, else the top.
          final bar = tester.getRect(find.byType(EvalBar));
          final at = tester.getCenter(find.byType(Text));
          final whiteBottom = side == Side.white;
          final aheadBottom = whiteAhead == whiteBottom;
          expect(at.dy > bar.center.dy, aheadBottom);
        }
      });
    }
  });

  group('controls', () {
    test(
      'light segmented controls: a darker track and a white, edged pill',
      () {
        final style = plyTheme(Brightness.light).segmentedButtonTheme.style!;
        final on = {WidgetState.selected}, off = <WidgetState>{};
        expect(style.backgroundColor!.resolve(on), light.panel);
        expect(style.backgroundColor!.resolve(off), light.raised);
        final edgeOn = style.side!.resolve(on)!,
            edgeOff = style.side!.resolve(off)!;
        expect(edgeOn.width, 1);
        expect(edgeOn.color.a, greaterThan(edgeOff.color.a));
      },
    );

    test('light inputs have an edge, dark inputs do not', () {
      final l =
          plyTheme(Brightness.light).inputDecorationTheme.border!
              as OutlineInputBorder;
      final d =
          plyTheme(Brightness.dark).inputDecorationTheme.border!
              as OutlineInputBorder;
      expect(l.borderSide.style, BorderStyle.solid);
      expect(l.borderSide.color, light.edge);
      expect(d.borderSide, BorderSide.none);
    });

    testWidgets('light tabs show the chosen one as an edged white pill', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: plyTheme(Brightness.light),
          home: Scaffold(
            body: PlyTabs<int>(
              tabs: const {0: 'Report', 1: 'Analysis'},
              selected: 0,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      final pill = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.color == light.panel && d.border != null);
      expect(pill, hasLength(1));
    });
  });
}
