import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/library/learning_store.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_learning'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a solved lesson position survives a restart', () async {
    final a = LearningStore(dir);
    await a.markSolved('p1');
    final b = LearningStore(dir);
    await b.load();
    expect(b.solvedIds, {'p1'});
    expect(b.solved('p1'), isTrue);
    expect(b.solved('p2'), isFalse);
  });

  test('solving a position twice does not rewrite the file', () async {
    final s = LearningStore(dir);
    await s.markSolved('p1');
    final file = File('${dir.path}${Platform.pathSeparator}learning.json');
    final before = file.lastModifiedSync();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await s.markSolved('p1');
    expect(file.lastModifiedSync(), before);
  });

  test(
    'importing the old settings list is once-only and keeps times',
    () async {
      final s = LearningStore(dir);
      final early = DateTime(2026, 1, 2, 3, 4, 5);
      await s.markSolved('a', at: early);
      await s.importLegacy({'a', 'b'});
      expect(s.solvedIds, {'a', 'b'});
      expect(s.solvedAt('a'), early);
      await s.importLegacy({'a', 'b'});
      expect(s.solvedIds, {'a', 'b'});
      final b = LearningStore(dir);
      await b.load();
      expect(b.solvedIds, {'a', 'b'});
      expect(b.solvedAt('a'), early);
    },
  );

  test('importing nothing new writes nothing', () async {
    final s = LearningStore(dir);
    await s.importLegacy(const {});
    expect(
      File('${dir.path}${Platform.pathSeparator}learning.json').existsSync(),
      isFalse,
    );
  });

  for (final bad in ['not json', '{"version": 2, "solved": {}}']) {
    test('an unreadable file ($bad) is moved aside, not erased', () async {
      final file = File('${dir.path}${Platform.pathSeparator}learning.json');
      file.writeAsStringSync(bad);
      final s = LearningStore(dir);
      await s.load();
      expect(s.loadError, isNotNull);
      expect(s.solvedIds, isEmpty);
      expect(file.existsSync(), isFalse);
      expect(
        dir.listSync().any((e) => e.path.contains('learning.json.corrupt-')),
        isTrue,
      );
      await s.markSolved('p1');
      expect(s.solvedIds, {'p1'});
    });
  }

  test('a folder that cannot be written does not stop the app', () async {
    // The data folder path is taken by a file, so nothing can be saved.
    final blocked = File('${dir.path}${Platform.pathSeparator}blocked')
      ..writeAsStringSync('x');
    final s = LearningStore(Directory(blocked.path));
    await s.importLegacy({'a'});
    await s.markSolved('b');
    expect(s.solvedIds, {'a', 'b'});
    expect(s.loadError, isNotNull);
  });

  test('with no folder it lives in memory only', () async {
    final s = LearningStore();
    await s.markSolved('p1');
    expect(s.solvedIds, {'p1'});
  });
}
