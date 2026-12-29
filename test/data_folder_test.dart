// The rename from Ply to kiv must never lose or empty the player's data.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/storage/data_folder.dart';

void main() {
  late Directory root, kiv, ply;
  setUp(() {
    root = Directory.systemTemp.createTempSync('kiv data');
    // The system creates the new folder before the app sees it.
    kiv = Directory('${root.path}/kiv')..createSync();
    ply = Directory('${root.path}/Ply');
  });
  tearDown(() => root.deleteSync(recursive: true));

  void old() {
    Directory('${ply.path}/avatars').createSync(recursive: true);
    File('${ply.path}/ply_data.json').writeAsStringSync('games');
    File('${ply.path}/avatars/a b.png').writeAsBytesSync([1, 2]);
  }

  String read(Directory d, String f) => File('${d.path}/$f').readAsStringSync();

  test('everything is copied and the original stays', () async {
    old();
    final dir = await carryOverData(kiv);
    expect(dir.path, kiv.path);
    for (final d in [kiv, ply]) {
      expect(read(d, 'ply_data.json'), 'games');
      expect(File('${d.path}/avatars/a b.png').lengthSync(), 2);
    }
    expect(root.listSync(), hasLength(2));
  });

  test('kiv\'s own data is never overwritten', () async {
    old();
    File('${kiv.path}/ply_data.json').writeAsStringSync('newer');
    await carryOverData(kiv);
    expect(read(kiv, 'ply_data.json'), 'newer');
    expect(File('${kiv.path}/avatars/a b.png').existsSync(), isFalse);
  });

  test('a copy that was cut short starts again', () async {
    old();
    File('${kiv.path}.part/half').createSync(recursive: true);
    await carryOverData(kiv);
    expect(read(kiv, 'ply_data.json'), 'games');
    expect(File('${kiv.path}/half').existsSync(), isFalse);
  });

  test('when copying fails the old folder is used', () async {
    old();
    // A file in the way of the copy.
    File('${kiv.path}.part').writeAsStringSync('');
    expect((await carryOverData(kiv)).path, endsWith('Ply'));
    expect(kiv.listSync(), isEmpty);
  });

  test('a new player starts with an empty folder', () async {
    expect((await carryOverData(kiv)).path, kiv.path);
    expect(kiv.listSync(), isEmpty);
  });
}
