// One record per position, shared by Your blunders and the habit drills.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/training/blunder_store.dart';
import 'package:ply/training/habit_deck.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/remediation.dart';

import 'habit_drill_test.dart' show mv, prevFen, quiet;

/// Position [i] of a habit; all are different positions.
HabitPosition spot(
  int i, {
  HabitId habit = HabitId.domino,
  String? prev = '',
}) => HabitPosition(
  habit: habit,
  gameId: 'g$i',
  ply: 21,
  fen: fenOf(i),
  playedSan: 'g3',
  playedUci: 'g2g3',
  bestUci: 'b1d2',
  bestSan: 'Nbd2',
  bestWin: 53,
  loss: 8,
  beforeLabel: '+0.30',
  afterLabel: '-0.60',
  prevFen: prev == null ? null : prevFen,
  prevUci: prev == null ? null : 'b8d7',
);

String fenOf(int i) => quiet.replaceFirst(RegExp(r'\d+$'), '${11 + i}');

void main() {
  late Directory dir;
  var now = DateTime(2026, 12, 30, 9);
  setUp(() {
    now = DateTime(2026, 12, 30, 9);
    dir = Directory.systemTemp.createTempSync('ply_deck');
  });
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A save still finishing: the OS clears the temp folder later.
    }
  });

  BlunderStore load() => BlunderStore(dir, clock: () => now);
  void days(int n) => now = now.add(Duration(days: n));
  HabitDeck deck(BlunderStore s, List<HabitPosition> l) =>
      HabitDeck.of(l, s, now: now);
  List<int> ids(List<HabitPosition> l) => [
    for (final p in l) int.parse(p.gameId.substring(1)),
  ];

  /// A record as 1.10 saved it.
  Map<String, dynamic> old(
    int i, {
    bool habit = false,
    required int box,
    required DateTime due,
    DateTime? tried,
    double? loss = 20,
  }) => {
    'p': {
      'id': '${habit ? 'habit:domino' : 'own'}:${fenOf(i)}',
      'src': habit ? 'habit' : 'own',
      'fen': prevFen,
      'moves': 'b8d7 b1d2',
      'r': 0,
      'th': '',
    },
    'played': 'g3',
    'box': box,
    'due': due.toIso8601String(),
    if (habit) 'habit': spot(i).toMeta(),
    if (!habit) 'loss': ?loss,
    'tried_at': ?tried?.toIso8601String(),
  };
  void save(List<Map<String, dynamic>> l) =>
      File('${dir.path}/blunders.json').writeAsStringSync(jsonEncode(l));

  group('the ladder', () {
    test('clean solves rest 7, 21 and 60 days, then retire', () async {
      final s = load();
      final id = spot(0).blunderId;
      await s.addHabit(spot(0), clean: true);
      for (final rest in [7, 21, 60]) {
        expect(s.byId(id)!.due, now.add(Duration(days: rest)));
        expect(s.byId(id)!.retired, isFalse);
        days(rest);
        await s.record(id, firstTry: true);
      }
      expect(s.byId(id)!.retired, isTrue);
      expect(deck(s, [spot(0)]).known, 1);
      expect(deck(s, [spot(0)]).pick(5), isEmpty);
      // Kept over a restart.
      await s.save();
      expect(load().byId(id)!.retired, isTrue);
    });

    test('a miss starts over with a one-day rest', () async {
      final s = load();
      final id = spot(0).blunderId;
      await s.addHabit(spot(0), clean: true);
      days(7);
      await s.record(id, firstTry: true);
      days(21);
      await s.record(id, firstTry: false);
      expect(deck(s, [spot(0)]).retry, hasLength(1));
      for (final rest in [1, 7, 21, 60]) {
        await s.record(id, firstTry: true);
        expect(s.byId(id)!.due, now.add(Duration(days: rest)));
        days(rest);
      }
    });

    test('a hinted solve is not clean', () async {
      final s = load();
      await s.addHabit(spot(0), clean: true);
      days(7);
      final d = HabitDrill([spot(0)], blunders: s)..hint();
      await d.play(mv('b1d2'));
      expect(d.outcomes.single, DrillMark.helped);
      expect(s.byId(spot(0).blunderId)!.missed, isTrue);
      expect(deck(s, [spot(0)]).retry, hasLength(1));
    });

    test('extra practice never pushes a position further away', () async {
      final s = load();
      final id = spot(0).blunderId;
      await s.addHabit(spot(0), clean: true);
      final due = s.byId(id)!.due;
      days(1);
      for (var i = 0; i < 5; i++) {
        await s.record(id, firstTry: true);
      }
      expect((s.byId(id)!.due, s.byId(id)!.step), (due, 2));
      await s.record(id, firstTry: false);
      expect(s.byId(id)!.missed, isTrue);
    });
  });

  group('merging the records of 1.10', () {
    final soon = DateTime(2026, 12, 29), later = DateTime(2027, 1, 2);

    test('a rest earned in a drill counts for a blunder never tried', () {
      save([
        old(0, box: 0, due: soon),
        old(0, habit: true, box: 2, due: later, tried: soon),
      ]);
      final s = load();
      expect(s.length, 1);
      expect(s.habitLength, 0);
      expect(s.due, isEmpty);
      final b = s.byId('own:${fenOf(0)}')!;
      expect((b.due, b.step, b.loss), (later, 1, 20));
      expect(b.habit, isNull);
    });

    test('a miss wins over a rest, whichever record has it', () {
      for (final missInDrill in [true, false]) {
        for (final swap in [true, false]) {
          final l = [
            old(
              0,
              box: missInDrill ? 3 : 0,
              due: missInDrill ? later : soon,
              tried: soon,
            ),
            old(
              0,
              habit: true,
              box: missInDrill ? 0 : 3,
              due: missInDrill ? soon : later,
              tried: soon,
            ),
          ];
          save(swap ? l.reversed.toList() : l);
          final s = load();
          expect(s.due.single.missed, isTrue);
          expect(s.due.single.habit, isNull);
          expect(s.due.single.loss, 20);
        }
      }
    });

    test('of two rests the earlier date counts; nothing is retired', () {
      save([
        old(0, box: 5, due: later.add(const Duration(days: 50)), tried: soon),
        old(0, habit: true, box: 2, due: later, tried: soon),
      ]);
      final b = load().byId('own:${fenOf(0)}')!;
      expect((b.due, b.retired), (later, false));
    });

    test('a file already converted reads back the same', () async {
      save([
        old(0, box: 0, due: soon),
        old(0, habit: true, box: 2, due: later, tried: soon),
        old(1, habit: true, box: 0, due: soon, tried: soon),
        old(2, box: 0, due: soon),
      ]);
      final s = load();
      await s.save();
      final file = File('${dir.path}/blunders.json');
      final text = file.readAsStringSync();
      expect(jsonDecode(text), hasLength(3));
      await load().save();
      expect(file.readAsStringSync(), text);
      expect((s.length, s.habitLength), (2, 1));
    });
  });

  group('the deck', () {
    test('missed first, then new, then due again; never resting', () async {
      final s = load();
      final all = [for (var i = 0; i < 6; i++) spot(i)];
      await s.addHabit(all[1], clean: true); // will be due again
      days(7);
      await s.addHabit(all[0], clean: true); // resting
      await s.addHabit(all[4]); // missed
      now = now.add(const Duration(minutes: 1));
      await s.addHabit(all[3]); // missed after it
      final d = deck(s, all);
      expect(ids(d.pick(10)), [4, 3, 2, 5, 1]);
      expect(ids(d.resting), [0]);
      expect(ids(d.pick(3)), [4, 3, 2]);
    });

    test('five clean drills in a row bring 25 different positions', () async {
      final s = load();
      final all = [for (var i = 0; i < 79; i++) spot(i)];
      final seen = <int>[];
      for (var round = 0; round < 5; round++) {
        final d = HabitDrill(deck(s, all).pick(5), blunders: s);
        while (!d.finished) {
          seen.add(ids([d.item]).single);
          await d.play(mv('b1d2'));
          d.next();
        }
      }
      expect(seen, hasLength(25));
      expect(seen.toSet(), hasLength(25));
    });

    test('a small pool gives fewer, without repeats', () {
      final l = [spot(0), spot(1), spot(0, habit: HabitId.impulse), spot(2)];
      expect(ids(deck(load(), l).pick(5)), [0, 1, 2]);
      expect(deck(load(), [spot(0, prev: null)]).pick(5), isEmpty);
    });

    test('practise anyway goes round the whole deck', () async {
      final s = load();
      final all = [for (var i = 0; i < 7; i++) spot(i)];
      for (final p in all) {
        await s.addHabit(p, clean: true);
        now = now.add(const Duration(minutes: 1));
      }
      s.retire(all[2]);
      final rounds = <List<int>>[];
      for (var round = 0; round < 3; round++) {
        final d = deck(s, all);
        expect(d.ready, 0);
        final pick = d.pick(3);
        rounds.add(ids(pick));
        for (final p in pick) {
          await s.record(p.blunderId, firstTry: true);
          now = now.add(const Duration(minutes: 1));
        }
      }
      expect(rounds, [
        [0, 1, 3],
        [4, 5, 6],
        [0, 1, 3],
      ]);
    });
  });

  group('shared with Your blunders', () {
    test('a drill result rests or returns the blunder at once', () async {
      save([for (var i = 0; i < 20; i++) old(i, box: 0, due: now)]);
      final s = load();
      var told = 0;
      s.addListener(() => told++);
      expect(s.today, hasLength(12));
      final d = HabitDrill([spot(0), spot(1), spot(2)], blunders: s);
      await d.play(mv('b1d2'));
      expect(told, 1);
      expect((s.doneToday, s.today.length), (1, 11));
      expect(s.byId('own:${fenOf(0)}')!.due, now.add(const Duration(days: 7)));
      d.next();
      await d.play(mv('g2g3'));
      expect((s.doneToday, s.today.length), (1, 11));
      expect(s.today.first.puzzle.id, 'own:${fenOf(1)}');
      d.next();
      // Known: gone from the queue, but not counted as solved.
      final undo = d.know()!;
      expect(d.outcomes.last, DrillMark.known);
      expect(d.finished, isTrue);
      expect((s.length, s.doneToday, s.today.length), (19, 1, 11));
      expect(s.due.map((b) => b.puzzle.id), isNot(contains('own:${fenOf(2)}')));
      await undo();
      expect((s.length, s.doneToday), (20, 1));
      expect(s.byId('own:${fenOf(2)}')!.triedAt, isNull);
      // Drills are no first tries at the puzzle: the theme statistics and
      // the count of blunders stay as they were.
      expect(s.firstAttempts, isEmpty);
    });

    test('knowing a position never seen before can be undone', () async {
      final s = load();
      final undo = s.retire(spot(0))!;
      expect(deck(s, [spot(0)]).known, 1);
      await undo();
      expect(s.byId(spot(0).blunderId), isNull);
      expect(s.retire(spot(0, prev: null)), isNull);
    });

    test('a miss brings a retired position back', () async {
      final s = load();
      await s.retire(spot(0))!();
      expect(deck(s, [spot(0)]).known, 0);
      s.retire(spot(0));
      await s.addHabit(spot(0));
      expect(deck(s, [spot(0)]).retry, hasLength(1));
    });
  });
}
