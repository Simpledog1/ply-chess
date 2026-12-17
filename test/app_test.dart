import 'dart:async';
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Square;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/main.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/services.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';

void main() {
  late Directory dir;
  late Services services;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ply_app');
    final store = GameStore(dir);
    final settings = Settings(dir);
    final engine = EngineService();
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
      tab: ValueNotifier(0),
      child: const PlyApp(),
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(services);
    await tester.pump();
  }

  /// Taps the centre of [square] (e.g. 'e2') on a white-oriented board.
  Future<void> tapSquare(WidgetTester tester, String square) async {
    final rect = tester.getRect(find.byType(ChessBoard));
    final sq = rect.width / 8;
    final file = square.codeUnitAt(0) - 'a'.codeUnitAt(0);
    final rank = int.parse(square[1]) - 1;
    await tester.tapAt(
      rect.topLeft + Offset(file * sq + sq / 2, (7 - rank) * sq + sq / 2),
    );
    await tester.pump();
  }

  testWidgets('starts on Analyze with a full board and all sections', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byType(ChessBoard), findsOneWidget);
    expect(find.byType(PieceImage), findsNWidgets(32));
    for (final label in [
      'Analyze',
      'Training',
      'Library',
      'History',
      'Insights',
      'Settings',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('the mouse wheel steps through the moves over the board', (
    tester,
  ) async {
    await pumpApp(tester);
    final a = services.analysis;
    a.load(ChessGame.fromPgn('1. e4 e5 2. Nf3 Nc6 *'));
    await tester.pump();
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(
      mouse.hover(tester.getCenter(find.byType(ChessBoard))),
    );
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
    expect(a.ply, 1);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
    expect(a.ply, 2);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -100)));
    expect(a.ply, 1);
  });

  testWidgets(
    'right-drag draws an arrow, right-click a circle, a click clears',
    (tester) async {
      await pumpApp(tester);
      final a = services.analysis;
      final rect = tester.getRect(find.byType(ChessBoard));
      Offset at(String sq) {
        final w = rect.width / 8;
        return Offset(
          rect.left + (sq.codeUnitAt(0) - 97 + .5) * w,
          rect.top + (7 - (int.parse(sq[1]) - 1) + .5) * w,
        );
      }

      Future<void> draw(String from, String to) async {
        final g = await tester.startGesture(
          at(from),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        if (from != to) await g.moveTo(at(to));
        await g.up();
        await tester.pump();
      }

      await draw('e2', 'e4');
      expect(a.shapes.single.from, Square.e2);
      expect(a.shapes.single.to, Square.e4);
      await draw('g1', 'g1');
      expect(a.shapes.last.circle, isTrue);
      await draw('e2', 'e4'); // the same arrow again takes it off
      expect(a.shapes, hasLength(1));
      await tapSquare(tester, 'a2');
      expect(a.shapes, isEmpty);
    },
  );

  testWidgets('a piece that cannot move says whose turn it is, if asked', (
    tester,
  ) async {
    await pumpApp(tester);
    // Off by default.
    await tapSquare(tester, 'e7'); // Black's pawn, White to move
    await tester.pump();
    expect(find.textContaining('White to move'), findsNothing);

    // Switched on, it says whose turn it is. The change applies at once; the
    // file write finishes later.
    unawaited(services.settings.update((x) => x.moveHints = true));
    await tester.pump();
    await tapSquare(tester, 'd7');
    await tester.pump();
    expect(find.textContaining('White to move'), findsOneWidget);
  });

  testWidgets('tap-to-move plays moves and keeps the move list in sync', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapSquare(tester, 'e2');
    await tapSquare(tester, 'e4');
    await tapSquare(tester, 'e7');
    await tapSquare(tester, 'e5');
    expect(services.analysis.game.plies.map((p) => p.san), ['e4', 'e5']);
    // The move list sits below the load card; scroll to it like a user would.
    await tester.scrollUntilVisible(
      find.text('e4'),
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('e4'), findsOneWidget);
    expect(find.text('e5'), findsOneWidget);

    // Illegal target: nothing happens.
    await tapSquare(tester, 'g1');
    await tapSquare(tester, 'g4');
    expect(services.analysis.game.length, 2);

    await tester.tap(find.byTooltip('Previous move (←)'));
    await tester.pump();
    expect(services.analysis.ply, 1);
    expect(
      services.analysis.position.fen,
      services.analysis.game.plies[0].after.fen,
    );
    await tester.tap(find.byTooltip('Last move (End)'));
    await tester.pump();
    expect(services.analysis.ply, 2);
    // Let the background move check (no engine in this test) settle.
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('empty History and Insights tabs explain what to do', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('History'));
    await tester.pump();
    expect(find.text('No saved games yet'), findsOneWidget);
    // The history banner can be hidden.
    await tester.tap(find.byTooltip('Hide this (Settings brings it back)'));
    await tester.pump();
    expect(find.byTooltip('Hide this (Settings brings it back)'), findsNothing);
    expect(find.textContaining('Local history is OFF:'), findsNothing);
    await tester.tap(find.text('Insights'));
    await tester.pump();
    expect(find.text('No reviewed games yet'), findsOneWidget);
  });
}
