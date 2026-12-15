// The player database: games are downloaded up to a limit and summed up.
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/online/player_database.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/player_database_screen.dart';
import 'package:ply/ui/services.dart';

import 'bulk_spy.dart';

String pgn(int i, String white, String black, String result, String extra) =>
    '[Event "g$i"]\n[White "$white"]\n[Black "$black"]\n[Result "$result"]\n'
    '[UTCDate "2026.01.01"]\n[UTCTime "10:00:0$i"]\n$extra\n\n1. e4 e5 $result';

void main() {
  test('reads colour, result, speed and opening from the headers', () {
    final a = PlayerGame(
      pgn(
        1,
        'Ann',
        'Bob',
        '1-0',
        '[TimeControl "600+5"]\n[ECOUrl "https://www.chess.com/openings/Sicilian-Defense-Najdorf-Variation-6.Be3"]',
      ),
      'ann',
    );
    expect(a.side, Side.white);
    expect(a.outcome, Outcome.win);
    expect(a.opponent, 'Bob');
    expect(a.speed, Speed.rapid);
    expect(a.opening, 'Sicilian Defense Najdorf Variation');
    expect(a.family, 'Sicilian Defense');

    final b = PlayerGame(
      pgn(
        2,
        'Bob',
        'Ann',
        '1-0',
        '[TimeControl "60+0"]\n[Opening "Italian Game: Classical"]',
      ),
      'Ann',
    );
    expect(b.side, Side.black);
    expect(b.outcome, Outcome.loss);
    expect(b.speed, Speed.bullet);
    expect(b.family, 'Italian Game');

    final score = Score.of([a, b]);
    expect((score.wins, score.losses, score.percent), (1, 1, 50.0));
  });

  test('downloads up to the limit and reports an unknown player', () async {
    final db = PlayerDatabase(
      get: (uri, accept) async => uri.path.startsWith('/api/user/nobody')
          ? const HttpReply(404, '')
          : uri.path.startsWith('/api/user/')
          ? const HttpReply(200, '{"username":"Ann"}')
          : HttpReply(
              200,
              [for (var i = 1; i < 6; i++) pgn(i, 'Ann', 'Bob', '1-0', '')]
                  .join('\n\n'),
            ),
    )..addListener(() {});
    await db.download(ChessSite.lichess, 'ann', 3);
    expect(db.games, hasLength(3));
    expect(db.name, 'Ann');
    expect(db.loading, isFalse);

    await db.download(ChessSite.lichess, 'nobody', null);
    expect(db.games, isEmpty);
    expect(db.error, 'No Lichess player named "nobody"');
  });

  group('Review my games', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('ply_pdb'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<(SpyReviewer, AnalysisController)> open(WidgetTester tester) async {
      final settings = Settings(dir);
      final store = GameStore(dir);
      final engine = EngineService();
      final analysis = AnalysisController(
        engine: engine,
        store: store,
        settings: settings,
      );
      final spy = SpyReviewer(store);
      final db = PlayerDatabase(
        get: (uri, accept) async => uri.path.startsWith('/api/user/')
            ? const HttpReply(200, '{"username":"Ann"}')
            : HttpReply(
                200,
                [for (var i = 1; i < 4; i++) pgn(i, 'Ann', 'Bob', '1-0', '')]
                    .join('\n\n'),
              ),
      );
      await tester.runAsync(() => db.download(ChessSite.lichess, 'ann', 3));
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
          tab: ValueNotifier(0),
          bulk: spy,
          child: MaterialApp(home: PlayerDatabaseScreen(database: db)),
        ),
      );
      await tester.pump();
      return (spy, analysis);
    }

    testWidgets('choosing a size starts the review', (tester) async {
      final (spy, _) = await open(tester);
      await tester.tap(find.text('Review my games'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.tap(find.text('50 games'));
      // Turning on local history writes a file: real time, not fake time.
      for (var i = 0; i < 100 && spy.calls.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(spy.calls, [(ChessSite.lichess, 'Ann', 50)]);
      expect(Settings(dir).saveHistory, isFalse); // a fresh object: not loaded
      expect(
        (await tester.runAsync(() async {
          final s = Settings(dir);
          await s.load();
          return s.saveHistory;
        })),
        isTrue,
      );
    });

    testWidgets('is disabled while the Analyse screen is reviewing', (
      tester,
    ) async {
      final (spy, analysis) = await open(tester);
      analysis.reviewing = true;
      analysis.notifyListeners();
      await tester.pump();
      expect(
        find.text('Finish the review on the Analyse screen first.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Review my games'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('50 games'), findsNothing);
      expect(spy.calls, isEmpty);
    });
  });
}
