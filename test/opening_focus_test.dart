import 'dart:io';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/openings.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/remediation.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/opening_trainer_screen.dart';
import 'package:ply/ui/services.dart';

import 'no_engine.dart';
import 'opening_drill_test.dart' show review;

SavedGame game(String id, String opening, String moves) => SavedGame(
  id: id,
  pgn: ChessGame.fromPgn('[Opening "$opening"]\n\n$moves *').toPgn(),
  addedAt: DateTime(2026, 12, 1),
  myColor: Side.white,
);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_open'));
  tearDown(() => dir.deleteSync(recursive: true));

  final book = OpeningBook.parse([
    'eco\tname\tpgn\nC50\tItalian Game\t1. e4 e5 2. Nf3 Nc6 3. Bc4\n'
        'B20\tSicilian Defense\t1. e4 c5\n',
  ]);

  Future<Services> show(
    WidgetTester tester, {
    OpeningFocus? focus,
    bool saved = true,
  }) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = GameStore(dir);
    final settings = Settings(dir);
    final engine = noEngine();
    final analysis = AnalysisController(
      engine: engine,
      store: store,
      settings: settings,
    )..setBook(book);
    if (saved) {
      // Real file writes must not run in the test's fake time.
      await tester.runAsync(
        () => store.addAll([
          game('a', 'Italian Game', '1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5'),
          game('b', 'Italian Game', '1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6'),
          game('c', 'Italian Game', '1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5'),
          game('d', 'Sicilian Defense', '1. e4 c5 2. Nf3 d6'),
        ]),
      );
    }
    final s = Services(
      store: store,
      settings: settings,
      engine: engine,
      analysis: analysis,
      browser: GamesBrowser(settings: settings),
      training: TrainingController(
        catalogue: PuzzleCatalogue(dir),
        store: TrainingStore(dir),
      ),
      tab: ValueNotifier(1),
      child: MaterialApp(home: OpeningTrainerScreen(focus: focus)),
    );
    await tester.pumpWidget(s);
    await tester.pump();
    await tester.pump();
    return s;
  }

  testWidgets('it starts from the games saved on this PC, offline', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Built from 4 of your games.'), findsOneWidget);
    expect(find.text('Drill my openings'), findsOneWidget);
  });

  testWidgets('good moves outside the book are not listed as mistakes, and '
      'a real one opens its drill', (tester) async {
    final s = await show(tester);
    // Nothing is analysed: nothing is called a mistake.
    expect(find.text('Fix'), findsNothing);
    expect(
      find.textContaining('4 of your 4 games with this colour are not'),
      findsOneWidget,
    );
    final g = game(
      'e',
      'Italian Game',
      '1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. Bxf7+',
    );
    await tester.runAsync(
      () => s.store.upsert(
        g.copyWith(
          review: review(g.game, [
            30, 30, 30, 30, 30, 30, 30, -250, //
          ], best: 'c2c3'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('4. Bxf7+'), findsOneWidget);
    await tester.tap(find.text('Fix'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Fix this opening mistake'), findsOneWidget);
  });

  testWidgets('a focus keeps one opening and starts a line at once', (
    tester,
  ) async {
    await show(tester, focus: const OpeningFocus(Side.white, 'Italian Game'));
    expect(find.text('Built from 3 of your games.'), findsOneWidget);
    expect(find.text('New line'), findsOneWidget); // the drill is running
  });

  testWidgets('with no saved games nothing is built and nothing is fetched', (
    tester,
  ) async {
    await show(tester, saved: false);
    expect(find.textContaining('Built from'), findsNothing);
    expect(
      find.textContaining('Load your Chess.com or Lichess'),
      findsOneWidget,
    );
  });

  testWidgets('a link from Insights restarts the trainer, a visit does not', (
    tester,
  ) async {
    final s = await show(tester);
    final t = s.training;
    final before = t.linkSerial;
    s.openTraining(
      TrainingPage.openings,
      const OpeningFocus(Side.black, 'Sicilian Defense'),
    );
    expect(t.page.value, TrainingPage.openings);
    expect(t.openingFocus!.family, 'Sicilian Defense');
    expect(t.linkSerial, before + 1);
    s.openTraining(TrainingPage.endgames, null, 'rook-1');
    expect(t.openingFocus, isNull);
    expect(t.endgameDrill, 'rook-1');
    expect(t.linkSerial, before + 2);
    s.openTraining(TrainingPage.endgames); // from the menu: no new start
    expect(t.endgameDrill, isNull);
    expect(t.linkSerial, before + 2);
  });
}
