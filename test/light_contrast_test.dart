// Catppuccin Mocha (dark) and Latte (light): text, badges and class colours
// read on every surface (WCAG AA, 4.5:1), and light mode's surfaces, controls
// and eval bar keep their edges.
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

  PlyPalette paletteOf(Brightness b) => b == Brightness.dark ? dark : light;
  List<Color> surfacesOf(PlyPalette p) => [
    p.sidebar,
    p.background,
    p.panel,
    p.card,
    p.menu,
    p.raised,
  ];

  group('tokens', () {
    test('are Catppuccin Mocha in dark mode', () {
      expect(dark.sidebar, const Color(0xFF11111B));
      expect(dark.background, const Color(0xFF181825));
      expect(dark.panel, const Color(0xFF1E1E2E));
      expect(dark.raised, const Color(0xFF313244));
      expect(dark.line, const Color(0xFF45475A));
      expect(dark.text, const Color(0xFFCDD6F4));
      expect(dark.muted, const Color(0xFFA6ADC8));
      expect(accentDark, const Color(0xFFCBA6F7));
    });

    test('are Catppuccin Latte in light mode', () {
      expect(light.sidebar, const Color(0xFFE6E9EF));
      expect(light.background, const Color(0xFFEFF1F5));
      expect(light.panel, const Color(0xFFFFFFFF));
      expect(light.raised, const Color(0xFFCCD0DA));
      expect(light.line, const Color(0xFFBCC0CC));
      expect(light.text, const Color(0xFF4C4F69));
      expect(light.muted, const Color(0xFF5C5F77));
      expect(accentLight, const Color(0xFF8839EF));
    });

    test('control edges are 3:1 on light cards', () {
      expect(contrastRatio(light.edge, light.panel), greaterThan(3));
    });
  });

  for (final b in Brightness.values) {
    final p = paletteOf(b);
    group('${b.name} contrast', () {
      test('text and muted text read on every surface', () {
        for (final s in surfacesOf(p)) {
          expect(contrastRatio(p.text, s), greaterThanOrEqualTo(4.5));
          expect(contrastRatio(p.mutedOn(s), s), greaterThanOrEqualTo(4.5));
        }
        // Where plain muted text is used without asking.
        for (final s in [p.sidebar, p.background, p.panel, p.card, p.menu]) {
          expect(contrastRatio(p.muted, s), greaterThanOrEqualTo(4.5));
        }
      });

      test('buttons, links, errors and snack bars read', () {
        final s = plyTheme(b).colorScheme;
        for (final (ink, fill) in [
          (s.onPrimary, s.primary),
          (s.onPrimaryContainer, s.primaryContainer),
          (s.onSecondaryContainer, s.secondaryContainer),
          (s.onError, s.error),
          (s.onInverseSurface, s.inverseSurface),
          (s.error, p.panel),
          (s.error, p.background),
          (s.primary, p.panel),
          (s.primary, p.background),
        ]) {
          expect(
            contrastRatio(ink, fill),
            greaterThanOrEqualTo(4.5),
            reason: '$ink on $fill',
          );
        }
        // The chosen section's icon.
        expect(contrastRatio(s.primary, p.raised), greaterThanOrEqualTo(3));
      });

      testWidgets('move ratings read as text on every surface', (tester) async {
        final ctx = await contextOf(tester, b);
        for (final c in MoveClass.values) {
          for (final s in surfacesOf(p)) {
            expect(
              contrastRatio(classInk(ctx, c), s),
              greaterThanOrEqualTo(4.5),
              reason: '${c.label} on $s',
            );
          }
        }
      });

      testWidgets('badge symbols read on their fill, which keeps its hue', (
        tester,
      ) async {
        final ctx = await contextOf(tester, b);
        for (final c in MoveClass.values) {
          final (fill, glyph) = badgeColors(classColor(ctx, c));
          expect(
            contrastRatio(glyph, fill),
            greaterThanOrEqualTo(4.5),
            reason: c.label,
          );
          expect(
            HSLColor.fromColor(fill).saturation,
            greaterThan(0.05),
            reason: c.label,
          );
        }
      });

      test('all text takes the palette colour', () {
        final t = plyTheme(b).textTheme;
        for (final style in [
          t.headlineSmall,
          t.titleLarge,
          t.titleMedium,
          t.titleSmall,
          t.bodyLarge,
          t.bodyMedium,
          t.bodySmall,
          t.labelLarge,
          t.labelSmall,
        ]) {
          expect(style!.color, p.text);
        }
      });

      test('inputs take a Mauve border on focus', () {
        final border =
            plyTheme(b).inputDecorationTheme.focusedBorder!
                as OutlineInputBorder;
        expect(border.borderSide.color, plyTheme(b).colorScheme.primary);
      });

      testWidgets('the current puzzle has a Mauve ring', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: plyTheme(b),
            home: const ResultSquare(tooltip: 'x', current: true),
          ),
        );
        final box = tester.widget<Container>(
          find.descendant(
            of: find.byType(ResultSquare),
            matching: find.byType(Container),
          ),
        );
        final border = (box.decoration! as BoxDecoration).border! as Border;
        expect(border.top.color, plyTheme(b).colorScheme.primary);
        expect(border.top.width, 2);
      });
    });
  }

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
        expect(
          contrastRatio(edgeOn.color, light.panel),
          greaterThan(contrastRatio(edgeOff.color, light.panel)),
        );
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
