// Renders the light-mode screens to PNG at 1366x768 for a visual check, with
// the real widget tree, fonts and a real Stockfish review. Skipped unless
// PLY_LIGHT_DIR and STOCKFISH_PATH are set:
//   PLY_LIGHT_DIR=out STOCKFISH_PATH=/path/to/stockfish flutter test test/light_screens_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/analysis/review_runner.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/engine/uci.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/focus_store.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/services.dart';

import 'real_fonts.dart';
import 'render_screens_test.dart' show opera;

void main() {
  final out = Platform.environment['PLY_LIGHT_DIR'];
  final sf = Platform.environment['STOCKFISH_PATH'];

  testWidgets('light screens', (tester) async {
    final key = GlobalKey();
    final dir = Directory.systemTemp.createTempSync('ply_light');
    late Services services;
    await tester.runAsync(() async {
      await loadRealFonts();
      await precachePieces();
      final store = GameStore(dir);
      final settings = Settings(dir)
        ..usernames = ['Duke Karl / Count Isouard']
        ..themeMode = ThemeMode.light;
      final engine = EngineService();
      final uci = UciEngine(await ProcessTransport.start(sf!));
      await uci.init(threads: 2, hashMb: 32);
      final g = ChessGame.fromPgn(opera);
      final review = await runReview(engine: uci, game: g, depth: 12);
      await uci.dispose();
      // Several copies, so Insights has enough reviewed games to speak.
      for (var i = 0; i < 8; i++) {
        await store.upsert(
          SavedGame(
            id: 'opera$i',
            pgn: g.withHeaders({
              ...g.headers,
              'UTCDate': '2026.12.${10 + i}',
              'Site': 'https://lichess.org/opera$i',
            }).toPgn(),
            addedAt: DateTime(2026, 12, 1, 0, i),
            myColor: Side.black,
            review: review,
          ),
        );
      }
      services = Services(
        store: store,
        settings: settings,
        engine: engine,
        analysis: AnalysisController(
          engine: engine,
          store: store,
          settings: settings,
        ),
        browser: GamesBrowser(settings: settings),
        training: TrainingController(
          catalogue: PuzzleCatalogue(dir),
          store: TrainingStore(dir),
        ),
        focus: FocusStore(dir),
        tab: ValueNotifier(0),
        child: RepaintBoundary(key: key, child: const PlyApp()),
      );
      services.analysis.setBook(
        OpeningBook.parse([
          for (final f in 'abcde'.split(''))
            File('assets/openings/$f.tsv').readAsStringSync(),
        ]),
      );
      services.analysis.loadSaved(store.games.first, atPly: 22);
    });

    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(services);

    Future<void> shot(String name) async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.runAsync(() async {
        final b =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await b.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(out!).createSync(recursive: true);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    await shot('light_analyze_report');
    await tester.tap(find.text('Analysis'));
    await shot('light_analyze_analysis');
    services.tab.value = 3;
    await shot('light_insights');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await shot('light_insights_more');
    services.tab.value = 4;
    await shot('light_settings');
    services.tab.value = 2;
    await shot('light_history');
  }, skip: out == null || sf == null);
}
