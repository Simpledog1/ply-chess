// Importing board themes and piece sets: what is accepted, what is refused
// and why, and what is left when files go missing.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/storage/custom_looks.dart';
import 'package:ply/storage/import_problem.dart';
import 'package:ply/storage/piece_set_import.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/theme/custom_board.dart';
import 'package:ply/theme/ply_theme.dart';

final svgOf = {
  for (final c in pieceCodes)
    c: File('assets/pieces/cburnett/$c.svg').readAsBytesSync(),
};

/// One red pixel.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGA'
  'hKmMIQAAAABJRU5ErkJggg==',
);

Map<String, List<int>> svgSet([String folder = '']) => {
  for (final e in svgOf.entries) '$folder${e.key}.svg': e.value,
};

Uint8List zip(Map<String, List<int>> files) {
  final a = Archive();
  for (final e in files.entries) {
    a.add(ArchiveFile.bytes(e.key, e.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}

Matcher problem(Object message) =>
    throwsA(isA<ImportProblem>().having((e) => e.message, 'message', message));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('kiv_looks'));
  tearDown(() => dir.deleteSync(recursive: true));

  Directory folder(Map<String, List<int>> files, [String name = 'My Set']) {
    final d = Directory('${dir.path}/$name');
    for (final e in files.entries) {
      File('${d.path}/${e.key}')
        ..createSync(recursive: true)
        ..writeAsBytesSync(e.value);
    }
    return d;
  }

  group('board theme file', () {
    CustomBoard parse(Object json) =>
        CustomBoard.parse(utf8.encode(jsonEncode(json)));
    const ok = {
      'name': 'Sea',
      'lightSquare': '#DCE9F2',
      'darkSquare': '4f7fa3',
    };

    test('colours in every form; highlights are optional', () {
      final b = parse({
        ...ok,
        'lastMoveHighlight': '#F00',
        'selectedSquare': '#3366CC40',
      });
      expect(b.name, 'Sea');
      expect(b.light, const Color(0xFFDCE9F2));
      expect(b.dark, const Color(0xFF4F7FA3));
      expect(b.lastMove, const Color(0x66FF0000), reason: 'see-through');
      expect(b.selected, const Color(0x403366CC));
      expect(b.check, isNull);
      expect(b.theme.check, BoardColors.check);
      final again = parse(b.toJson());
      expect(again.toJson(), b.toJson());
    });

    test('says everything that is wrong at once', () {
      expect(
        () => parse({'lightSquare': 'blue', 'checkHighlight': 7}),
        problem(
          allOf(
            contains('"name" is missing'),
            contains('"lightSquare" is not a colour'),
            contains('"darkSquare" is missing'),
            contains('"checkHighlight" is not a colour'),
          ),
        ),
      );
    });

    test('refuses other files', () {
      expect(() => parse([1, 2]), problem(contains('does not hold')));
      expect(
        () => CustomBoard.parse(utf8.encode('{"name": ')),
        problem(contains('not valid JSON')),
      );
      expect(
        () => CustomBoard.parse([0xFF, 0xFE, 0x00]),
        problem(contains('not valid JSON')),
      );
      expect(
        () => CustomBoard.parse(List.filled(maxBoardThemeBytes + 1, 32)),
        problem(contains('too large')),
      );
    });

    test('hex colours', () {
      for (final bad in [
        '',
        '#',
        '#12',
        '#12345',
        '#GGGGGG',
        'red',
        '0x123456',
      ]) {
        expect(parseHexColor(bad), isNull, reason: bad);
      }
      expect(hexOf(const Color(0x80123456)), '#12345680');
      expect(hexOf(const Color(0xFF00000A)), '#00000A');
    });
  });

  group('piece set', () {
    test(
      'a folder in any case, with other files and formats beside it',
      () async {
        final set = await readPieceFolder(
          folder({
            for (final e in svgOf.entries)
              '${e.key.toLowerCase()}.SVG': e.value,
            'wK.png': png,
            'readme.txt': [1],
          }),
        );
        expect(set.name, 'My Set');
        expect(set.art.keys, pieceCodes);
        expect(set.art.values.every((a) => a.isSvg), isTrue);
      },
    );

    test('PNG pieces, one folder down', () async {
      final set = await readPieceFolder(
        folder({for (final c in pieceCodes) 'png/$c.png': png}),
      );
      expect(set.art['bN']!.format, 'png');
    });

    test('a zip, with a folder inside and a Mac\'s extra files', () async {
      final set = await readPieceZip(
        zip({
          ...svgSet('set/'),
          '__MACOSX/set/._wK.svg': [0],
        }),
        'Alpha.ZIP',
      );
      expect(set.name, 'Alpha');
      expect(set.art, hasLength(12));
      expect(set.art['wK']!.bytes, svgOf['wK']);
    });

    test('lists the missing pieces', () async {
      final some = svgSet()
        ..remove('bN.svg')
        ..remove('wQ.svg');
      const message = 'This set is not complete. Missing: wQ, bN.';
      await expectLater(readPieceFolder(folder(some)), problem(message));
      await expectLater(readPieceZip(zip(some), 'a.zip'), problem(message));
      await expectLater(
        readPieceFolder(
          folder({
            'a.txt': [1],
          }, 'Other'),
        ),
        problem(contains('No chess pieces found')),
      );
    });

    test('lists the pieces that are no images', () async {
      final broken = {
        ...svgSet(),
        'wR.svg': utf8.encode('<svg'),
        'bP.svg': utf8.encode('hello'),
      };
      await expectLater(
        readPieceZip(zip(broken), 'a.zip'),
        problem('These pieces are not images that kiv can show: wR, bP.'),
      );
      await expectLater(
        readPieceFolder(
          folder({
            for (final c in pieceCodes)
              '$c.png': c == 'bQ' ? png.sublist(0, 20) : png,
          }),
        ),
        problem(endsWith('show: bQ.')),
      );
    });

    test('refuses paths that lead outside, before reading anything', () async {
      for (final path in [
        '../evil.svg',
        'a/../../evil.svg',
        '..\\evil.svg',
        '/etc/evil.svg',
        'C:\\evil.svg',
      ]) {
        await expectLater(
          readPieceZip(zip({...svgSet(), path: png}), 'a.zip'),
          problem(contains('unsafe file paths')),
          reason: path,
        );
      }
      expect(dir.listSync(), isEmpty);
    });

    test('refuses large files, also when the zip understates them', () async {
      final big = Uint8List(maxPieceBytes + 1);
      final bytes = zip({...svgSet(), 'wP.svg': big});
      expect(bytes.length, lessThan(100 * 1024));
      await expectLater(
        readPieceZip(bytes, 'a.zip'),
        problem('Over 2 MB each: wP.'),
      );
      // The same zip, saying that no file has more than 10 bytes.
      final data = ByteData.sublistView(bytes);
      for (var i = 0; i + 30 < bytes.length; i++) {
        final sign = data.getUint32(i, Endian.little);
        if (sign == 0x04034b50) data.setUint32(i + 22, 10, Endian.little);
        if (sign == 0x02014b50) data.setUint32(i + 24, 10, Endian.little);
      }
      await expectLater(readPieceZip(bytes, 'a.zip'), problem(contains('wP')));
      await expectLater(
        readPieceFolder(folder({...svgSet(), 'wP.svg': big})),
        problem('Over 2 MB each: wP.'),
      );
      await expectLater(
        readPieceZip(Uint8List(maxPieceSetBytes + 1), 'a.zip'),
        problem(contains('too large')),
      );
      await expectLater(
        readPieceZip(Uint8List.fromList(png), 'a.zip'),
        problem(contains('not a zip')),
      );
    });
  });

  group('storage', () {
    const sea = CustomBoard(
      name: 'Sea: "1"',
      light: Color(0xFFDCE9F2),
      dark: Color(0xFF4F7FA3),
    );
    PieceSet set(String name) => PieceSet(
      name: name,
      art: {for (final e in svgOf.entries) e.key: PieceArt(e.value, 'svg')},
    );

    test('themes and sets are there after a restart, until deleted', () async {
      final looks = CustomLooks(dir);
      final a = await looks.addBoard(sea), b = await looks.addBoard(sea);
      expect((a.id, b.id), ('Sea 1', 'Sea 1 2'));
      final p = await looks.addPieceSet(set('../Alpha'));
      expect(File('${dir.path}/pieces/${p.id}/wK.svg').existsSync(), isTrue);

      final again = CustomLooks(dir);
      await again.load();
      expect(again.board(a.id)!.toJson(), sea.toJson());
      expect(again.pieceSet(p.id)!.art, hasLength(12));
      await again.deleteBoard(a);
      await again.deletePieceSet(p);
      final last = CustomLooks(dir);
      await last.load();
      expect([for (final x in last.boards) x.id], [b.id]);
      expect(last.pieceSets, isEmpty);
    });

    test('lost and broken files are left out', () async {
      final looks = CustomLooks(dir);
      final p = await looks.addPieceSet(set('Alpha'));
      final b = await looks.addBoard(sea);
      File('${dir.path}/pieces/Alpha/wK.svg').deleteSync();
      File('${dir.path}/pieces/Alpha/bK.svg').writeAsStringSync('no');
      File('${dir.path}/boards/${b.id}.json').writeAsStringSync('{');
      await looks.load();
      expect(looks.boards, isEmpty);
      final art = looks.pieceSet(p.id)!.art;
      expect(art, hasLength(10));
      expect(art.keys, isNot(contains('wK')));
    });

    test('safe names', () {
      expect(safeFileName('..', 'x'), 'x');
      expect(safeFileName('CON', 'x'), 'x');
      expect(safeFileName(r'..\..\a:b', 'x'), 'a b');
      expect(safeFileName('Étoile ♞.', 'x'), 'Étoile ♞');
    });

    test('the choice is remembered in settings', () async {
      final st = Settings(dir);
      await st.update(
        (x) => x
          ..customBoard = 'Sea'
          ..pieceSet = 'Alpha',
      );
      final again = Settings(dir);
      await again.load();
      expect((again.customBoard, again.pieceSet), ('Sea', 'Alpha'));
      await again.update((x) => x.customBoard = null);
      final last = Settings(dir);
      await last.load();
      expect((last.customBoard, last.pieceSet), (null, 'Alpha'));
    });
  });
}
