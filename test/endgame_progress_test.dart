// Endgame progress: what is solved is kept on disk, clean solves are told
// apart from helped ones, and an unreadable file is never overwritten.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/endgame_catalog.dart';
import 'package:ply/training/endgame_progress.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ply_endgames'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a solve is kept across restarts', () async {
    final a = EndgameProgress(dir);
    await a.record('queen-mate-1', clean: false);
    await a.record('rook-mate-1', clean: true);
    final b = EndgameProgress(dir);
    await b.load();
    expect(b.solved('queen-mate-1'), isTrue);
    expect(b.clean('queen-mate-1'), isFalse);
    expect(b.clean('rook-mate-1'), isTrue);
    expect(b.solved('rook-mate-2'), isFalse);
  });

  test('a clean solve upgrades a helped one and nothing downgrades', () async {
    final p = EndgameProgress();
    await p.record('d', clean: false);
    await p.record('d', clean: true);
    expect(p.clean('d'), isTrue);
    await p.record('d', clean: false);
    expect(p.clean('d'), isTrue);
  });

  test('counts per category and theme', () async {
    final p = EndgameProgress();
    final checkmates = endgameCategories.first;
    final two = checkmates.subcategories.first.drills;
    await p.record(two[0].id, clean: true);
    await p.record(two[1].id, clean: false);
    expect(p.tally(two), (solved: 2, clean: 1));
    expect(p.tally(checkmates.drills).solved, 2);
    expect(p.tally(endgameDrills).solved, 2);
  });

  test('an unreadable file is moved aside, not overwritten', () async {
    final file = File('${dir.path}/endgames.json')..writeAsStringSync('{oops');
    final p = EndgameProgress(dir);
    await p.load();
    expect(p.loadError, contains('moved to'));
    expect(file.existsSync(), isFalse);
    expect(
      dir.listSync().any((f) => f.path.contains('endgames.json.corrupt-')),
      isTrue,
    );
    await p.record('d', clean: true);
    expect(file.existsSync(), isTrue);
  });

  test('without a folder nothing is written', () async {
    final p = EndgameProgress();
    await p.record('d', clean: true);
    expect(p.solved('d'), isTrue);
    expect(dir.listSync(), isEmpty);
  });
}
