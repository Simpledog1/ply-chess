// The built-in piece sets: every file is there and can be drawn, boards of
// every size use them, and a file that fails becomes the Cburnett piece.
import 'dart:async';
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/storage/piece_set_import.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/ply_theme.dart';
import 'package:ply/ui/board/chess_board.dart';

/// The app's assets without the voxel white king, and a broken black one.
class _Damaged extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key.endsWith('voxel/wK.svg')) throw FlutterError('gone');
    if (key.endsWith('voxel/bK.svg')) {
      return ByteData.sublistView(Uint8List.fromList('<svg'.codeUnits));
    }
    return rootBundle.load(key);
  }
}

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

  final key = GlobalKey();
  Future<void> show(
    WidgetTester t,
    PieceStyle style,
    Widget child, {
    AssetBundle? assets,
  }) async {
    svg.cache.clear();
    await t.pumpWidget(
      MaterialApp(
        theme: withBoardLook(
          plyTheme(Brightness.dark),
          BoardTheme(BoardStyle.mauve.light, BoardStyle.mauve.dark),
          null,
          style,
        ),
        home: DefaultAssetBundle(
          bundle: assets ?? rootBundle,
          child: Center(
            child: RepaintBoundary(key: key, child: child),
          ),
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
      PieceStyle.shogun,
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
    expect(folders(t), {'shogun'});
  });

  testWidgets('captured pieces: only Cburnett is a flat silhouette', (t) async {
    for (final style in PieceStyle.values) {
      await show(
        t,
        style,
        const CapturedPiece(Piece.blackQueen, tint: Colors.grey),
      );
      expect(folders(t), {style.name});
      expect(
        find.descendant(
          of: find.byType(CapturedPiece),
          matching: find.byType(ColorFiltered),
        ),
        style == PieceStyle.cburnett ? findsOneWidget : findsNothing,
      );
    }
  });

  testWidgets('a piece that fails to load is the Cburnett one', (t) async {
    // flutter_svg's cache leaves a copy of each failed load unhandled, which
    // the app only logs.
    final leaked = <Object>[];
    final done = Completer<void>();
    runZonedGuarded(() async {
      await show(
        t,
        PieceStyle.voxel,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PieceImage(Piece.whiteKing, size: 40),
            PieceImage(Piece.blackKing, size: 40),
            PieceImage(Piece.whiteQueen, size: 40),
          ],
        ),
        assets: _Damaged(),
      );
      done.complete();
    }, (e, _) => leaked.add(e));
    await done.future;
    expect(leaked, hasLength(2));
    expect(t.takeException(), isNull);
    final names = [
      for (final p in t.widgetList<SvgPicture>(find.byType(SvgPicture)))
        (p.bytesLoader as SvgAssetLoader).assetName,
    ];
    expect(
      names,
      containsAll([
        'assets/pieces/cburnett/wK.svg',
        'assets/pieces/cburnett/bK.svg',
        'assets/pieces/voxel/wQ.svg',
      ]),
    );
    expect(names, isNot(contains('assets/pieces/cburnett/wQ.svg')));
  });
}
