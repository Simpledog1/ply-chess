// The endgame drills screen: the board beside the picker, at desktop sizes,
// and the hint, solve and progress flow with a scripted engine.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/engine/uci.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/training/endgame_catalog.dart';
import 'package:ply/training/endgame_progress.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/endgame_screen.dart';
import 'package:ply/ui/services.dart';

/// An engine that always answers with [best].
class _Scripted implements EngineTransport {
  _Scripted(this.best);
  final String best;
  final _out = StreamController<String>.broadcast(sync: true);

  @override
  Stream<String> get lines => _out.stream;

  @override
  void send(String c) {
    scheduleMicrotask(() {
      if (c == 'uci') {
        _out
          ..add('id name Scripted')
          ..add('uciok');
      } else if (c == 'isready') {
        _out.add('readyok');
      } else if (c.startsWith('go')) {
        _out.add('bestmove $best');
      }
    });
  }

  @override
  Future<void> close() => _out.close();
}

/// The real fonts, so text takes the room it takes in the app.
Future<void> _loadFonts() async {
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  Future<ByteData> f(String p) async =>
      ByteData.sublistView(await File(p).readAsBytes());
  await (FontLoader('Roboto')
        ..addFont(f('assets/fonts/roboto-regular.ttf'))
        ..addFont(f('assets/fonts/roboto-medium.ttf'))
        ..addFont(f('assets/fonts/roboto-bold.ttf')))
      .load();
  await (FontLoader('MaterialIcons')..addFont(
        f('$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf'),
      ))
      .load();
}

void main() {
  final shots = Platform.environment['PLY_ENDGAME_SHOTS'];
  late Directory dir;
  late Services services;
  final key = GlobalKey();

  setUpAll(_loadFonts);
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_endgame_ui'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> show(
    WidgetTester t,
    Size size, {
    String? initial,
    String best = 'g2g7',
    Future<EngineTransport> Function()? connect,
  }) async {
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = EngineService(
      connect: connect ?? () async => _Scripted(best),
    );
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
      endgames: EndgameProgress(),
      tab: ValueNotifier(1),
      child: RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: plyTheme(Brightness.dark),
          home: EndgameScreen(initial: initial),
        ),
      ),
    );
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(services);
    await t.pump();
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 3; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory(shots).createSync(recursive: true);
      File('$shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  for (final size in const [
    Size(1366, 768),
    Size(1920, 1080),
    Size(760, 900),
  ]) {
    testWidgets('fits a ${size.width.toInt()}x${size.height.toInt()} window', (
      t,
    ) async {
      await show(t, size, initial: 'rook-win-2');
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.text('Endgame drills'), findsOneWidget);
      expect(find.text('Take back'), findsOneWidget);
      final board = t.getSize(find.byType(ChessBoard));
      expect(board.width, board.height);
      if (size.width >= 900) {
        // The board is the focus: it takes the window's height.
        expect(board.height, greaterThanOrEqualTo(size.height - 40));
      }
      await shot(t, 'endgames_${size.width.toInt()}');
      // Every category opens without overflowing.
      for (final c in endgameCategories) {
        await t.ensureVisible(find.text(c.title));
        await t.tap(find.text(c.title));
        await t.pump();
        expect(t.takeException(), isNull, reason: c.title);
      }
    });
  }

  testWidgets('picking a drill loads it at once', (t) async {
    await show(t, const Size(1366, 768), initial: 'queen-mate-1');
    await settle(t);
    await t.tap(find.text('Rook').first);
    await t.pump();
    await t.tap(find.text('Drawn Rook Endings'));
    await t.pump();
    await t.tap(find.text('Philidor: rook defence'));
    await t.pump();
    expect(find.text('Hold the draw · you are Black'), findsOneWidget);
    expect(find.text('Held 0 / 25 moves'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('hint, solve with help, then solve cleanly', (t) async {
    await show(t, const Size(1366, 768), initial: 'queen-mate-1');
    await settle(t);
    expect(find.text('Checkmate · you are White'), findsOneWidget);

    await t.tap(find.text('Hint'));
    await settle(t);
    expect(find.text('Stockfish suggests Qg7#.'), findsOneWidget);

    void mate() => t.widget<ChessBoard>(find.byType(ChessBoard)).onMove!(
      const NormalMove(from: Square.g2, to: Square.g7),
    );
    mate();
    await t.pump();
    expect(find.text('Checkmate!'), findsOneWidget);
    expect(find.text('Solved with help.'), findsOneWidget);
    expect(services.endgames.solved('queen-mate-1'), isTrue);
    expect(services.endgames.clean('queen-mate-1'), isFalse);

    await t.tap(find.text('Reset'));
    await t.pump();
    mate();
    await t.pump();
    expect(find.text('Solved cleanly.'), findsOneWidget);
    expect(services.endgames.clean('queen-mate-1'), isTrue);
    await shot(t, 'endgames_solved');
  });

  testWidgets('switching sides is practice and is not counted', (t) async {
    // The engine answers the opening move for the other side.
    await show(t, const Size(1366, 768), initial: 'queen-mate-1', best: 'h8g8');
    await settle(t);
    await t.tap(find.text('Switch sides'));
    await settle(t);
    expect(find.text('Practice · not counted'), findsOneWidget);
    expect(find.text('Checkmate · you are Black'), findsOneWidget);
    expect(services.endgames.solved('queen-mate-1'), isFalse);
  });

  final sf = Platform.environment['STOCKFISH_PATH'];
  testWidgets('the real engine answers a sound move and the drill goes on', (
    t,
  ) async {
    await show(
      t,
      const Size(1366, 768),
      initial: 'two-rooks-3',
      connect: () => ProcessTransport.start(sf!),
    );
    // The real process is started outside the test's fake clock.
    await t.runAsync(() => services.engine.engine);
    t.widget<ChessBoard>(find.byType(ChessBoard)).onMove!(
      const NormalMove(from: Square.a1, to: Square.a7),
    );
    await t.pump();
    // Stockfish replied, so it is the player's turn again; the win stands.
    for (
      var i = 0;
      i < 100 && find.text('Your move.').evaluate().isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
    }
    expect(find.text('Your move.'), findsOneWidget);
    expect(find.text('That move lets the win slip.'), findsNothing);
    await t.runAsync(() => services.engine.engine.then((e) => e.dispose()));
  }, skip: sf == null);

  testWidgets('analyse position opens it on the analysis board', (t) async {
    await show(t, const Size(1366, 768), initial: 'queen-mate-1');
    await settle(t);
    await t.tap(find.text('Analyse'));
    await t.pump();
    expect(services.tab.value, 0);
    expect(
      services.analysis.game.last.fen,
      startsWith('7k/8/5K2/8/8/8/6Q1/8 w'),
    );
  });
}
