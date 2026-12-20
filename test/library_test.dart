// The Chess Library: practice positions, PGN studies and the lesson screen.
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/gestures.dart';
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
import 'package:ply/ui/board/feedback_board.dart';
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

  group('the lesson shelves', () {
    test('there are many lessons, each on a known shelf', () {
      expect(libraryLessons.length, greaterThanOrEqualTo(35));
      for (final l in libraryLessons) {
        expect(libraryShelves, contains(l.shelf), reason: l.id);
      }
      var shown = 0;
      for (final shelf in libraryShelves) {
        final lessons = lessonsOnShelf(shelf);
        expect(lessons, isNotEmpty, reason: shelf);
        shown += lessons.length;
      }
      expect(shown, libraryLessons.length);
    });

    test('a shelf runs from beginner to advanced', () {
      const order = ['Beginner', 'Intermediate', 'Advanced'];
      for (final shelf in libraryShelves) {
        final levels = [
          for (final l in lessonsOnShelf(shelf)) order.indexOf(l.level),
        ];
        expect(levels, everyElement(isNonNegative), reason: shelf);
        expect(levels, [...levels]..sort(), reason: shelf);
      }
    });

    test('every lesson pins four positions of its own theme', () {
      final byId = {for (final p in parsePuzzleCsv(csv).puzzles) p.id: p};
      final seen = <String>{};
      for (final l in libraryLessons) {
        expect(l.pinned, hasLength(examplesPerLesson), reason: l.id);
        for (final id in l.pinned) {
          expect(byId[id], isNotNull, reason: '${l.id} $id');
          expect(byId[id]!.themes, contains(l.theme), reason: '${l.id} $id');
          expect(seen.add(id), isTrue, reason: 'repeat: $id');
        }
      }
    });

    test('lessons teach the themes beginners meet', () {
      final themes = {for (final l in libraryLessons) l.theme};
      expect(
        themes,
        containsAll([
          'fork',
          'pin',
          'skewer',
          'doubleCheck',
          'discoveredCheck',
          'attraction',
          'smotheredMate',
          'anastasiaMate',
          'arabianMate',
          'bodenMate',
          'operaMate',
          'promotion',
          'underPromotion',
          'enPassant',
          'zugzwang',
          'intermezzo',
        ]),
      );
    });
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

  testWidgets('the Library is laid out in shelves you can scroll through', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('ply_shelves');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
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
        learning: LearningStore(),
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
    expect(
      find.text(
        '${libraryLessons.length} lessons on ${libraryShelves.length} '
        'shelves',
      ),
      findsOneWidget,
    );
    // Shelves are built lazily, so scroll until each one exists.
    Future<void> reveal(Finder what) async {
      for (var i = 0; i < 40 && what.evaluate().isEmpty; i++) {
        await tester.dragFrom(const Offset(300, 500), const Offset(0, -300));
        await tester.pump();
      }
      expect(what, findsOneWidget);
    }

    for (final shelf in libraryShelves) {
      await reveal(find.byKey(Key('shelf-$shelf')));
    }
    await reveal(find.text('Smothered mate'));
  });

  testWidgets('each shelf is a page listed when the pointer is on Library', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('ply_pages');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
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
        learning: LearningStore(),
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
    expect(find.text('The fork'), findsOneWidget);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    Future<void> pick(String page) async {
      await mouse.moveTo(tester.getCenter(find.text('Library')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.widgetWithText(MenuItemButton, page));
      await mouse.moveTo(const Offset(700, 450));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(); // the menu runs its action after closing
    }

    await mouse.moveTo(tester.getCenter(find.text('Library')));
    await tester.pump(const Duration(milliseconds: 500));
    for (final shelf in ['All lessons', ...libraryShelves]) {
      expect(find.widgetWithText(MenuItemButton, shelf), findsOneWidget);
    }
    await mouse.moveTo(const Offset(700, 450));
    await tester.pump(const Duration(milliseconds: 500));

    await pick('Checkmate patterns');
    expect(find.text('Smothered mate'), findsOneWidget);
    expect(find.text('The fork'), findsNothing);
    expect(find.text('Checkmate patterns'), findsOneWidget);

    await pick('All lessons');
    expect(find.text('The fork'), findsOneWidget);
    await mouse.removePointer();
  });

  test(
    'each lesson has a preview that is not one of its practice positions',
    () {
      final pack = parsePuzzleCsv(csv).puzzles;
      final practice = {
        for (final list in libraryExamples(pack).values)
          ...list.map((p) => p.id),
      };
      for (final l in libraryLessons) {
        final preview = lessonPreview(l, pack, practice)!;
        expect(preview.themes, contains(l.theme), reason: l.id);
        expect(practice, isNot(contains(preview.id)), reason: l.id);
        expect(
          lessonPreview(l, pack.reversed, practice)!.id,
          preview.id,
          reason: 'order of the catalogue must not matter',
        );
      }
    },
  );

  Future<PuzzleCatalogue> openLibrary(WidgetTester tester, Size size) async {
    final dir = Directory.systemTemp.createTempSync('ply_preview');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = noEngine();
    final catalogue = PuzzleCatalogue(dir);
    await tester.runAsync(() => catalogue.load(starterCsv: csv));
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tab = ValueNotifier(5);
    await tester.pumpWidget(
      Services(
        store: store,
        settings: settings,
        learning: LearningStore(),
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
        tab: tab,
        child: const PlyApp(),
      ),
    );
    await tester.pump();
    return catalogue;
  }

  testWidgets('wide: a list of lessons beside one preview of the chosen idea', (
    tester,
  ) async {
    await openLibrary(tester, const Size(1440, 900));
    expect(find.byType(ChessBoard), findsOneWidget, reason: 'not one each');
    final preview = find.byKey(const Key('lesson-preview'));
    Finder inPreview(String text) =>
        find.descendant(of: preview, matching: find.text(text));
    expect(inPreview('Loose pieces'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lesson-fork')));
    await tester.pump();
    expect(inPreview('The fork'), findsOneWidget);
    var board = tester.widget<FeedbackBoard>(find.byType(FeedbackBoard));
    expect(board.arrow, isNotNull, reason: 'the arrow shows the idea');
    expect(board.onMove, isNull);
    expect(board.demo, isNull);

    await tester.tap(find.text('Play the idea'));
    await tester.pump();
    board = tester.widget<FeedbackBoard>(find.byType(FeedbackBoard));
    expect(board.demo, isNotNull);
    await tester.pump(const Duration(seconds: 10));

    await tester.tap(find.text('Open lesson'));
    await tester.pump();
    expect(find.text('Your turn'), findsOneWidget);
  });

  testWidgets('wide: clicking the chosen lesson again opens it', (
    tester,
  ) async {
    await openLibrary(tester, const Size(1440, 900));
    await tester.tap(find.byKey(const Key('lesson-fork')));
    await tester.pump();
    expect(find.text('Your turn'), findsNothing);
    await tester.tap(find.byKey(const Key('lesson-fork')));
    await tester.pump();
    expect(find.text('Your turn'), findsOneWidget);
  });

  testWidgets('narrow: no preview, a tap opens the lesson', (tester) async {
    await openLibrary(tester, const Size(420, 800));
    expect(find.byKey(const Key('lesson-preview')), findsNothing);
    expect(find.byType(ChessBoard), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('lesson-hanging')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('lesson-hanging')));
    await tester.pump();
    expect(find.text('Your turn'), findsOneWidget);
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
    await tester.tap(find.text('Open lesson'));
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
      await tester.tap(find.text('Open lesson'));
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

    testWidgets('with a collection already running it still opens the '
        'builder', (tester) async {
      await openFork(tester, profile: true, active: true);
      await tester.ensureVisible(find.byKey(const Key('lesson-train')));
      await tester.tap(find.byKey(const Key('lesson-train')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Finish your current collection'),
        findsNothing,
      );
      expect(find.text('Custom collection'), findsWidgets);
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Fork'))
            .selected,
        isTrue,
      );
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
      await tester.tap(find.text('Open lesson'));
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
