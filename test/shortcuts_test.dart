// Keyboard shortcuts: on the top row and the number pad, never while typing,
// never on a hidden screen and never twice.
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/chess/chess_game.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/training/coordinates.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/repertoire.dart';
import 'package:ply/training/repertoire_drill.dart';
import 'package:ply/training/repertoire_store.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/repertoire_drill_screen.dart';
import 'package:ply/ui/services.dart';
import 'package:ply/ui/shortcuts.dart';

import 'no_engine.dart';
import 'opening_drill_test.dart' show mv;

typedef K = LogicalKeyboardKey;

Future<void> chord(WidgetTester t, K modifier, K key) async {
  await t.sendKeyDownEvent(modifier);
  await t.sendKeyEvent(key);
  await t.sendKeyUpEvent(modifier);
  await t.pump();
}

Future<void> type(WidgetTester t, String c, K key) async {
  await t.sendKeyDownEvent(key, character: c);
  await t.sendKeyUpEvent(key);
  await t.pump();
}

void main() {
  late Directory dir;
  late Services s;
  setUp(() => dir = Directory.systemTemp.createTempSync('kiv_keys'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> open(
    WidgetTester t, {
    Size size = const Size(1440, 900),
    String pgn = '1. e4 e5 2. Nf3 Nc6 *',
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = noEngine();
    s = Services(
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
      tab: ValueNotifier(todayTab),
      child: const PlyApp(),
    );
    if (pgn.isNotEmpty) s.analysis.load(ChessGame.fromPgn(pgn));
    await t.pumpWidget(s);
    await t.pump();
  }

  const sections = [todayTab, analyzeTab, trainingTab, insightsTab, gamesTab];

  testWidgets('1 to 5 on both sets of digits, also with Alt', (t) async {
    await open(t);
    for (final row in [
      [K.digit1, K.digit2, K.digit3, K.digit4, K.digit5],
      [K.numpad1, K.numpad2, K.numpad3, K.numpad4, K.numpad5],
    ]) {
      for (final (i, k) in row.indexed.toList().reversed) {
        await t.sendKeyEvent(k);
        await t.pump();
        expect(s.tab.value, sections[i], reason: '$k');
      }
      for (final (i, k) in row.indexed.toList().reversed) {
        await chord(t, K.altLeft, k);
        expect(s.tab.value, sections[i], reason: 'Alt $k');
      }
    }
    await type(t, ',', K.comma);
    expect(s.tab.value, settingsTab);
    await t.sendKeyEvent(K.digit1);
    await chord(t, K.controlLeft, K.comma);
    expect(s.tab.value, settingsTab);
  });

  testWidgets('moves without a number pad; hidden Analyze ignores them', (
    t,
  ) async {
    await open(t);
    final a = s.analysis..goTo(2);
    await t.sendKeyEvent(K.arrowLeft);
    expect(a.ply, 2, reason: 'Today is on screen');
    s.go(analyzeTab);
    await t.pump();
    for (final (back, on) in [
      (K.arrowLeft, K.arrowRight),
      (K.keyA, K.keyD),
      (K.keyH, K.keyL),
    ]) {
      await t.sendKeyEvent(back);
      expect(a.ply, 1, reason: '$back');
      await t.sendKeyEvent(on);
      expect(a.ply, 2, reason: '$on');
    }
    for (final (start, end) in [(K.arrowUp, K.arrowDown), (K.home, K.end)]) {
      await t.sendKeyEvent(start);
      expect(a.ply, 0);
      await t.sendKeyEvent(end);
      expect(a.ply, 4);
    }
    await chord(t, K.shiftLeft, K.arrowLeft);
    expect(a.ply, 0);
    await chord(t, K.shiftLeft, K.arrowRight);
    expect(a.ply, 4);
    final side = a.orientation;
    await t.sendKeyEvent(K.keyF);
    expect(a.orientation, side.opposite);
    await chord(t, K.controlLeft, K.keyF);
    expect(a.orientation, side.opposite, reason: 'Ctrl+F is not F');
    final engine = a.engineOn;
    await t.sendKeyEvent(K.space);
    expect(a.engineOn, !engine);
    await t.sendKeyEvent(K.space);
    await t.sendKeyEvent(K.keyP);
    expect(a.autoplaying, isTrue);
    await t.sendKeyEvent(K.keyP);
    expect(a.autoplaying, isFalse);
  });

  testWidgets('nothing happens while typing', (t) async {
    await open(t, pgn: '');
    s.go(analyzeTab);
    await t.pump();
    await t.tap(find.byType(TextField).first);
    await t.pump();
    for (final k in [K.digit3, K.numpad4]) {
      await t.sendKeyEvent(k);
    }
    await type(t, '?', K.slash);
    await type(t, ',', K.comma);
    expect(s.tab.value, analyzeTab);
    expect(find.text('Keyboard shortcuts'), findsNothing);
  });

  for (final size in [const Size(1440, 900), const Size(400, 640)]) {
    testWidgets('? opens the list, ? and Esc close it, at $size', (t) async {
      await open(t, size: size);
      for (final esc in [true, false]) {
        await type(t, '?', K.slash);
        await t.pump(const Duration(milliseconds: 300));
        expect(find.text('Keyboard shortcuts'), findsOneWidget);
        expect(t.takeException(), isNull);
        // The page underneath rests.
        await t.sendKeyEvent(K.digit2);
        expect(s.tab.value, todayTab);
        esc ? await t.sendKeyEvent(K.escape) : await type(t, '?', K.slash);
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        expect(find.text('Keyboard shortcuts'), findsNothing);
      }
    });
  }

  testWidgets('digits answer the name-the-square drill', (t) async {
    await open(t);
    s.openBoard(Drill.name);
    await t.pump();
    await t.sendKeyEvent(K.enter);
    await t.pump();
    expect(find.textContaining('Right 0 · Wrong 0'), findsOneWidget);
    await type(t, 'a', K.keyA);
    await type(t, '1', K.numpad1);
    expect(find.textContaining('Right 0 · Wrong 0'), findsNothing);
    expect(s.tab.value, boardTab);
    await chord(t, K.altLeft, K.digit1);
    expect(s.tab.value, todayTab);
    await t.pump(const Duration(seconds: 31));
  });

  group('Enter and Space', () {
    testWidgets('act once, and press a focused button instead', (t) async {
      var onward = 0, other = 0;
      final button = FocusNode();
      addTearDown(button.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              Hotkeys(
                bindings: () => onwardKeys(() => onward++),
                child: const SizedBox(),
              ),
              TextButton(
                focusNode: button,
                onPressed: () => other++,
                child: const Text('Other'),
              ),
            ],
          ),
        ),
      );
      for (final k in [K.enter, K.numpadEnter, K.space]) {
        await t.sendKeyEvent(k);
      }
      expect((onward, other), (3, 0));
      button.requestFocus();
      await t.pump();
      await t.sendKeyEvent(K.enter);
      await t.sendKeyEvent(K.space);
      await t.pump();
      expect((onward, other), (3, 2));
    });

    testWidgets('go through a repertoire line; H shows a new move', (t) async {
      final c = parseRepertoire('1. e4 e5 *').chapters.single;
      final d = RepertoireDrill([(c, Side.white)], RepertoireStore());
      await t.pumpWidget(
        MaterialApp(
          home: RepertoireDrillScreen(title: 'x', create: () => d),
        ),
      );
      await t.sendKeyEvent(K.keyH);
      await t.pump();
      expect(find.text('Play e4.'), findsOneWidget);
      await d.play(mv(d.recommended!.uci!));
      await t.pump();
      expect(d.phase, RepertoirePhase.lineDone);
      await t.sendKeyEvent(K.space);
      await t.pump();
      expect(d.phase, RepertoirePhase.asking);
    });
  });
}
