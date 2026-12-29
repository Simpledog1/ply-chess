// Renders kiv's bishop, on a transparent ground, into the Windows app icon,
// the tray icon and docs/logo.png. Skipped unless PLY_ICON_OUT is set:
//   PLY_ICON_OUT=windows/runner/resources/app_icon.ico flutter test test/make_icon_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/ui/logo.dart';

/// Packs PNG images into an ICO container (PNG-compressed entries).
Uint8List packIco(List<(int, Uint8List)> pngs) {
  final header = BytesBuilder()
    ..add([0, 0, 1, 0, pngs.length & 0xff, pngs.length >> 8]);
  var offset = 6 + 16 * pngs.length;
  final dir = BytesBuilder();
  for (final (size, png) in pngs) {
    final d = ByteData(16)
      ..setUint8(0, size >= 256 ? 0 : size)
      ..setUint8(1, size >= 256 ? 0 : size)
      ..setUint16(4, 1, Endian.little) // planes
      ..setUint16(6, 32, Endian.little) // bits per pixel
      ..setUint32(8, png.length, Endian.little)
      ..setUint32(12, offset, Endian.little);
    dir.add(d.buffer.asUint8List());
    offset += png.length;
  }
  return (header
        ..add(dir.toBytes())
        ..add([for (final (_, png) in pngs) ...png]))
      .toBytes();
}

void main() {
  final out = Platform.environment['PLY_ICON_OUT'];

  test('ico header and directory are well formed', () {
    final ico = packIco([
      (16, Uint8List.fromList([1, 2, 3])),
      (256, Uint8List.fromList([4, 5])),
    ]);
    final b = ByteData.sublistView(ico);
    expect(b.getUint16(2, Endian.little), 1); // icon type
    expect(b.getUint16(4, Endian.little), 2); // entries
    expect(b.getUint8(6), 16);
    expect(b.getUint8(22), 0); // 256 is stored as 0
    expect(b.getUint32(18, Endian.little), 38); // first image offset
    expect(ico.length, 38 + 3 + 2);
  });

  testWidgets('render app icon', (tester) async {
    final key = GlobalKey();
    // Drawn from the vector at every size, never scaled down.
    Future<Uint8List> render(int size) async {
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: KivMark(size: size.toDouble()),
          ),
        ),
      );
      late Uint8List png;
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        png = data!.buffer.asUint8List();
      });
      return png;
    }

    await tester.runAsync(() async {
      const loader = SvgAssetLoader(kivBishop);
      await svg.cache.putIfAbsent(
        loader.cacheKey(null),
        () => loader.loadBytes(null),
      );
    });
    final pngs = <(int, Uint8List)>[
      for (final size in const [16, 24, 32, 48, 64, 128, 256])
        (size, await render(size)),
    ];
    File(out!).writeAsBytesSync(packIco(pngs));
    File('assets/tray.ico').writeAsBytesSync(packIco(pngs));
    File('docs/logo.png').writeAsBytesSync(pngs.last.$2);
  }, skip: out == null);
}
