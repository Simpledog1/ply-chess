import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/ui/nav_rail.dart';

import 'real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('the rail fits its labels at $scale times the text size', (
      tester,
    ) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          theme: plyTheme(Brightness.dark),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Builder(
              builder: (c) {
                context = c;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      final width = navRailWidth(context);
      if (scale == 1) expect(width, 72);
      for (final n in [...navSections, navMore]) {
        final label = TextPainter(
          text: TextSpan(
            text: n.label,
            style: Theme.of(context).textTheme.labelSmall!
                .copyWith(fontWeight: FontWeight.w700),
          ),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale),
        )..layout();
        // The rail's padding, and the selected bar with as much opposite it.
        expect(label.width, lessThanOrEqualTo(width - 8 - 6), reason: n.label);
        label.dispose();
      }
    });
  }
}
