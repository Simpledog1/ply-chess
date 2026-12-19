// The Chess Library: practice positions, PGN studies and the lesson screen.
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'no_engine.dart';
import 'training_test.dart' show plan;

import 'package:ply/library/learning_store.dart';
import 'package:ply/library/lessons.dart';
import 'package:ply/library/study.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/puzzle.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/services.dart';

final csv = File('assets/puzzles/lichess_starter.csv').readAsStringSync();

void main() {
  test('every lesson has four stable practice positions', () {
    final pack = parsePuzzleCsv(csv).puzzles;
    final all = libraryExamples(pack);
    final reversed = libraryExamples(pack.reversed);
    for (final l in libraryLessons) {
      final a = all[l.id]!;
      expect(a, hasLength(examplesPerLesson), reason: l.id);
      expect(a.every((p) => p.themes.contains(l.theme)), isTrue);
      expect(
        reversed[l.id]!.map((p) => p.id),
        a.map((p) => p.id),
        reason: 'order of the catalogue must not matter',
      );
    }
    final ids = [for (final a in all.values) ...a.map((p) => p.id)];
    expect(ids.toSet(), hasLength(ids.length), reason: 'no repeats');
    expect(
      libraryLessons.map((l) => l.id).toSet(),
      hasLength(libraryLessons.length),
    );
  });

  test('a PGN study keeps the comments and drops engine tags', () {
    final s = parseStudies(
      '[Event "Italian"]\n\n{A quiet start.} 1. e4 {[%eval 0.3] Grab the '
      'centre.} e5 (1... c5) 2. Nf3 {[%clk 0:01:00]} *',
    ).single;
    expect(s.title, 'Italian');
    expect(s.steps.map((x) => x.san), [null, 'e4', 'e5', 'Nf3']);
    expect(s.steps[0].comment, 'A quiet start.');
    expect(s.steps[1].comment, 'Grab the centre.');
    expect(s.steps[3].comment, '');
    expect(() => parseStudies('not a game'), throwsFormatException);
  });

  group('lesson positions stay put', () {
    final recorded =
        (jsonDecode(
          File('test/fixtures/lesson_examples.json').readAsStringSync(),
        ) as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, (v as List).cast<String>()),
        );

    test('the bundled pack gives the recorded positions', () {
      final got = libraryExamples(parsePuzzleCsv(csv).puzzles);
      for (final l in libraryLessons) {
        expect(got[l.id]!.map((p) => p.id), recorded[l.id], reason: l.id);
      }
    });

    test('more popular puzzles added to the pack do not displace them', () {
      final pack = parsePuzzleCsv(csv).puzzles;
      final first = libraryExamples(pack);
      final extra = [
        for (final l in libraryLessons)
          for (var i = 0; i < 6; i++)
            Puzzle.fromJson({
              ...first[l.id]!.first.toJson(),
              'id': 'lichess:extra${l.id}$i',
              'pop': 100,
              'n': 9999999,
            }),
      ];
      final got = libraryExamples([...pack, ...extra]);
      for (final l in libraryLessons) {
        expect(got[l.id]!.map((p) => p.id), recorded[l.id], reason: l.id);
      }
    });
  });

  testWidgets('open a lesson, solve a position, progress is saved', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('ply_library');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
    final learning = LearningStore();
    final store = GameStore(dir);
    final engine = noEngine();
    final catalogue = PuzzleCatalogue(dir);
    await tester.runAsync(() => catalogue.load(starterCsv: csv));
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Services(
        store: store,
        settings: settings,
        learning: learning,
        engine: engine,
        analysis: AnalysisController(
          engine: engine,
          store: store,
          settings: settings,
        ),
        browser: GamesBrowser(settings: settings),
        training: TrainingController(
          catalogue: catalogue,
          store: TrainingStore(dir),
        ),
        tab: ValueNotifier(0),
        child: const PlyApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Library'));
    await tester.pump();
    expect(find.text('Chess Library'), findsOneWidget);
    await tester.tap(find.text('The fork'));
    await tester.pump();
    expect(find.text('Your turn'), findsOneWidget);

    final lesson = libraryLessons.firstWhere((l) => l.id == 'fork');
    final puzzle = libraryExamples(catalogue.all)[lesson.id]!.first;
    for (var i = 1; i < puzzle.moves.length; i += 2) {
      final board = tester.widget<ChessBoard>(find.byType(ChessBoard));
      // On the real clock: solving writes the progress to disk.
      await tester.runAsync(() async {
        board.onMove!(Move.parse(puzzle.moves[i])! as NormalMove);
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump();
    }
    expect(find.text('Solved!'), findsOneWidget);
    expect(learning.solvedIds, {puzzle.id});
    await tester.tap(find.text('All lessons'));
    await tester.pump();
    expect(find.text('1 of 4 solved'), findsOneWidget);
    // Let the settings write finish before the folder is removed.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
  });

  testWidgets('a lesson solved before this version still counts', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('ply_library');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = noEngine();
    final catalogue = PuzzleCatalogue(dir);
    await tester.runAsync(() => catalogue.load(starterCsv: csv));
    final first = libraryExamples(catalogue.all)['fork']!.first;
    // Progress an older Ply kept in settings.json moves into the new store.
    final learning = LearningStore();
    await learning.importLegacy({first.id});
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Services(
        store: store,
        settings: settings,
        learning: learning,
        engine: engine,
        analysis: AnalysisController(
          engine: engine,
          store: store,
          settings: settings,
        ),
        browser: GamesBrowser(settings: settings),
        training: TrainingController(
          catalogue: catalogue,
          store: TrainingStore(dir),
        ),
        tab: ValueNotifier(0),
        child: const PlyApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Library'));
    await tester.pump();
    expect(find.text('1 of 4 solved'), findsOneWidget);
  });

  group('Train this idea', () {
    late Directory dir;
    late ValueNotifier<int> tab;
    setUp(() => dir = Directory.systemTemp.createTempSync('ply_lesson_train'));
    tearDown(() => dir.deleteSync(recursive: true));

    /// The fork lesson, open, with training set up as asked.
    Future<void> openFork(
      WidgetTester tester, {
      required bool profile,
      bool active = false,
    }) async {
      final settings = Settings(dir);
      final store = GameStore(dir);
      final engine = noEngine();
      final catalogue = PuzzleCatalogue(dir);
      late TrainingController training;
      // Built in real time: its save queue must not live in fake time.
      await tester.runAsync(() async {
        await catalogue.load(starterCsv: csv);
        training = TrainingController(
          catalogue: catalogue,
          store: TrainingStore(dir),
        );
        if (profile) {
          await training.createProfile(
            source: RatingSource.lichess,
            rating: 1500,
          );
          await training.skipCalibration();
        }
        if (active) await training.createCollection(plan(50));
      });
      tab = ValueNotifier(0);
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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
          training: training,
          tab: tab,
          child: const PlyApp(),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Library'));
      await tester.pump();
      await tester.tap(find.text('The fork'));
      await tester.pump();
    }

    testWidgets('without a training profile it explains and goes to Training', (
      tester,
    ) async {
      await openFork(tester, profile: false);
      await tester.ensureVisible(find.byKey(const Key('lesson-train')));
      await tester.tap(find.byKey(const Key('lesson-train')));
      await tester.pump();
      expect(
        find.text(
          'Set up Puzzle Training first, then come back and press '
          'Train this idea.',
        ),
        findsOneWidget,
      );
      expect(tab.value, 1);
    });

    testWidgets('with a collection already running it says so', (tester) async {
      await openFork(tester, profile: true, active: true);
      await tester.ensureVisible(find.byKey(const Key('lesson-train')));
      await tester.tap(find.byKey(const Key('lesson-train')));
      await tester.pump();
      expect(
        find.text(
          'Finish your current collection in Training before starting '
          'another.',
        ),
        findsOneWidget,
      );
      expect(tab.value, 1);
    });

    testWidgets('with a profile it opens the builder set to the idea', (
      tester,
    ) async {
      await openFork(tester, profile: true);
      await tester.ensureVisible(find.byKey(const Key('lesson-train')));
      await tester.tap(find.byKey(const Key('lesson-train')));
      await tester.pumpAndSettle();
      expect(find.text('Custom collection'), findsWidgets);
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Fork'))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('custom-size')))
            .controller!
            .text,
        '50',
      );
    });
  });

  for (final demonstrate in [true, false]) {
    testWidgets('a wrong practice move is marked red, then taken back'
        '${demonstrate ? '' : ', with Why? on request'}', (tester) async {
      final dir = Directory.systemTemp.createTempSync('ply_library');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = Settings(dir)..demonstrateWrong = demonstrate;
      final store = GameStore(dir);
      final engine = noEngine();
      final catalogue = PuzzleCatalogue(dir);
      await tester.runAsync(() => catalogue.load(starterCsv: csv));
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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
          training: TrainingController(
            catalogue: catalogue,
            store: TrainingStore(dir),
          ),
          tab: ValueNotifier(0),
          child: const PlyApp(),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Library'));
      await tester.pump();
      await tester.tap(find.text('The fork'));
      await tester.pump();
      final lesson = libraryLessons.firstWhere((l) => l.id == 'fork');
      final puzzle = libraryExamples(catalogue.all)[lesson.id]!.first;
      final start = Chess.fromSetup(Setup.parseFen(puzzle.fen))
          .play(Move.parse(puzzle.moves.first)!);
      final wrong = start.legalMoves.entries
          .expand(
            (e) => e.value.squares.map((t) => NormalMove(from: e.key, to: t)),
          )
          .firstWhere(
            (m) => m.uci != puzzle.moves[1] && !start.play(m).isCheckmate,
          );
      tester.widget<ChessBoard>(find.byType(ChessBoard)).onMove!(wrong);
      await tester.pump();
      expect(find.byIcon(Icons.close), findsOneWidget); // the red ✗
      expect(find.text('Checking why…'), findsNothing); // no engine: instant
      await tester.pump(const Duration(seconds: 2));
      expect(find.byIcon(Icons.close), findsNothing);
      expect(
        tester.widget<ChessBoard>(find.byType(ChessBoard)).onMove,
        isNotNull,
      );
      expect(find.text('Why?'), demonstrate ? findsNothing : findsOneWidget);
    });
  }
}
