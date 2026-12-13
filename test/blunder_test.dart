// Mistakes from reviewed games become puzzles that come back until solved.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/blunder_store.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/puzzle_solver.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';

import 'move_feedback_test.dart' show FakeEngine, mv;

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

  test('an unreadable file is set aside, not overwritten', () {
    File('${dir.path}/blunders.json').writeAsStringSync('not json');
    expect(BlunderStore(dir).length, 0);
    expect(File('${dir.path}/blunders.json.bad').existsSync(), isTrue);
  });
}
