import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

import 'real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('the player bars fit at $scale times the text size', (
      tester,
    ) async {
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
      analysis.load(
        ChessGame.fromPgn(
          '[White "Ann"]\n[Black "Bob"]\n[WhiteElo "1900"]\n\n'
          '1. e4 d5 2. exd5 a6 *',
        ),
      );
      analysis.goTo(4);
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
    });
  }
}
