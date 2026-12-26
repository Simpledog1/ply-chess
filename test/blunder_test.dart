// Mistakes from reviewed games become puzzles that come back until solved.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/bulk_review.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/online/online_games.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/blunder_store.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/puzzle_solver.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/services.dart' show backfillBlunders, blunderCollector;

import 'move_feedback_test.dart' show FakeEngine, mv;
import 'online_feed_test.dart' show FakeApi, json, lichessGame;

void main() {
  late Directory dir;
  var now = DateTime(2026, 1, 1);
  DateTime clock() => now;

  setUp(() => dir = Directory.systemTemp.createTempSync('ply_blunder'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a reviewed blunder is solved, scheduled and remembered', () async {
    final blunders = BlunderStore(dir, clock: clock);
    final fake = FakeEngine({
      '': ('cp 20', 'e2e4'),
      'e2e4': ('cp -30', 'e7e5'),
      'e2e4 e7e5': ('cp 30', 'g1f3'),
      'e2e4 e7e5 f2f3': ('cp 250', 'd8h4'),
    });
    final settings = Settings(dir)..usernames = ['Me'];
    final a = AnalysisController(
      engine: EngineService(connect: () async => fake),
      store: GameStore(dir),
      settings: settings,
      blunders: blunders,
    );
    addTearDown(a.dispose);
    a.load(ChessGame.fromPgn('[White "Me"]\n[Black "You"]\n\n1. e4 e5 2. f3'));
    await a.startReview(depth: 14);
    expect(blunders.length, 1);
    expect(blunders.due.single.played, 'f3');

    final training = TrainingController(
      catalogue: PuzzleCatalogue(dir),
      store: TrainingStore(dir),
      blunders: blunders,
    );
    expect(training.startBlunders(), isTrue);
    expect(training.session!.solver.solver, Side.white);
    expect(training.play(mv('g1f3')), MoveVerdict.solved);
    await pumpEventQueue(times: 50);
    expect(blunders.due, isEmpty);
    expect(training.nextBlunder(), isFalse);
    // Reviewing the same game again keeps the progress.
    await a.startReview(depth: 14);
    expect(blunders.due, isEmpty);

    now = now.add(const Duration(days: 2));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final reloaded = BlunderStore(dir, clock: clock);
    expect(reloaded.due.single.box, 1);
  });

  test('bulk review turns mistakes into puzzles once, and the first try '
      'counts in the theme statistics', () async {
    final blunders = BlunderStore(dir, clock: clock);
    final store = GameStore(dir);
    final settings = Settings(dir);
    final engine = EngineService(
      connect: () async => FakeEngine({
        '': ('cp 20', 'e2e4'),
        'e2e4': ('cp -30', 'e7e5'),
        'e2e4 e7e5': ('cp 30', 'g1f3'),
        'e2e4 e7e5 f2f3': ('cp 250', 'd8h4'),
      }),
    );
    final a = AnalysisController(
      engine: engine,
      store: store,
      settings: settings,
    );
    addTearDown(a.dispose);
    // The same moves in two games: one position, so one puzzle.
    String game(String id, String time) => lichessGame(
      id,
      time,
    ).replaceFirst('2. Nf3 Nc6 3. Bc4 Nf6', '2. f3');
    final api = FakeApi({
      '/api/user/ply_tester': (_) => json({'username': 'Ply_Tester'}),
      '/api/games/user/ply_tester': (_) => HttpReply(
        200,
        [game('g1', '10:00:00'), game('g2', '11:00:00')].join('\n\n'),
      ),
    });
    final collect = blunderCollector(
      blunders: blunders,
      settings: settings,
      analysis: a,
    );
    final bulk = BulkReviewer(
      store: store,
      engine: () => engine.engine,
      depth: () => 14,
      onReviewed: collect,
      get: api.call,
    );
    await bulk.start(ChessSite.lichess, 'Ply_Tester', 10);
    expect(bulk.reviewed, 2);
    expect(blunders.length, 1);
    expect(blunders.due.single.played, 'f3');
    expect(blunders.due.single.puzzle.themes, ['opening']);

    final training = TrainingController(
      catalogue: PuzzleCatalogue(dir),
      store: TrainingStore(dir),
      blunders: blunders,
    );
    expect(training.stats.firstExposures, isEmpty);
    // Failed first, then solved: only the first try is an exposure.
    for (final move in ['a2a3', 'g1f3']) {
      expect(training.startBlunders(), isTrue);
      training.play(mv(move));
      if (move == 'a2a3') {
        await Future<void>.delayed(const Duration(milliseconds: 950));
        training.showSolution();
      }
      await pumpEventQueue(times: 50);
      expect(training.stats.firstExposures.single.firstTryCorrect, isFalse);
    }
    expect(blunders.due, isEmpty);

    // Reviewing again neither duplicates it nor loses its progress.
    for (final g in store.games) {
      await collect(g);
    }
    expect(blunders.length, 1);
    expect(blunders.due, isEmpty);

    await Future<void>.delayed(const Duration(milliseconds: 200));
    final first = BlunderStore(dir, clock: clock).firstAttempts.single;
    expect(first.themes, ['opening']);
    expect(first.firstTryCorrect, isFalse);

    // The backfill finds the same position in games reviewed earlier, once.
    final dir2 = Directory('${dir.path}/two')..createSync();
    final old = BlunderStore(dir2, clock: clock);
    var writes = 0;
    old.addListener(() => writes++);
    Future<void> backfill() => backfillBlunders(
      store: store,
      blunders: old,
      settings: settings,
      analysis: a,
    );
    await backfill();
    expect(old.length, 1);
    expect(writes, 1);
    expect(settings.blundersBackfilled, isTrue);
    await backfill();
    expect(writes, 1);
    final kept = BlunderStore(dir2, clock: clock).due.single;
    expect(kept.loss, greaterThan(10));
    expect(kept.playedAt, DateTime(2026, 10, 20));
    final again = Settings(dir);
    await again.load();
    expect(again.blundersBackfilled, isTrue);
  });

  test('a backfill with nothing reviewed waits for games', () async {
    final settings = Settings(dir);
    final a = AnalysisController(
      engine: EngineService(connect: () async => FakeEngine({})),
      store: GameStore(dir),
      settings: settings,
    );
    addTearDown(a.dispose);
    await backfillBlunders(
      store: GameStore(dir),
      blunders: BlunderStore(dir),
      settings: settings,
      analysis: a,
    );
    expect(settings.blundersBackfilled, isFalse);
  });

  test('an unreadable file is set aside, not overwritten', () {
    File('${dir.path}/blunders.json').writeAsStringSync('not json');
    expect(BlunderStore(dir).length, 0);
    expect(File('${dir.path}/blunders.json.bad').existsSync(), isTrue);
  });
}
