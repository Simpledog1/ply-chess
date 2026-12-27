// The Slow / Normal / Fast choice for every move Ply plays on the board.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/chess/move_speed.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/refutation.dart';
import 'package:ply/ui/analysis_controller.dart';

import 'no_engine.dart';

void main() {
  tearDown(() => MoveSpeed.current = MoveSpeed.normal);

  test('slow takes twice as long as normal, fast half as long', () {
    const d = Duration(milliseconds: 400);
    expect(paced(d), d);
    MoveSpeed.current = MoveSpeed.slow;
    expect(paced(d), const Duration(milliseconds: 800));
    MoveSpeed.current = MoveSpeed.fast;
    expect(paced(d), const Duration(milliseconds: 200));
  });

  test('the choice is saved, and Normal is the default', () async {
    final dir = Directory.systemTemp.createTempSync('ply_speed');
    addTearDown(() => dir.deleteSync(recursive: true));
    final a = Settings(dir);
    await a.load();
    expect(a.moveSpeed, MoveSpeed.normal);
    await a.update((x) => x.moveSpeed = MoveSpeed.slow);
    MoveSpeed.current = MoveSpeed.normal; // as after a restart
    final b = Settings(dir);
    await b.load();
    expect(b.moveSpeed, MoveSpeed.slow);
    expect(MoveSpeed.current, MoveSpeed.slow);

    File('${dir.path}/settings.json')
        .writeAsStringSync('{"moveSpeed": "warp"}');
    final c = Settings(dir);
    await c.load();
    expect(c.moveSpeed, MoveSpeed.normal);
  });

  for (final (speed, done) in [
    (MoveSpeed.normal, 760),
    (MoveSpeed.slow, 1520),
    (MoveSpeed.fast, 380),
  ]) {
    testWidgets('a two-move replay takes $done ms at ${speed.label}', (
      tester,
    ) async {
      MoveSpeed.current = speed;
      final demo = Demo(Chess.initial, [
        Move.parse('e2e4')!,
        Move.parse('e7e5')!,
      ], bestDemo(Chess.initial, ['e2e4'])!.why);
      final player = DemoPlayer(demo)..play();
      addTearDown(player.dispose);
      await tester.pump(Duration(milliseconds: done - 20));
      expect(player.done, isFalse);
      await tester.pump(const Duration(milliseconds: 40));
      expect(player.done, isTrue);
    });
  }

  testWidgets('the Analyze replay steps at the chosen speed', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ply_speed_replay');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
    final a = AnalysisController(
      engine: noEngine(),
      store: GameStore(dir),
      settings: settings,
    )..load(ChessGame.fromPgn('1. e4 e5 2. Nf3 Nc6 *'));
    addTearDown(a.dispose);
    a.goTo(0);
    MoveSpeed.current = MoveSpeed.slow;
    a.toggleAutoplay();
    await tester.pump(const Duration(milliseconds: 1500));
    expect(a.ply, 0, reason: 'slow waits two seconds a move');
    await tester.pump(const Duration(milliseconds: 600));
    expect(a.ply, 1);
    a.toggleAutoplay();
    // Let the engine's short delay after a move run out.
    await tester.pump(const Duration(seconds: 1));
  });
}
