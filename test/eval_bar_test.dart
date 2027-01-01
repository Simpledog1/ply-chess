import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/ui/board/eval_bar.dart';

import 'real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('the whole score shows at $scale times the text size', (
      tester,
    ) async {
      for (final (eval, score) in const [
        (Eval.cp(30), '+0.3'),
        (Eval.cp(-20), '-0.2'),
        (Eval.cp(980), '+9.8'),
        (Eval.cp(-1240), '-12'),
        (Eval.mate(12, whiteMates: true), 'M12'),
        (Eval.mate(0, whiteMates: false), '0-1'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: plyTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Material(
                child: Center(
                  child: SizedBox(
                    height: 400,
                    child: EvalBar(eval: eval, orientation: Side.white),
                  ),
                ),
              ),
            ),
          ),
        );
        final bar = tester.getRect(find.byType(EvalBar));
        final paragraph = find.text(score);
        // As drawn, after any shrinking.
        final drawn = tester.getRect(paragraph);
        expect(bar.width, 24);
        expect(drawn.left, greaterThanOrEqualTo(bar.left), reason: score);
        expect(drawn.right, lessThanOrEqualTo(bar.right), reason: score);
        // And the text itself had all the width it wanted.
        final style = tester.widget<Text>(paragraph).style;
        final full = TextPainter(
          text: TextSpan(
            text: score,
            style: DefaultTextStyle.of(tester.element(paragraph)).style
                .merge(style),
          ),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale),
        )..layout();
        expect(
          tester.getSize(paragraph).width,
          greaterThanOrEqualTo(full.width.floor()),
          reason: score,
        );
        full.dispose();
      }
    });
  }
}
