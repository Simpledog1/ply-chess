import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/remediation.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';

import 'training_test.dart' show plan, solve, starterCsv;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_quick'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<TrainingController> open() async {
    final catalogue = PuzzleCatalogue(dir);
    await catalogue.load(starterCsv: starterCsv);
    final store = TrainingStore(dir);
    await store.load();
    return TrainingController(
      catalogue: catalogue,
      store: store,
      replyDelay: const Duration(milliseconds: 5),
      wrongDelay: const Duration(milliseconds: 10),
      stepDelay: const Duration(milliseconds: 2),
    );
  }

  test(
    'a quick fix never touches the Woodpecker collection or rating',
    () async {
      final c = await open();
      await c.createProfile(source: RatingSource.lichess, rating: 1500);
      await c.skipCalibration();
      final col = await c.createCollection(plan(50));
      // A collection puzzle is on the board, unsolved.
      expect(c.nextInCycle(), isTrue);
      final waiting = c.session!.puzzle.id;
      final estimate = c.profile!.estimate;
      final deviation = c.profile!.deviation;
      final done = c.active!.currentCycle!.done;

      final quick = quickFixPuzzles(
        c.catalogue.all,
        HabitId.ignoredThreat,
        rating: 1500,
        count: 3,
      );
      expect(quick, hasLength(3));
      expect(c.startQuickFix(quick), isTrue);
      expect(c.session!.kind, SessionKind.quickFix);
      expect(c.session!.total, 3);
      for (var i = 0; i < 3; i++) {
        await solve(c);
        if (i < 2) expect(c.nextQuickFix(), isTrue);
      }
      expect(c.nextQuickFix(), isFalse);
      c.closeSession();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Same collection, same cycle position, same estimate: nothing recorded.
      expect(c.active!.id, col.id);
      expect(c.active!.currentCycle!.done, done);
      expect(c.profile!.estimate, estimate);
      expect(c.profile!.deviation, deviation);
      // And the collection resumes with the puzzle it was waiting on.
      expect(c.nextInCycle(), isTrue);
      expect(c.session!.puzzle.id, waiting);
      expect(c.session!.kind, SessionKind.collection);
    },
  );

  test('a quick fix runs without a training profile at all', () async {
    final c = await open();
    expect(c.profile, isNull);
    final quick = quickFixPuzzles(
      c.catalogue.all,
      HabitId.missedPunish,
      rating: 1200,
      count: 2,
    );
    expect(c.startQuickFix(quick), isTrue);
    await solve(c);
    expect(c.session!.result!.solved, isTrue);
    expect(c.profile, isNull);
    expect(c.store.collections, isEmpty);
  });

  test('an empty quick fix does not start', () async {
    final c = await open();
    expect(c.startQuickFix(const []), isFalse);
    expect(c.session, isNull);
  });
}
