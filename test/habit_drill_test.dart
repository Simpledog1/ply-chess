import 'dart:async';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/blunder_store.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/remediation.dart';

/// Closed Ruy Lopez, White to move; reached by 10...Nb8-d7 from [prevFen].
const quiet =
    'r1bq1rk1/2pnbppp/p2p1n2/1p2p3/3PP3/1BP2N1P/PP3PP1/RNBQR1K1 w - - 1 11';
const prevFen =
    'rnbq1rk1/2p1bppp/p2p1n2/1p2p3/3PP3/1BP2N1P/PP3PP1/RNBQR1K1 b - - 0 10';

HabitPosition item({
  HabitId habit = HabitId.reflexiveTrade,
  String played = 'g2g3',
  String? prev = prevFen,
}) => HabitPosition(
  habit: habit,
  gameId: 'g1',
  ply: 20,
  fen: quiet,
  playedSan: 'g3',
  playedUci: played,
  bestUci: 'b1d2',
  bestSan: 'Nbd2',
  bestWin: 53,
  loss: 8,
  beforeLabel: '+0.30',
  afterLabel: '-0.60',
  prevFen: prev,
  prevUci: prev == null ? null : 'b8d7',
  seconds: 3,
);

NormalMove mv(String uci) => Move.parse(uci)! as NormalMove;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_hd'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// An evaluator answering from [wins] (move by FEN), counting its calls.
  ({MoveEvaluator eval, List<String> calls}) fake(Map<String, double> wins) {
    final calls = <String>[];
    return (
      eval: (fen, mover) async {
        calls.add(fen);
        final w = wins[fen];
        return w == null ? null : (win: w, pv: <String>[]);
      },
      calls: calls,
    );
  }

  String after(String uci) =>
      Chess.fromSetup(Setup.parseFen(quiet)).play(mv(uci)).fen;

  test('the engine\'s best move passes without a search', () async {
    final f = fake({});
    final d = HabitDrill([item()], evaluate: f.eval);
    await d.play(mv('b1d2'));
    expect(d.passed, isTrue);
    expect(d.state, DrillState.answered);
    expect(d.right, 1);
    expect(f.calls, isEmpty);
  });

  test('a move within 3 points passes, one beyond it fails', () async {
    final f = fake({after('a2a3'): 51, after('h3h4'): 40});
    final ok = HabitDrill([item()], evaluate: f.eval);
    await ok.play(mv('a2a3'));
    expect(ok.passed, isTrue);
    expect(ok.message, contains('holds'));

    final bad = HabitDrill([item()], evaluate: f.eval);
    await bad.play(mv('h3h4'));
    expect(bad.passed, isFalse);
    expect(bad.wrong, 1);
    expect(bad.message, contains('gives up 13 points'));
    // The comparison line names both moves and the loss, from engine data.
    expect(bad.message, contains('Your game move g3 lost 8 points'));
    expect(bad.message, contains('Nbd2'));
  });

  test('exactly at the limit still passes', () async {
    final f = fake({after('a2a3'): 50});
    final d = HabitDrill([item()], evaluate: f.eval);
    await d.play(mv('a2a3'));
    expect(d.passed, isTrue);
  });

  test('the move from the game fails at once', () async {
    final f = fake({});
    final d = HabitDrill([item()], evaluate: f.eval);
    await d.play(mv('g2g3'));
    expect(d.passed, isFalse);
    expect(d.message, contains('move from your game'));
    expect(f.calls, isEmpty);
  });

  test('a fine move that is the habit gets one free retry', () async {
    // dxe5 is an equal trade: within tolerance but the habit again.
    final f = fake({after('d4e5'): 52});
    final d = HabitDrill([item()], evaluate: f.eval);
    await d.play(mv('d4e5'));
    expect(d.state, DrillState.asking);
    expect(d.message, contains('habit'));
    expect(d.wrong, 0);
    await d.play(mv('d4e5'));
    expect(d.passed, isFalse);
    expect(d.state, DrillState.answered);
    expect(d.wrong, 1);
  });

  test('the retry can still be answered well', () async {
    final f = fake({after('d4e5'): 52, after('a2a3'): 52});
    final d = HabitDrill([item()], evaluate: f.eval);
    await d.play(mv('d4e5'));
    await d.play(mv('a2a3'));
    expect(d.passed, isTrue);
    expect(d.right, 1); // the free retry did not cost first-try credit
  });

  test('without a free engine only the best move can pass', () async {
    final d = HabitDrill([item()]);
    await d.play(mv('a2a3'));
    expect(d.passed, isFalse);
    expect(d.message, contains('Only the engine'));
  });

  test('a check shows Checking and a reset drops its stale answer', () async {
    final gate = Completer<MoveCheck?>();
    var cancels = 0;
    final d = HabitDrill(
      [item()],
      evaluate: (fen, mover) => gate.future,
      cancelSearch: () => cancels++,
    );
    final pending = d.play(mv('a2a3'));
    expect(d.checking, isTrue);
    expect(d.play(mv('h3h4')), completes); // ignored while checking
    d.reset();
    expect(cancels, 1);
    expect(d.state, DrillState.asking);
    gate.complete((win: 53.0, pv: <String>[])); // would have passed
    await pending;
    expect(d.state, DrillState.asking);
    expect(d.passed, isFalse);
    expect(d.right, 0);
  });

  test('skipping drops the check and the late answer lands nowhere', () async {
    final gate = Completer<MoveCheck?>();
    var cancels = 0;
    final d = HabitDrill(
      [item(), item(played: 'a2a3')],
      evaluate: (fen, mover) => gate.future,
      cancelSearch: () => cancels++,
    );
    final pending = d.play(mv('h3h4'));
    d.skip();
    expect(cancels, 1);
    expect(d.index, 1);
    expect(d.skipped, 1);
    gate.complete((win: 10.0, pv: <String>[]));
    await pending;
    expect(d.index, 1);
    expect(d.state, DrillState.asking);
    expect(d.wrong, 0);
  });

  test('a search that never finished can be tried again', () async {
    final d = HabitDrill([item()], evaluate: (_, _) async => null);
    await d.play(mv('a2a3'));
    expect(d.state, DrillState.asking);
    expect(d.message, contains('Could not check'));
  });

  group('Think first', () {
    test(
      'rushed positions start locked and ignore moves until unlocked',
      () async {
        final d = HabitDrill([item(habit: HabitId.impulse)]);
        expect(d.locked, isTrue);
        await d.play(mv('b1d2'));
        expect(d.state, DrillState.locked);
        d.unlock(); // the countdown ran out
        expect(d.state, DrillState.asking);
        await d.play(mv('b1d2'));
        expect(d.passed, isTrue);
      },
    );

    test('time trouble locks too, and the wait can be off', () {
      expect(HabitDrill([item(habit: HabitId.timeTrouble)]).locked, isTrue);
      final off = HabitDrill([item(habit: HabitId.impulse)], thinkSeconds: 0);
      expect(off.locked, isFalse);
    });

    test('the chosen wait is remembered, and a broken value ignored', () async {
      final s = Settings(dir);
      expect(s.thinkSeconds, 10);
      await s.update((x) => x.thinkSeconds = 0);
      final again = Settings(dir);
      await again.load();
      expect(again.thinkSeconds, 0);
      File('${dir.path}/settings.json')
          .writeAsStringSync('{"thinkSeconds": -4}');
      final broken = Settings(dir);
      await broken.load();
      expect(broken.thinkSeconds, 10);
    });

    test('other habits are never locked, and each new position re-locks', () {
      expect(HabitDrill([item()]).locked, isFalse);
      final d = HabitDrill([
        item(habit: HabitId.impulse),
        item(habit: HabitId.impulse),
      ])..unlock();
      d.next();
      expect(d.locked, isTrue);
    });
  });

  group('queue and focus', () {
    test(
      'a failed position joins the blunder queue, practised by habit',
      () async {
        final store = BlunderStore(dir);
        final d = HabitDrill([item()], blunders: store);
        await d.play(mv('g2g3'));
        // The write is not awaited by the drill: wait for the file.
        final file = File('${dir.path}/blunders.json');
        for (var i = 0; i < 200 && !file.existsSync(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(store.habitLength, 1);
        expect(store.dueHabit, hasLength(1));
        // It never shows up in the exact-move queue.
        expect(store.due, isEmpty);
        expect(store.length, 0);
        final saved = store.dueHabit.single;
        final back = HabitPosition.fromBlunder(
          saved.puzzle,
          saved.played,
          saved.habit!,
        )!;
        expect(back.fen, quiet);
        expect(back.bestUci, 'b1d2');
        expect(back.habit, HabitId.reflexiveTrade);
        expect(back.bestWin, 53);
        // Saved on disk and read back by a new store.
        expect(BlunderStore(dir).habitLength, 1);
      },
    );

    test('solving it later moves it further away; failing resets it', () async {
      var now = DateTime(2026, 12, 1);
      final store = BlunderStore(dir, clock: () => now);
      await store.addHabit(item());
      final id = store.dueHabit.single.puzzle.id;
      await store.record(id, firstTry: true);
      expect(store.dueHabit, isEmpty);
      now = DateTime(2026, 12, 3);
      expect(store.dueHabit, hasLength(1));
      await store.addHabit(item()); // failed again: back to the start
      expect(store.byId(id)!.missed, isTrue);
    });

    test('a first move cannot be kept (no opponent move before it)', () async {
      final store = BlunderStore(dir);
      await store.addHabit(item(prev: null));
      expect(store.habitLength, 0);
    });

    test('finishing the last position reports once', () async {
      var done = 0;
      final d = HabitDrill([item()], onComplete: () => done++);
      await d.play(mv('b1d2'));
      d.next();
      d.next();
      expect(d.finished, isTrue);
      expect(done, 1);
    });
  });
}
