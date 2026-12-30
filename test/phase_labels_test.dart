import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/insights.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/ui/insights_cards.dart';

import 'real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('phase names stay on one line at $scale times the text', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: plyTheme(Brightness.dark),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Align(
                  alignment: Alignment.topLeft,
                  // The card on a 360 px wide phone.
                  child: SizedBox(
                    width: 328,
                    child: PhasesSection(
                      ins: Insights.compute(const [], const Thresholds()),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final tops = <double>{};
      for (final name in ['Opening', 'Middlegame', 'Endgame']) {
        final text = tester.renderObject<RenderParagraph>(find.text(name));
        final boxes = text.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: name.length),
        );
        expect({for (final b in boxes) b.top}, hasLength(1), reason: name);
        tops.add(tester.getRect(find.text(name)).top);
      }
      // And the three start level.
      expect(tops, hasLength(1));
    });
  }
}
