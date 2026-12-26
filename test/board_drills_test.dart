// The board drills: square colours, a readable move question and a round.
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'no_engine.dart';

import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/coordinates.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/services.dart';

void main() {
  test('square colours and move questions are right', () {
    expect(isLightSquare(Square.a1), isFalse);
    expect(isLightSquare(Square.h1), isTrue);
    expect(isLightSquare(Square.e4), isTrue);
    final random = Random(1);
    for (var i = 0; i < 50; i++) {
      final (pos, move, san) = randomMoveQuestion(random);
      expect(pos.isLegal(move), isTrue);
      expect(pos.makeSan(move).$2, san);
    }
  });

  testWidgets('study the board, then play a find-the-square round', (t) async {
    final dir = Directory.systemTemp.createTempSync('ply_drills');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = noEngine();
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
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
          catalogue: PuzzleCatalogue(dir),
          store: TrainingStore(dir),
        ),
        tab: ValueNotifier(0),
        child: const PlyApp(),
      ),
    );
    await t.pump();
    await t.tap(find.text('More'));
    await t.pump();
    await t.tap(find.text('Study the board'));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(); // the menu runs its action after closing
    expect(find.text('e4'), findsOneWidget); // every square is named
    // Each drill is its own page, listed when the pointer is over More.
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(find.text('More')));
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.widgetWithText(MenuItemButton, 'Find the square'));
    await mouse.moveTo(const Offset(700, 450));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(); // the menu runs its action after closing
    await mouse.removePointer();
    await t.tap(find.textContaining('second round'));
    await t.pump();

    String asked() => t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? '')
        .firstWhere((s) => RegExp(r'^[a-h][1-8]$').hasMatch(s));
    await t.tap(find.byKey(ValueKey('square-${asked()}')));
    await t.pump();
    expect(find.textContaining('Right 1'), findsOneWidget);

    await t.pump(const Duration(seconds: 31));
    expect(find.text('Time! 1 right, 0 wrong. New best!'), findsOneWidget);
    expect(CoordinateStats(dir).best['find'], 1);
  });
}
