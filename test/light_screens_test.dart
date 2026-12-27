// Renders the main screens in light and dark mode to PNG at 1366x768 for a
// visual check, with the real widget tree, fonts and a real Stockfish review,
// and measures the contrast of all text on them. Skipped unless PLY_LIGHT_DIR
// and STOCKFISH_PATH are set:
//   PLY_LIGHT_DIR=out STOCKFISH_PATH=/path/to/stockfish flutter test test/light_screens_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Move, Side;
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
import 'package:ply/theme/ply_theme.dart' show contrastRatio;
import 'package:ply/training/focus_store.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/recommender.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/services.dart';

import 'real_fonts.dart';
import 'render_screens_test.dart' show opera;

/// Text under 4.5:1 and icons under 3:1 on [root], by the colour most of
/// their box has in [rgba]. Text over a picture is not judged, nor square names
/// on the board, which take the board's own colours.
List<String> lowContrast(RenderObject root, Uint8List rgba, int width) {
  final out = <String>{};
  final height = rgba.length ~/ 4 ~/ width;
  void judge(RenderParagraph r) {
    final box = MatrixUtils.transformRect(
      r.getTransformTo(root),
      Offset.zero & r.size,
    ).intersect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
    if (box.width < 2 || box.height < 2) return;
    final seen = <int, int>{};
    var n = 0;
    for (var y = box.top.floor(); y < box.bottom.floor(); y++) {
      for (var x = box.left.floor(); x < box.right.floor(); x++) {
        final i = (y * width + x) * 4;
        final c = Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]);
        seen.update(c.toARGB32(), (v) => v + 1, ifAbsent: () => 1);
        n++;
      }
    }
    if (n == 0) return;
    final top = seen.entries.reduce((a, b) => a.value > b.value ? a : b);
    if (top.value < n * 0.4) return;
    final ground = Color(top.key);
    void span(InlineSpan s, TextStyle inherited) {
      if (s is! TextSpan) return;
      final style = inherited.merge(s.style);
      final text = s.text ?? '';
      final square = RegExp(r'^[a-h][1-8]$').hasMatch(text);
      if (text.trim().isNotEmpty && !square && style.color != null) {
        final ink = Color.alphaBlend(style.color!, ground);
        // Hidden behind something else, or faded out: nothing of it shows.
        final shows = seen.keys.any(
          (k) => k != top.key && contrastRatio(Color(k), ground) > 1.2,
        );
        final icon = style.fontFamily?.contains('Icons') ?? false;
        final ratio = contrastRatio(ink, ground);
        if (shows && ratio < (icon ? 3 : 4.5)) {
          final name = icon
              ? 'icon ${text.runes.first.toRadixString(16)}'
              : text;
          out.add(
            '"$name" ${ratio.toStringAsFixed(2)} '
            '${ink.toARGB32().toRadixString(16)} on '
            '${ground.toARGB32().toRadixString(16)} at ${box.topLeft}',
          );
        }
      }
      for (final c in s.children ?? const <InlineSpan>[]) {
        span(c, style);
      }
    }

    span(r.text, const TextStyle());
  }

  void visit(RenderObject o) {
    if (o is RenderParagraph) judge(o);
    o.visitChildrenForSemantics(visit);
  }

  visit(root);
  return out.toList();
}

void main() {
  final out = Platform.environment['PLY_LIGHT_DIR'];
  final sf = Platform.environment['STOCKFISH_PATH'];

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('${mode.name} screens', (tester) async {
      final low = <String>[];
      final key = GlobalKey();
      final dir = Directory.systemTemp.createTempSync('ply_light');
      late Services services;
      await tester.runAsync(() async {
        await loadRealFonts();
        await precachePieces();
        final store = GameStore(dir);
        final settings = Settings(dir)
          ..usernames = ['Duke Karl / Count Isouard']
          ..themeMode = mode;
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
          final raw = await image.toByteData();
          for (final t in lowContrast(
            b,
            raw!.buffer.asUint8List(),
            image.width,
          )) {
            low.add('${mode.name} $name: $t');
          }
          File('$out/${mode.name}_$name.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      await shot('analyze_report');
      await tester.tap(find.text('Analysis'));
      await shot('analyze_analysis');
      services.tab.value = 3;
      await shot('insights');
      await tester.dragFrom(const Offset(700, 600), const Offset(0, -700));
      await shot('insights_more');
      services.tab.value = 4;
      await shot('settings');
      services.tab.value = 2;
      await shot('games');

      final t = services.training;
      services.tab.value = 1;
      await tester.runAsync(() async {
        await t.catalogue.load(
          starterCsv: File('assets/puzzles/lichess_starter.csv')
              .readAsStringSync(),
          genreCsv: File('assets/puzzles/lichess_genres.csv')
              .readAsStringSync(),
        );
        await t.createProfile(source: RatingSource.lichess, rating: 1600);
        await t.skipCalibration();
        await t.createCollection(
          t.planCollection(100, seed: 5) as CollectionPlan,
        );
      });
      // Solved, solved with help and skipped puzzles, for the matrix.
      for (var i = 0; i < 9; i++) {
        t.nextInCycle();
        final s = t.session!;
        if (i == 3) await tester.runAsync(() async => t.hint());
        if (i == 5) await tester.runAsync(() async => t.skip());
        for (var n = 0; !s.over && n < 200; n++) {
          await tester.runAsync(() async {
            if (!s.solver.replyPending) {
              t.play(Move.parse(s.puzzle.moves[s.solver.index])!);
            }
            await Future<void>.delayed(const Duration(milliseconds: 20));
          });
          await tester.pump(const Duration(milliseconds: 500));
        }
        if (i == 8) await shot('train_solved');
        t.closeSession();
      }
      await shot('train');
      await tester.dragFrom(const Offset(700, 600), const Offset(0, -600));
      await shot('train_more');
      services.tab.value = todayTab;
      await shot('today');
      services.tab.value = 5;
      await shot('library');
      services.tab.value = 6;
      await shot('board');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      expect(low, isEmpty, reason: low.join('\n'));
    }, skip: out == null || sf == null);
  }
}
