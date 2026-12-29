// The Repertoires tab and its drill: importing from a link or text, a video
// without a study, and playing a line by hand.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/online/study_import.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/repertoire.dart';
import 'package:ply/training/repertoire_drill.dart';
import 'package:ply/training/repertoire_store.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/opening_trainer_screen.dart';
import 'package:ply/ui/repertoire_drill_screen.dart';
import 'package:ply/ui/repertoire_panel.dart';
import 'package:ply/ui/services.dart';

import 'no_engine.dart';
import 'opening_drill_test.dart' show evals, mv;
import 'repertoire_test.dart' show study;
import 'study_import_test.dart' show page, video, youtube;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_repui'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<RepertoireStore> show(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(1400, 1000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = GameStore(dir);
    final settings = Settings(dir);
    final engine = noEngine();
    final repertoires = RepertoireStore();
    await tester.pumpWidget(
      Services(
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
        repertoires: repertoires,
        tab: ValueNotifier(1),
        child: MaterialApp(home: home),
      ),
    );
    await tester.pump();
    return repertoires;
  }

  Future<void> import(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
  }

  testWidgets('a pasted study becomes a repertoire that can be drilled', (
    tester,
  ) async {
    final store = await show(tester, const OpeningTrainerScreen());
    await tester.tap(find.text('Repertoires'));
    await tester.pumpAndSettle();
    await import(tester, study);
    expect(store.items.single.name, 'Italian');
    expect(find.text('Italian'), findsOneWidget);
    await tester.tap(find.text('2 chapters'));
    await tester.pumpAndSettle();
    expect(find.text('Main line'), findsOneWidget);
    // The side can be changed by hand.
    await tester.tap(find.text('White').first);
    await tester.pumpAndSettle();
    expect(find.text('Black'), findsOneWidget);
    await tester.tap(find.text('Learn new moves'));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.byType(RepertoireDrillScreen), findsOneWidget);
  });

  testWidgets('a video without a study offers the Lichess search', (
    tester,
  ) async {
    Uri? opened;
    HttpGet web = youtube(page('Beat the Caro #chess', 'Like and subscribe'));
    await show(
      tester,
      Scaffold(
        body: RepertoirePanel(get: web, open: (u) => opened = u),
      ),
      size: const Size(420, 900),
    );
    await import(tester, video);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Search Lichess studies'));
    expect('$opened', 'https://lichess.org/study/search?q=Beat+the+Caro');
  });

  testWidgets('a repertoire fits a narrow window', (tester) async {
    final store = await show(
      tester,
      const Scaffold(body: RepertoirePanel()),
      size: const Size(420, 900),
    );
    await store.add(
      const ImportedPgn(
        study,
        name: 'A long name for an Italian repertoire for White',
        source: '',
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('the drill', () {
    ChessBoard board(WidgetTester tester) =>
        tester.widget(find.byType(ChessBoard));
    Future<void> move(WidgetTester tester, String uci) async {
      board(tester).onMove!(mv(uci));
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
    }

    Future<void> open(WidgetTester tester, {double width = 1400}) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = parseRepertoire(
        '1. e4 { [%cal Rd2d4] Take the centre. } 1... e5 2. Nf3 *',
      ).chapters.single;
      final store = RepertoireStore();
      await tester.pumpWidget(
        MaterialApp(
          home: RepertoireDrillScreen(
            title: 'Test',
            create: () => RepertoireDrill(
              [(c, Side.white)],
              store,
              book: OpeningBook.parse(['eco\tname\tpgn\nA00\tx\t1. d4\n']),
              evaluate: evals(Chess.initial, {
                'e2e4': 40,
                'g2g4': -200,
              }, 'e2e4'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
    }

    testWidgets('a line from first move to summary', (tester) async {
      await open(tester);
      expect(find.text('New position'), findsOneWidget);
      await move(tester, 'd2d4');
      expect(
        find.text('Playable move, but this repertoire recommends e4.'),
        findsOneWidget,
      );
      board(tester).onMove!(mv('e2e4'));
      await tester.pump();
      // The comment and the author's arrow, while the line waits.
      expect(find.text('Take the centre.'), findsOneWidget);
      expect(board(tester).shapes, hasLength(1));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      await move(tester, 'g1f3');
      expect(find.text('End of this line.'), findsOneWidget);
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('Finished for now'), findsOneWidget);
      expect(find.textContaining('2 of 2 positions'), findsOneWidget);
      await tester.tap(find.text('Keep going'));
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(find.text('Nothing is due'), findsOneWidget);
    });

    testWidgets('a mistake never shows the answer until asked', (tester) async {
      await open(tester, width: 420);
      await move(tester, 'g2g4');
      expect(find.textContaining('winning chances'), findsOneWidget);
      expect(find.textContaining('e4'), findsNothing);
      expect(board(tester).arrows, isEmpty);
      expect(tester.takeException(), isNull);
      // It has been missed now, so it is no longer new.
      await tester.tap(find.text('Give up'));
      await tester.pumpAndSettle();
      expect(find.text('Play e4.'), findsOneWidget);
      expect(board(tester).arrows, hasLength(1));
    });
  });
}
