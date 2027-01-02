// Settings → Appearance with the player's own board themes and piece sets.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/main.dart';
import 'package:ply/online/games_browser.dart';
import 'package:ply/storage/custom_looks.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/piece_set_import.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/custom_board.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/training/training_controller.dart';
import 'package:ply/training/training_store.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/appearance_section.dart';
import 'package:ply/ui/board/chess_board.dart';
import 'package:ply/ui/services.dart';

import 'no_engine.dart';

const sea = CustomBoard(
  name: 'Sea',
  light: Color(0xFFDCE9F2),
  dark: Color(0xFF4F7FA3),
);

/// The built-in pieces in red and blue, to tell them apart.
PieceSet tinted() => PieceSet(
  name: 'Tinted',
  art: {
    for (final c in pieceCodes)
      c: PieceArt(
        Uint8List.fromList(
          File('assets/pieces/cburnett/$c.svg')
              .readAsStringSync()
              .replaceAll(RegExp('#fff(fff)?', caseSensitive: false), '#e86a5c')
              .codeUnits,
        ),
        'svg',
      ),
  },
);

void main() {
  final shotKey = GlobalKey();
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('kiv_looks_ui'));
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // A save still finishing: the OS clears the temp folder later.
    }
  });

  Future<void> real(WidgetTester t, [Future<void> Function()? f]) async {
    if (f != null) await t.runAsync(f);
    // Saving and deleting take several steps on the real disk, each followed
    // by code that only runs in a pump.
    for (var i = 0; i < 15; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<Services> open(
    WidgetTester t, {
    Size size = const Size(1440, 900),
    bool own = true,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final settings = Settings(dir);
    final store = GameStore(dir);
    final engine = noEngine();
    final looks = CustomLooks(dir);
    if (own) {
      await t.runAsync(() async {
        await precachePieces();
        await looks.addBoard(sea);
        await looks.addPieceSet(tinted());
      });
    }
    final s = Services(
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
      tab: ValueNotifier(settingsTab),
      looks: looks,
      child: RepaintBoundary(key: shotKey, child: const PlyApp()),
    );
    await t.pumpWidget(s);
    await t.pump();
    return s;
  }

  T look<T extends ThemeExtension<T>>(WidgetTester t) =>
      Theme.of(t.element(find.byType(BoardAndPieces))).extension<T>()!;

  testWidgets('own theme and pieces: use, preview, delete', (t) async {
    final s = await open(t);
    await t.tap(find.bySemanticsLabel(RegExp('Sea board')));
    await real(t);
    expect(s.settings.customBoard, 'Sea');
    expect(look<BoardTheme>(t).light, sea.light);
    await t.tap(find.bySemanticsLabel(RegExp('Tinted pieces')));
    await real(t);
    expect(look<PieceTheme>(t).set!.id, 'Tinted');

    // Only the player's own have a menu.
    expect(find.byIcon(Icons.more_vert), findsNWidgets(2));
    await t.tap(find.byTooltip('Options for Sea'));
    await t.pump();
    await t.tap(find.text('Preview'));
    await real(t);
    expect(find.byType(ChessBoard), findsOneWidget);
    await t.tap(find.text('Close'));
    await real(t);

    for (final name in ['Sea', 'Tinted']) {
      await t.tap(find.byTooltip('Options for $name'));
      await t.pump();
      await t.tap(find.text('Delete'));
      await real(t);
      expect(find.text('Delete "$name"?'), findsOneWidget);
      await real(t, () => t.tap(find.widgetWithText(FilledButton, 'Delete')));
    }
    expect(s.looks!.boards, isEmpty);
    expect(s.looks!.pieceSets, isEmpty);
    expect((s.settings.customBoard, s.settings.pieceSet), (null, null));
    expect(look<BoardTheme>(t).light, BoardStyle.slate.light);
    expect(look<PieceTheme>(t).set, isNull);
  });

  testWidgets('a built-in board replaces an own one', (t) async {
    final s = await open(t);
    await t.tap(find.bySemanticsLabel(RegExp('Sea board')));
    await real(t);
    await t.tap(find.bySemanticsLabel(RegExp('Walnut board')));
    await real(t);
    expect(s.settings.customBoard, isNull);
    expect(look<BoardTheme>(t).dark, BoardStyle.walnut.dark);
  });

  testWidgets('the built-in pieces can be chosen, not deleted', (t) async {
    final s = await open(t);
    for (final style in PieceStyle.values.reversed) {
      await t.tap(find.bySemanticsLabel(RegExp('Tinted pieces')));
      await real(t);
      await t.tap(find.bySemanticsLabel(RegExp('${style.label} pieces')));
      await real(t);
      expect((s.settings.pieceStyle, s.settings.pieceSet), (style, null));
      expect(look<PieceTheme>(t).style, style);
      expect(look<PieceTheme>(t).set, isNull);
      expect(find.byTooltip('Options for ${style.label}'), findsNothing);
    }
  });

  testWidgets('a choice that is gone falls back', (t) async {
    final s = await open(t, own: false);
    await real(
      t,
      () => s.settings.update(
        (x) => x
          ..customBoard = 'Gone'
          ..pieceSet = 'Gone',
      ),
    );
    expect(look<BoardTheme>(t).light, BoardStyle.slate.light);
    expect(look<PieceTheme>(t).set, isNull);
  });

  testWidgets('creates a theme from a typed colour', (t) async {
    final s = await open(t, own: false);
    await t.tap(find.text('Create theme'));
    await real(t);
    final hex = find.widgetWithText(TextField, 'Hex colour');
    final save = find.widgetWithText(FilledButton, 'Save and use');
    await t.enterText(hex, 'nope');
    await t.pump();
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.enterText(hex, '#ABCDEF');
    await t.enterText(find.widgetWithText(TextField, 'Name'), 'Mine');
    await t.pump();
    await real(t, () => t.tap(save));
    final b = s.looks!.board(s.settings.customBoard)!;
    expect((b.name, b.light), ('Mine', const Color(0xFFABCDEF)));
    expect(b.dark, BoardStyle.slate.dark);
    expect(b.lastMove, isNull, reason: 'never touched');
  });

  testWidgets('captured pieces of an own set keep their colours', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: withBoardLook(plyTheme(Brightness.dark), sea.theme, tinted()),
        home: const Center(
          child: CapturedPiece(Piece.blackQueen, tint: Colors.grey),
        ),
      ),
    );
    await real(t);
    expect(find.byType(PieceImage), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CapturedPiece),
        matching: find.byType(ColorFiltered),
      ),
      findsNothing,
    );
  });

  testWidgets('a lost or broken piece is drawn with the built-in one', (
    t,
  ) async {
    Widget board(PieceSet set) => MaterialApp(
      theme: withBoardLook(plyTheme(Brightness.dark), sea.theme, set),
      home: Center(
        child: ChessBoard(position: Chess.initial, orientation: Side.white),
      ),
    );
    final set = tinted()..art.remove('wK');
    set.art['bK'] = PieceArt(Uint8List.fromList([1, 2]), 'png');
    set.art['wQ'] = PieceArt(Uint8List.fromList('nope'.codeUnits), 'svg');
    await t.pumpWidget(board(set));
    await real(t);
    await real(t);
    expect(find.byType(PieceImage), findsNWidgets(32));
    expect(t.takeException(), isNull);
  });

  final out = Platform.environment['KIV_LOOKS_DIR'];
  for (final (name, size) in [
    ('wide', const Size(1440, 1000)),
    ('phone', const Size(360, 800)),
  ]) {
    testWidgets('fits and can be pictured: $name', (t) async {
      final s = await open(t, size: size);
      await real(
        t,
        () => s.settings.update(
          (x) => x
            ..customBoard = 'Sea'
            ..pieceSet = 'Tinted',
        ),
      );
      Future<void> shot(String what) async {
        await real(t);
        expect(t.takeException(), isNull);
        if (out == null) return;
        final b =
            shotKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await t.runAsync(() async {
          final d = await (await b.toImage()).toByteData(
            format: ui.ImageByteFormat.png,
          );
          File('$out/${what}_$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(d!.buffer.asUint8List());
        });
      }

      if (out != null) {
        final font = FontLoader('Roboto')
          ..addFont(rootBundle.load('assets/fonts/roboto-regular.ttf'));
        await t.runAsync(font.load);
      }
      await shot('settings');
      final create = find.text('Create theme');
      await t.ensureVisible(create);
      await t.pump();
      await t.tap(create);
      await shot('editor');
      await t.tap(find.text('Cancel'));
      await real(t);
      final context = t.element(find.byType(BoardAndPieces));
      final kept = showLookPreview(context, pieces: tinted(), saving: true);
      await shot('preview');
      await t.tap(find.text('Save and use'));
      await real(t);
      expect(await kept, 'Tinted');
    });
  }
}
