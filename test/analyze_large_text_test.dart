import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/services.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/theme/widgets.dart';

import 'real_fonts.dart';

/// Whether [text] shows on one line, with nothing cut off.
void expectWhole(WidgetTester tester, Finder text) {
  final box = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)),
  );
  final style = box.text as TextSpan;
  final full = TextPainter(
    text: style,
    textDirection: TextDirection.ltr,
    textScaler: box.textScaler,
  )..layout();
  expect(box.size.width, greaterThanOrEqualTo(full.width.floor()));
  expect(box.size.height, greaterThanOrEqualTo(full.height.floor()));
  expect(box.size.height, lessThan(full.height * 1.5), reason: 'one line');
  full.dispose();
}

void main() {
  setUpAll(loadRealFonts);

  for (final (brightness, base) in [
    (Brightness.dark, 32.0),
    (Brightness.light, 28.0),
  ]) {
    testWidgets('tabs grow past 150% text only, ${brightness.name}', (
      tester,
    ) async {
      final heights = <double, double>{};
      for (final scale in [1.0, 1.5, 2.0]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: plyTheme(brightness),
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: 380,
                    child: PlyTabs<int>(
                      tabs: const {0: 'Report', 1: 'Analysis'},
                      selected: 0,
                      onSelected: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        heights[scale] = tester.getSize(find.byType(InkWell).first).height;
        if (scale == 2) {
          expectWhole(tester, find.text('Report'));
          expectWhole(tester, find.text('Analysis'));
        }
      }
      expect(heights[1.0], base);
      expect(heights[1.5], base);
      expect(heights[2.0], greaterThan(base));
    });
  }

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('Analyze fits at $scale times the text size', (tester) async {
      final dir = Directory.systemTemp.createTempSync('kiv_bars');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = Settings(dir)..saveHistory = false;
      final store = GameStore(dir);
      final engine = EngineService(
        connect: () async => throw StateError('no engine'),
      );
      final analysis = AnalysisController(
        engine: engine,
        store: store,
        settings: settings,
      );
      // White is a pawn up, so captured pieces and points are shown.
      final game = ChessGame.fromPgn(
        '[White "Ann"]\n[Black "Bob"]\n[WhiteElo "1900"]\n\n'
        '1. e4 d5 2. exd5 a6 *',
      );
      analysis.loadSaved(
        SavedGame(
          id: 'g',
          pgn: game.toPgn(),
          addedAt: DateTime(2026, 12, 1),
          review: GameReview(
            depth: 12,
            engine: 't',
            moves: [for (final m in game.plies) m.uci],
            positions: [
              // An excellent move, then an inaccuracy.
              for (final (cp, best) in [
                (30, 'd2d4'),
                (30, 'e7e5'),
                (110, 'e4d5'),
                (110, 'd8d5'),
                (110, 'd2d4'),
              ])
                PositionAnalysis(eval: Eval.cp(cp), depth: 12, bestMove: best),
            ],
          ),
        ),
        atPly: 4,
      );
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        Services(
          store: store,
          settings: settings,
          engine: engine,
          analysis: analysis,
          browser: GamesBrowser(settings: settings),
          training: TrainingController(
            catalogue: PuzzleCatalogue(dir),
            store: TrainingStore(dir),
          ),
          tab: ValueNotifier(analyzeTab),
          child: const PlyApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      final points = find.text('+1');
      expect(points, findsOneWidget);
      // Not squeezed: the row is as tall as its text.
      expect(tester.getSize(points).height, greaterThanOrEqualTo(15 * scale));
      // The ratings' names stay on one line.
      for (final name in ['Excellent', 'Inaccuracy']) {
        // The table comes before the key moments, which name them too.
        expectWhole(tester, find.text(name).first);
      }
    });
  }
}
