// Wrong moves in the puzzle trainers (Woodpecker, Quick fix, Calibration,
// Your Blunders) are punished on the board when the engine can say how, and
// fall back to the plain red move when it cannot.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/services.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/puzzle_solver.dart';
import 'package:ply/training/refutation.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';

import 'no_engine.dart';
import 'training_test.dart' show pack, starterCsv, wrongMoveIn;

/// The opponent's first legal move: enough of a "refutation" for the wiring.
Future<List<String>?> firstLegal(String fen) async {
  final pos = Chess.fromSetup(Setup.parseFen(fen));
  final m = pos.legalMoves.entries.first;
  return ['${m.key.name}${m.value.squares.first.name}'];
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_demo'));
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // The OS clears the temp folder later.
    }
  });

  TrainingController make({PvFetcher? refute, bool demonstrate = true}) =>
      TrainingController(
        catalogue: PuzzleCatalogue(dir),
        store: TrainingStore(dir),
        refute: refute,
        demonstrate: () => demonstrate,
        replyDelay: const Duration(milliseconds: 10),
        wrongDelay: const Duration(milliseconds: 40),
        stepDelay: const Duration(milliseconds: 5),
        holdBeforeSolution: const Duration(milliseconds: 100),
      );

  testWidgets('Retry: the punishment plays, holds, and a click takes it back', (
    tester,
  ) async {
    final c = make(refute: firstLegal)..startQuickFix([pack.first]);
    addTearDown(c.closeSession);
    final s = c.session!;
    final start = s.solver.position.fen;
    expect(c.play(wrongMoveIn(s)), MoveVerdict.wrong);
    expect(s.searching, isTrue);
    expect(s.busy, isTrue);
    await tester.pump(const Duration(milliseconds: 1));
    expect(s.demo, isNotNull);
    expect(s.demo!.demo.good, isFalse);
    expect(s.message, s.demo!.demo.why.text);
    await tester.pump(const Duration(seconds: 2));
    // Held on the last frame: still locked, no timer takes it back.
    expect(s.demo!.done, isTrue);
    expect(s.busy, isTrue);
    expect(c.play(Move.parse(s.puzzle.moves[1])!), MoveVerdict.ignored);
    c.rewind();
    expect(s.demo, isNull);
    expect(s.busy, isFalse);
    expect(s.shownPosition, isNull);
    expect(s.boardPosition.fen, start);
    expect(c.play(Move.parse(s.puzzle.moves[1])!), isNot(MoveVerdict.ignored));
  });

  testWidgets('"Show best move" is a green demo and costs first-try credit', (
    tester,
  ) async {
    final c = make(refute: firstLegal)..startQuickFix([pack.first]);
    addTearDown(c.closeSession);
    final s = c.session!;
    c.play(wrongMoveIn(s));
    await tester.pump(const Duration(milliseconds: 1));
    c.showBestDemo();
    expect(s.demo!.demo.good, isTrue);
    expect(s.demo!.demo.moves.first, Move.parse(s.puzzle.moves[1]));
    expect(s.solver.hintLevel, 3);
    await tester.pump(const Duration(seconds: 3));
    c.rewind();
    expect(s.busy, isFalse);
  });

  testWidgets('with demonstrations off the red move is taken back as before, '
      'and Why? plays it', (tester) async {
    final c = make(refute: firstLegal, demonstrate: false)
      ..startQuickFix([pack.first]);
    addTearDown(c.closeSession);
    final s = c.session!;
    c.play(wrongMoveIn(s));
    expect(s.demo, isNull);
    expect(s.searching, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    expect(s.busy, isFalse);
    expect(s.shownPosition, isNull);
    c.why();
    await tester.pump(const Duration(milliseconds: 1));
    expect(s.demo, isNotNull);
    expect(s.shownPosition, isNotNull);
    c.rewind();
    expect(s.busy, isFalse);
  });

  testWidgets('a busy engine gives the plain red move, then takes it back', (
    tester,
  ) async {
    final c = make(refute: (fen) async => null)..startQuickFix([pack.first]);
    addTearDown(c.closeSession);
    final s = c.session!;
    c.play(wrongMoveIn(s));
    await tester.pump(const Duration(milliseconds: 1));
    expect(s.demo, isNull);
    expect(s.searching, isFalse);
    expect(s.busy, isTrue);
    await tester.pump(const Duration(milliseconds: 600));
    expect(s.busy, isFalse);
    expect(s.shownPosition, isNull);
  });

  testWidgets('leaving the puzzle mid-demo drops the demo', (tester) async {
    final c = make(refute: firstLegal)..startQuickFix([pack.first, pack[1]]);
    final s = c.session!;
    c.play(wrongMoveIn(s));
    await tester.pump(const Duration(milliseconds: 1));
    final demo = s.demo!;
    expect(c.nextQuickFix(), isTrue);
    expect(demo.playing, isFalse);
    expect(c.session, isNot(same(s)));
    await tester.pump(const Duration(seconds: 3)); // nothing fires late
    c.closeSession();
  });

  /// A controller in Reveal mode, started on the first puzzle.
  Future<TrainingController> reveal() async {
    final store = TrainingStore(dir);
    await store.load();
    final c = TrainingController(
      catalogue: PuzzleCatalogue(dir),
      store: store,
      refute: firstLegal,
      replyDelay: const Duration(milliseconds: 10),
      wrongDelay: const Duration(milliseconds: 40),
      stepDelay: const Duration(milliseconds: 5),
      holdBeforeSolution: const Duration(milliseconds: 100),
    );
    await c.createProfile(
      source: RatingSource.lichess,
      rating: 1500,
      wrongMove: WrongMoveBehavior.reveal,
    );
    c.startQuickFix([pack.first]);
    return c;
  }

  Future<void> until(bool Function() ok) async {
    for (var i = 0; i < 600 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  testWidgets('Reveal: the punishment, a short hold, then the solution', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final c = await reveal();
      final s = c.session!;
      c.play(wrongMoveIn(s));
      expect(s.over, isTrue);
      await until(() => s.demo != null);
      expect(s.demo, isNotNull);
      expect(s.message, endsWith('Here is the solution.'));
      expect(s.feedback, isNot(MoveFeedback.solution));
      await until(() => s.feedback == MoveFeedback.solution);
      expect(s.feedback, MoveFeedback.solution);
      expect(s.demo, isNull);
      c.closeSession();
    });
  });

  testWidgets('Reveal: a click skips the hold and shows the solution', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final c = await reveal();
      final s = c.session!;
      c.play(wrongMoveIn(s));
      await until(() => s.demo != null);
      c.rewind();
      expect(s.demo, isNull);
      expect(s.feedback, MoveFeedback.solution);
      c.closeSession();
    });
  });

  testWidgets('a controller told to reduce motion shows the end at once', (
    tester,
  ) async {
    final c = make(refute: firstLegal)
      ..reducedMotion = true
      ..startQuickFix([pack.first]);
    addTearDown(c.closeSession);
    final s = c.session!;
    c.play(wrongMoveIn(s));
    await tester.pump(const Duration(milliseconds: 1));
    expect(s.demo!.done, isTrue);
    expect(s.demo!.frame.step, s.demo!.demo.moves.length);
    c.rewind();
    expect(s.busy, isFalse);
  });

  testWidgets('Quick fix reads "Quick fix · Puzzle X of Y", never "null", and '
      'follows the OS reduced-motion setting', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalogue = PuzzleCatalogue(dir);
    await tester.runAsync(() => catalogue.load(starterCsv: starterCsv));
    final t = TrainingController(
      catalogue: catalogue,
      store: TrainingStore(dir),
      refute: firstLegal,
    );
    final settings = Settings(dir);
    final engine = noEngine();
    final store = GameStore(dir);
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
        training: t,
        tab: ValueNotifier(1),
        child: const PlyApp(),
      ),
    );
    await tester.pump();
    t.startQuickFix(catalogue.all.take(3).toList());
    await tester.pump();
    expect(find.text('Quick fix · Puzzle 1 of 3'), findsOneWidget);
    expect(find.textContaining('null'), findsNothing);
    t.play(wrongMoveIn(t.session!));
    await tester.pump(const Duration(milliseconds: 1));
    // The OS asked for calm: the refutation is already at its last frame.
    expect(t.reducedMotion, isTrue);
    expect(t.session!.demo!.done, isTrue);
    t.closeSession();
    await tester.pump(const Duration(seconds: 1));
  });
}
