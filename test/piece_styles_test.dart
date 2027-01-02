// The built-in pieces: every file is there and can be drawn, boards of every
// size use them, and a saved choice of a set that is gone becomes Cburnett.
import 'dart:convert';
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/chess/move_speed.dart';
import 'package:ply/storage/piece_set_import.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/ui/board/chess_board.dart';

void main() {
  for (final style in PieceStyle.values) {
    testWidgets('${style.name}: twelve pieces that can be drawn', (t) async {
      final folder = 'assets/pieces/${style.name}';
      final files = [
        for (final f in io.Directory(folder).listSync())
          if (f.path.endsWith('.svg')) f.uri.pathSegments.last,
      ];
      expect(files, unorderedEquals([for (final c in pieceCodes) '$c.svg']));
      await t.runAsync(() async {
        for (final c in pieceCodes) {
          final bytes = (await rootBundle.load('$folder/$c.svg')).buffer;
          final art = PieceArt(bytes.asUint8List(), 'svg');
          expect(await canDraw(art), isTrue, reason: c);
        }
      });
    });
  }

  // Voxel and Shogun were built-in sets that a saved choice may still name.
  for (final gone in ['voxel', 'shogun']) {
    test('a saved $gone choice becomes Cburnett, the rest is kept', () async {
      final dir = io.Directory.systemTemp.createTempSync('kiv_old_pieces');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = io.File('${dir.path}/settings.json')
        ..writeAsStringSync(
          jsonEncode({
            'pieceStyle': gone,
            'boardStyle': 'walnut',
            'themeMode': 'light',
            'showCoordinates': false,
            'moveSpeed': 'fast',
          }),
        );
      addTearDown(() => MoveSpeed.current = MoveSpeed.normal);

      final settings = Settings(dir);
      await settings.load();
      expect(settings.pieceStyle, PieceStyle.cburnett);
      expect(settings.boardStyle, BoardStyle.walnut);
      expect(settings.themeMode, ThemeMode.light);
      expect(settings.showCoordinates, isFalse);
      expect(settings.moveSpeed, MoveSpeed.fast);

      await settings.update((_) {});
      final saved = jsonDecode(file.readAsStringSync()) as Map;
      expect(saved['pieceStyle'], 'cburnett');
      expect(saved['boardStyle'], 'walnut');
    });
  }

  final key = GlobalKey();
  Future<void> show(WidgetTester t, PieceStyle style, Widget child) async {
    svg.cache.clear();
    await t.pumpWidget(
      MaterialApp(
        theme: withBoardLook(
          plyTheme(Brightness.dark),
          BoardTheme(BoardStyle.mauve.light, BoardStyle.mauve.dark),
          null,
          style,
        ),
        home: Center(
          child: RepaintBoundary(key: key, child: child),
        ),
      ),
    );
    // A changed theme fades in.
    await t.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
  }

  Set<String> folders(WidgetTester t) => {
    for (final p in t.widgetList<SvgPicture>(find.byType(SvgPicture)))
      (p.bytesLoader as SvgAssetLoader).assetName.split('/')[2],
  };

  final out = io.Platform.environment['KIV_LOOKS_DIR'];
  for (final style in PieceStyle.values) {
    for (final size in [160.0, 360.0, 880.0]) {
      testWidgets('${style.name} on a board of ${size.round()}', (t) async {
        t.view.physicalSize = const Size(900, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await show(
          t,
          style,
          SizedBox(
            width: size,
            child: const ChessBoard(
              position: Chess.initial,
              orientation: Side.white,
            ),
          ),
        );
        expect(t.takeException(), isNull);
        expect(find.byType(PieceImage), findsNWidgets(32));
        expect(folders(t), {style.name});
        if (out == null) return;
        final b =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await t.runAsync(() async {
          final d = await (await b.toImage()).toByteData(
            format: ui.ImageByteFormat.png,
          );
          io.File('$out/${style.name}_${size.round()}.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(d!.buffer.asUint8List());
        });
      });
    }
  }

  testWidgets('the promotion choice has the same pieces', (t) async {
    final position = Chess.fromSetup(
      Setup.parseFen('7k/P7/8/8/8/8/8/K7 w - - 0 1'),
    );
    await show(
      t,
      PieceStyle.cburnett,
      SizedBox(
        width: 400,
        child: ChessBoard(
          position: position,
          orientation: Side.white,
          onMove: (_) {},
        ),
      ),
    );
    final board = t.getRect(find.byType(ChessBoard));
    final sq = board.width / 8;
    await t.tapAt(board.topLeft + Offset(sq / 2, sq * 1.5));
    await t.pump();
    await t.tapAt(board.topLeft + Offset(sq / 2, sq / 2));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(PieceImage), findsAtLeastNWidgets(7));
    expect(folders(t), {'cburnett'});
  });

  testWidgets('captured pieces: Cburnett is a flat silhouette', (t) async {
    await show(
      t,
      PieceStyle.cburnett,
      const CapturedPiece(Piece.blackQueen, tint: Colors.grey),
    );
    expect(folders(t), {'cburnett'});
    expect(
      find.descendant(
        of: find.byType(CapturedPiece),
        matching: find.byType(ColorFiltered),
      ),
      findsOneWidget,
    );
  });
}
