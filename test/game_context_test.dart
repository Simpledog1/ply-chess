// Your own positions say which game they come from, can be stepped back, and
// show why the move you played there failed.
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/review.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/training/blunder_store.dart';
import 'package:ply/training/game_context.dart';
import 'package:ply/training/habit_drill.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/habit_drill_screen.dart';

import 'habit_drill_test.dart' show item, mv;

/// White hangs the queen with 3. Qxe5+.
const pgn =
    '[White "Me"]\n[Black "Rival"]\n[TimeControl "600"]\n\n'
    '1. e4 {[%clk 0:09:58]} e5 {[%clk 0:09:55]} '
    '2. Qh5 {[%clk 0:09:50]} Nc6 {[%clk 0:09:40]} '
    '3. Qxe5+ {[%clk 0:09:20]} Nxe5 {[%clk 0:09:38]} *';

SavedGame saved([String id = 'g1']) => SavedGame(
  id: id,
  pgn: ChessGame.fromPgn(pgn).toPgn(),
  addedAt: DateTime(2026, 12, 1),
  myColor: Side.white,
);

final fen = saved().game.positionAt(4).fen;

Map<String, dynamic> stored({String? gameId}) => {
  'p': {
    'id': 'own:$fen',
    'src': 'own',
    'fen': saved().game.positionAt(3).fen,
    'moves': 'b8c6 f1c4',
    'r': 0,
    'th': '',
  },
  'played': 'Qxe5+',
  'box': 0,
  'due': DateTime(2026).toIso8601String(),
  'loss': 40,
  'g': ?gameId,
  if (gameId != null) 'ply': 4,
};

void main() {
  const t = Thresholds();

  group('the context of a blunder', () {
    test('names the game, the move and the time', () {
      final c = blunderContext(Blunder.fromJson(stored(gameId: 'g1')), [
        saved(),
      ], t)!;
      expect(c.title, 'vs. Rival · Move 3 · You played Qxe5+ (Blunder) · 30 s');
      expect(c.canGoBack, 2);
      expect(c.steps[1].$2, 'd1h5');
      expect(c.steps[2].$1.fen, saved().game.positionAt(2).fen);
    });

    test('kept before games were remembered: found by its position', () {
      final b = Blunder.fromJson(stored());
      expect(b.gameId, isNull);
      expect(blunderContext(b, [saved('other')], t)!.opponent, 'Rival');
    });

    test('without the game there is one step back and no opponent', () {
      final c = blunderContext(Blunder.fromJson(stored()), const [], t)!;
      expect(c.title, 'Move 3 · You played Qxe5+ (Blunder)');
      expect(c.canGoBack, 1);
    });

    test('survives saving', () {
      final b = Blunder.fromJson(
        Blunder.fromJson(stored(gameId: 'g1')).toJson(),
      );
      expect((b.gameId, b.ply), ('g1', 4));
    });
  });

  group('solving', () {
    late Directory dir;
    late TrainingController training;
    setUp(() => dir = Directory.systemTemp.createTempSync('ply_ctx'));
    tearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // A save still finishing: the OS clears the temp folder later.
      }
    });

    TrainingController open() {
      final blunders = _Fixed(dir, Blunder.fromJson(stored(gameId: 'g1')));
      return training = TrainingController(
        blunders: blunders,
        contextOf: (b) => blunderContext(b, [saved()], t),
        catalogue: PuzzleCatalogue(dir),
        store: TrainingStore(dir),
        wrongDelay: Duration.zero,
        refute: (fen) async => ['c6e5'],
        demonstrate: () => false,
      )..startBlunders();
    }

    testWidgets('stepping back locks the board and snaps back', (tester) async {
      open();
      final s = training.session!;
      final start = s.boardPosition.fen;
      training.peek(2);
      expect(s.boardPosition.fen, saved().game.positionAt(2).fen);
      expect(training.play(mv('f1c4')).name, 'ignored');
      training.peek(9); // never further than there is
      expect(s.peek, 2);
      training.peek(0);
      expect(s.boardPosition.fen, start);
    });

    testWidgets(
      'the game move again is called out, then explained at the end',
      (tester) async {
        open();
        final s = training.session!;
        training.play(mv('h5e5'));
        expect(s.message, contains('what you played in the game'));
        await tester.pump(const Duration(seconds: 1));
        await training.whyGameMove(); // not before the end
        expect(s.demo, isNull);
        training.play(mv('f1c4'));
        expect(s.over, isTrue);
        final end = s.boardPosition.fen;
        await training.whyGameMove();
        expect(s.demo!.demo.good, isFalse);
        expect(s.message, startsWith('Qxe5+:'));
        await tester.pump(const Duration(seconds: 5));
        expect(s.demo, isNotNull, reason: 'the solution must not replace it');
        training.rewind();
        expect(s.demo, isNull);
        expect(s.boardPosition.fen, end);
        await tester.pump(const Duration(seconds: 5));
      },
    );
  });

  testWidgets('habit drill: banner, dashed arrow, step back, why', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final d = HabitDrill([item()], fetch: (fen) async => ['c7c5']);
    addTearDown(d.dispose);
    await tester.pumpWidget(MaterialApp(home: HabitDrillScreen(d)));
    ChessBoard board() => tester.widget(find.byType(ChessBoard));
    expect(find.textContaining('Move 11 · You played g3'), findsOneWidget);
    expect(board().arrows, isEmpty);
    await tester.tap(find.text('Show my game move'));
    await tester.pump();
    expect(board().arrows.single.dashed, isTrue);

    await tester.tap(find.text('Step back'));
    await tester.pumpAndSettle();
    expect(board().position.turn, Side.black);
    expect(board().onMove, isNull);
    expect(board().arrows, isEmpty);
    await tester.tap(find.text('Back to the puzzle'));
    await tester.pumpAndSettle();
    expect(board().onMove, isNotNull);

    expect(find.text('See why my game move failed'), findsNothing);
    await d.play(mv('b1d2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See why my game move failed'));
    await tester.pumpAndSettle();
    expect(board().position.board.pieceAt(Square.g3), isNotNull);
    expect(board().position.board.pieceAt(Square.c5), isNotNull);
  });
}

/// A store with one position due.
class _Fixed extends BlunderStore {
  _Fixed(super.dir, this.b);
  final Blunder b;
  @override
  List<Blunder> get today => [b];
  @override
  Blunder? byId(String id) => b;
}
