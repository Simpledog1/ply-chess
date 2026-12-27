// Habit Drill, the puzzle trainer and the Library lesson with their feedback
// on screen, in light and dark, at 1366x768 and 1920x1080: no overflow (a
// Flutter error fails the test), and with PLY_RENDER_DIR set the screens are
// also written out as PNGs for a visual check:
//   PLY_RENDER_DIR=out flutter test test/demo_layout_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/habits.dart';
import 'package:ply/library/lessons.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/refutation.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/board/feedback_board.dart';
import 'package:ply/ui/habit_drill_screen.dart';
import 'package:ply/ui/services.dart';
import 'package:ply/ui/training/training_screen.dart';

import 'habit_drill_feedback_test.dart' show withPv;
import 'habit_drill_test.dart' show item, mv;
import 'no_engine.dart';
import 'real_fonts.dart';
import 'training_test.dart' show wrongMoveIn;

final out = Platform.environment['PLY_RENDER_DIR'];
final csv = File('assets/puzzles/lichess_starter.csv').readAsStringSync();

Future<List<String>?> firstLegal(String fen) async {
  final pos = Chess.fromSetup(Setup.parseFen(fen));
  final m = pos.legalMoves.entries.first;
  return ['${m.key.name}${m.value.squares.first.name}'];
}

void main() {
  setUpAll(loadRealFonts);

  const sizes = [Size(1366, 768), Size(1920, 1080)];
  const modes = [ThemeMode.dark, ThemeMode.light];

  Future<void> shot(WidgetTester tester, GlobalKey key, String name) async {
    if (out == null) return;
    // Animations start at the first frame after a change: let them run.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.runAsync(() async {
      final b =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await b.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory(out!).createSync(recursive: true);
      File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final s in sizes) {
    for (final mode in modes) {
      final tag = '${s.width.toInt()}_${mode.name}';

      testWidgets('Habit Drill at $tag', (tester) async {
        size(tester, s);
        final key = GlobalKey();
        Future<HabitDrill> open({MoveEvaluator? evaluate}) async {
          final d = HabitDrill([
            withPv(),
            withPv(),
            withPv(),
          ], evaluate: evaluate);
          addTearDown(d.dispose);
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                theme: plyTheme(Brightness.light),
                darkTheme: plyTheme(Brightness.dark),
                themeMode: mode,
                home: HabitDrillScreen(d, key: ValueKey(d)),
              ),
            ),
          );
          return d;
        }

        var d = await open();
        await shot(tester, key, 'habit_${tag}_1_asking');
        d.hint();
        d.hint();
        await tester.pump();
        await shot(tester, key, 'habit_${tag}_2_hint');
        await d.play(mv('g2g3'));
        await tester.pump(const Duration(milliseconds: 700));
        await shot(tester, key, 'habit_${tag}_3_demo_playing');
        await tester.pump(const Duration(seconds: 3));
        await shot(tester, key, 'habit_${tag}_4_demo_held');
        d = await open(
          evaluate: (fen, mover) async => (win: 52.0, pv: <String>['c8b7']),
        );
        await d.play(mv('d4e5'));
        await tester.pump(const Duration(milliseconds: 400));
        await shot(tester, key, 'habit_${tag}_5_amber');
        await d.play(mv('b1d2'));
        await tester.pump(const Duration(milliseconds: 400));
        await shot(tester, key, 'habit_${tag}_6_pass');
        await tester.tap(find.text('See follow-up'));
        await tester.pump(const Duration(seconds: 3));
        await shot(tester, key, 'habit_${tag}_7_followup');
        final rushed = HabitDrill([item(habit: HabitId.impulse)]);
        addTearDown(rushed.dispose);
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: plyTheme(Brightness.light),
              darkTheme: plyTheme(Brightness.dark),
              themeMode: mode,
              home: HabitDrillScreen(rushed, key: ValueKey(rushed)),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 4));
        final board = tester.getRect(find.byType(ChessBoard));
        final sq = board.width / 8;
        final pen = await tester.startGesture(
          board.topLeft + Offset(1.5 * sq, 7.5 * sq),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await pen.moveTo(board.topLeft + Offset(3.5 * sq, 6.5 * sq));
        await pen.up();
        await tester.pump(const Duration(milliseconds: 500));
        await shot(tester, key, 'habit_${tag}_8_think');
      });

      testWidgets('puzzle trainer at $tag', (tester) async {
        size(tester, s);
        final dir = Directory.systemTemp.createTempSync('ply_demo_layout');
        addTearDown(() {
          try {
            dir.deleteSync(recursive: true);
          } on FileSystemException {
            // Cleared later by the OS.
          }
        });
        final catalogue = PuzzleCatalogue(dir);
        await tester.runAsync(() => catalogue.load(starterCsv: csv));
        final t = TrainingController(
          catalogue: catalogue,
          store: TrainingStore(dir),
          refute: firstLegal,
        );
        final settings = Settings(dir)..themeMode = mode;
        final engine = noEngine();
        final key = GlobalKey();
        await tester.pumpWidget(
          Services(
            store: GameStore(dir),
            settings: settings,
            engine: engine,
            analysis: AnalysisController(
              engine: engine,
              store: GameStore(dir),
              settings: settings,
            ),
            browser: GamesBrowser(settings: settings),
            training: t,
            tab: ValueNotifier(1),
            child: RepaintBoundary(key: key, child: const PlyApp()),
          ),
        );
        await tester.pump();
        t.startQuickFix([catalogue.all.first]);
        await tester.pump();
        expect(find.byType(TrainingScreen), findsOneWidget);
        await shot(tester, key, 'puzzle_${tag}_1_asking');
        t.play(wrongMoveIn(t.session!));
        await tester.pump(const Duration(milliseconds: 700));
        await shot(tester, key, 'puzzle_${tag}_2_demo_playing');
        await tester.pump(const Duration(seconds: 3));
        await shot(tester, key, 'puzzle_${tag}_3_demo_held');
        t.rewind();
        t.play(Move.parse(t.session!.puzzle.moves[1])!);
        await tester.pump(const Duration(milliseconds: 100));
        await shot(tester, key, 'puzzle_${tag}_4_correct');
        t.closeSession();
        await tester.pump(const Duration(seconds: 2));
      });

      testWidgets('decisive squares at $tag', (tester) async {
        size(tester, s);
        final key = GlobalKey();
        Future<void> held(
          String name,
          String fen,
          String played,
          List<String> pv,
        ) async {
          final before = Chess.fromSetup(Setup.parseFen(fen));
          final demo = await findRefutation(
            before: before,
            played: Move.parse(played)!,
            knownPv: pv,
          );
          final player = DemoPlayer(demo!)..play();
          addTearDown(player.dispose);
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                theme: plyTheme(Brightness.light),
                darkTheme: plyTheme(Brightness.dark),
                themeMode: mode,
                home: Scaffold(
                  body: Center(
                    child: SizedBox.square(
                      dimension: 600,
                      child: FeedbackBoard(
                        position: before,
                        orientation: Side.white,
                        demo: player,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 3));
          await shot(tester, key, 'marks_${tag}_$name');
        }

        await held('fork', '6k1/8/8/8/1n6/8/7P/R3K3 w - - 0 1', 'h2h3', [
          'b4c2',
          'e1d1',
          'c2a1',
        ]);
        await held('mate', Chess.initial.fen, 'f2f3', ['e7e5', 'g2g4', 'd8h4']);
        await held('hanging', '6k1/8/8/8/6b1/8/8/3Q3K w - - 0 1', 'h1g1', [
          'g4d1',
        ]);
      });

      testWidgets('library lesson at $tag', (tester) async {
        size(tester, s);
        final dir = Directory.systemTemp.createTempSync('ply_demo_layout');
        addTearDown(() {
          try {
            dir.deleteSync(recursive: true);
          } on FileSystemException {
            // Cleared later by the OS.
          }
        });
        final settings = Settings(dir)..themeMode = mode;
        final catalogue = PuzzleCatalogue(dir);
        await tester.runAsync(() => catalogue.load(starterCsv: csv));
        final engine = noEngine();
        final key = GlobalKey();
        await tester.pumpWidget(
          Services(
            store: GameStore(dir),
            settings: settings,
            engine: engine,
            analysis: AnalysisController(
              engine: engine,
              store: GameStore(dir),
              settings: settings,
            ),
            browser: GamesBrowser(settings: settings),
            training: TrainingController(
              catalogue: catalogue,
              store: TrainingStore(dir),
            ),
            tab: ValueNotifier(0),
            child: RepaintBoundary(key: key, child: const PlyApp()),
          ),
        );
        await tester.pump();
        await tester.tap(find.text('More'));
        await tester.pump();
        await tester.tap(find.text('Library'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(); // the menu runs its action after closing
        await tester.tap(find.text('The fork'));
        await tester.pump();
        await shot(tester, key, 'library_${tag}_0_list');
        await tester.tap(find.text('Open lesson'));
        await tester.pump();
        final lesson = libraryLessons.firstWhere((l) => l.id == 'fork');
        final puzzle = libraryExamples(catalogue.all)[lesson.id]!.first;
        final start = Chess.fromSetup(Setup.parseFen(puzzle.fen))
            .play(Move.parse(puzzle.moves.first)!);
        final wrong = start.legalMoves.entries
            .expand(
              (e) => e.value.squares.map((x) => NormalMove(from: e.key, to: x)),
            )
            .firstWhere((m) => m.uci != puzzle.moves[1]);
        await shot(tester, key, 'library_${tag}_1_asking');
        tester.widget<ChessBoard>(find.byType(ChessBoard)).onMove!(wrong);
        await tester.pump();
        await shot(tester, key, 'library_${tag}_2_wrong');
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }
}
