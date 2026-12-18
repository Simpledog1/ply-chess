import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/audio/sounds.dart';
import 'package:ply/engine/uci.dart';
import 'package:ply/training/move_explainer.dart';
import 'package:ply/training/refutation.dart';

import 'uci_test.dart' show FakeEngine;

Position pos(String fen) => Chess.fromSetup(Setup.parseFen(fen));
Move mv(String uci) => Move.parse(uci)!;

/// Fool's mate: 1.f3 e5 2.g4 Qh4#.
final foolsPv = ['e7e5', 'g2g4', 'd8h4'];

void main() {
  group('findRefutation', () {
    test('a stored line is used without any search', () async {
      var searches = 0;
      final d = await findRefutation(
        before: Chess.initial,
        played: mv('f2f3'),
        knownPv: foolsPv,
        fetch: (_) async {
          searches++;
          return null;
        },
      );
      expect(searches, 0);
      expect(d!.moves, hasLength(3)); // opponent, you, opponent: ends on mate
      expect(d.why.text, 'Allows checkmate in 2.');
      expect(d.good, isFalse);
    });

    test('with no stored line it asks the engine once, for the position '
        'after the wrong move', () async {
      final asked = <String>[];
      final d = await findRefutation(
        before: Chess.initial,
        played: mv('f2f3'),
        fetch: (fen) async {
          asked.add(fen);
          return foolsPv;
        },
      );
      expect(asked, [Chess.initial.play(mv('f2f3')).fen]);
      expect(d, isNotNull);
    });

    test(
      'an odd number of plies is kept: a long line is cut to three',
      () async {
        final d = await findRefutation(
          before: pos('6k1/8/8/4p3/3R4/8/P7/3Q2K1 w - - 0 1'),
          played: mv('a2a3'),
          knownPv: ['e5d4', 'd1d4', 'g8f8', 'g1f1', 'f8e8', 'f1e2'],
        );
        expect(d!.moves.length.isOdd, isTrue);
        expect(d.moves, hasLength(3));
      },
    );

    test('no engine, a busy engine or a failed search give no demo', () async {
      expect(
        await findRefutation(before: Chess.initial, played: mv('f2f3')),
        isNull,
      );
      expect(
        await findRefutation(
          before: Chess.initial,
          played: mv('f2f3'),
          fetch: (_) async => null,
        ),
        isNull,
      );
      // An illegal line is cut at its first bad move; nothing legal: null.
      expect(
        await findRefutation(
          before: Chess.initial,
          played: mv('f2f3'),
          knownPv: ['e2e4'],
        ),
        isNull,
      );
    });

    test('a search that takes too long is abandoned and cancelled', () async {
      var cancels = 0;
      final never = Completer<List<String>?>();
      final d = await findRefutation(
        before: Chess.initial,
        played: mv('f2f3'),
        fetch: (_) => never.future,
        timeout: const Duration(milliseconds: 20),
        cancel: () => cancels++,
      );
      expect(d, isNull);
      expect(cancels, 1);
    });
  });

  group('engineFetcher', () {
    Future<UciEngine> started(FakeEngine t) async {
      final e = UciEngine(t);
      await e.init();
      return e;
    }

    test(
      'searches the position for a short time and returns the line',
      () async {
        final t = FakeEngine()
          ..searchOutput = ['info depth 12 score cp -300 pv e7e5 g2g4 d8h4'];
        final e = await started(t);
        final pv = await engineFetcher(() async => e)(Chess.initial.fen);
        expect(pv, foolsPv);
        expect(t.sent, contains('go movetime 250'));
      },
    );

    test('never starts while a bulk review owns the engine', () async {
      final t = FakeEngine();
      final e = await started(t);
      final pv = await engineFetcher(() async => e, busy: () => true)(
        Chess.initial.fen,
      );
      expect(pv, isNull);
      expect(t.sent.where((s) => s.startsWith('go')), isEmpty);
    });

    test(
      'a line from a too shallow search is refused, a mate is not',
      () async {
        final shallow = FakeEngine()
          ..searchOutput = ['info depth 3 score cp 20 pv e7e5'];
        var e = await started(shallow);
        expect(await engineFetcher(() async => e)(Chess.initial.fen), isNull);
        final mate = FakeEngine()
          ..searchOutput = ['info depth 3 score mate 2 pv e7e5 g2g4 d8h4'];
        e = await started(mate);
        expect(
          await engineFetcher(() async => e)(Chess.initial.fen),
          isNotNull,
        );
      },
    );

    test('an engine that cannot start is not an error', () async {
      final pv = await engineFetcher(
        () async => throw EngineException('no engine'),
      )(Chess.initial.fen);
      expect(pv, isNull);
    });
  });

  group('DemoPlayer', () {
    Demo fools() => Demo(
      Chess.initial.play(mv('f2f3')),
      [mv('e7e5'), mv('g2g4'), mv('d8h4')],
      explainWrongMove(Chess.initial, mv('f2f3'), [
        mv('e7e5'),
        mv('g2g4'),
        mv('d8h4'),
      ]),
    );

    testWidgets('plays arrow, move, arrow, move... then holds the last frame', (
      tester,
    ) async {
      final played = <Sfx>[];
      final p = DemoPlayer(fools(), sound: played.add);
      addTearDown(p.dispose);
      expect(p.frame.step, 0);
      p.play();
      expect(p.playing, isTrue);
      expect(p.frame.arrow, (Square.fromName('e7'), Square.fromName('e5')));
      await tester.pump(const Duration(milliseconds: 230));
      expect(p.frame.step, 1);
      expect(p.frame.arrow, isNull);
      expect(played, [Sfx.move]);
      await tester.pump(const Duration(milliseconds: 330));
      expect(p.frame.arrow, (Square.fromName('g2'), Square.fromName('g4')));
      await tester.pump(const Duration(seconds: 2));
      expect(p.done, isTrue);
      expect(p.playing, isFalse);
      expect(p.frame.step, 3);
      expect(played.last, Sfx.mate);
      expect(p.frame.marks, contains(Square.fromName('e1'))); // mated king
      // The whole thing took about 540 ms per ply.
      expect(p.frame.position.isCheckmate, isTrue);
    });

    testWidgets('cancel stops at once, mid-ply, and can replay', (
      tester,
    ) async {
      final played = <Sfx>[];
      final p = DemoPlayer(fools(), sound: played.add)..play();
      addTearDown(p.dispose);
      await tester.pump(const Duration(milliseconds: 230));
      p.cancel();
      expect(p.playing, isFalse);
      expect(p.cancelled, isTrue);
      final step = p.frame.step;
      await tester.pump(const Duration(seconds: 3));
      expect(p.frame.step, step); // nothing more happened
      expect(played, hasLength(1));
      p.play();
      expect(p.cancelled, isFalse);
      await tester.pump(const Duration(seconds: 3));
      expect(p.done, isTrue);
    });

    testWidgets('cancel after the end rewinds (the board is released)', (
      tester,
    ) async {
      final p = DemoPlayer(fools())..play();
      addTearDown(p.dispose);
      await tester.pump(const Duration(seconds: 3));
      expect(p.done, isTrue);
      p.cancel();
      expect(p.done, isFalse);
      expect(p.cancelled, isTrue);
    });

    testWidgets('a fork is marked when it lands, its prize at the end', (
      tester,
    ) async {
      final d = await findRefutation(
        before: pos('6k1/8/8/8/1n6/8/7P/R3K3 w - - 0 1'),
        played: mv('h2h3'),
        knownPv: ['b4c2', 'e1d1', 'c2a1'],
      );
      final p = DemoPlayer(d!)..play();
      addTearDown(p.dispose);
      await tester.pump(const Duration(milliseconds: 230));
      expect(p.frame.step, 1);
      expect(
        p.frame.marks,
        containsAll([Square.fromName('c2'), Square.fromName('a1')]),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(p.done, isTrue);
      expect(p.frame.marks, [Square.fromName('a1')]);
    });

    testWidgets('reduced motion jumps to the final frame without timers', (
      tester,
    ) async {
      final p = DemoPlayer(fools(), instant: true)..play();
      addTearDown(p.dispose);
      expect(p.done, isTrue);
      expect(p.frame.step, 3);
    });

    testWidgets('disposing mid-play leaves no timer behind', (tester) async {
      final p = DemoPlayer(fools())..play();
      p.dispose();
      await tester.pump(const Duration(seconds: 3));
    });
  });

  test('bestDemo and continuation are green demos', () {
    final before = pos('6k1/8/8/3q4/8/8/8/3R2K1 w - - 0 1');
    final best = bestDemo(before, ['d1d5'])!;
    expect(best.good, isTrue);
    expect(best.why.text, 'Wins Black\'s queen.');
    final after = before.play(mv('d1d5'));
    final cont = continuation(after, ['g8f8', 'd5d8', 'f8e7', 'zzzz'])!;
    expect(cont.moves, hasLength(3));
    expect(continuation(after, const []), isNull);
  });
}
