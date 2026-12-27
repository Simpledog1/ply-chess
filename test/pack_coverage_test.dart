// The bundled packs: their builder agrees with the app about each
// puzzle's main idea, and every genre holds enough puzzles and can be chosen.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/puzzle.dart';
import 'package:ply/training/puzzle_catalogue.dart';
import 'package:ply/ui/training/training_screen.dart' show offeredThemes;

import 'training_test.dart' show pack;

final genres = parsePuzzleCsv(
  File('assets/puzzles/lichess_genres.csv').readAsStringSync(),
).puzzles;

void main() {
  test('the pack builder ranks motifs exactly like the app', () {
    final js = File('tool/build_puzzle_pack.js').readAsStringSync();
    final list = RegExp(r'const MOTIF_PRIORITY = \[([^\]]*)\]').firstMatch(js);
    expect(list, isNotNull, reason: 'MOTIF_PRIORITY not found in the builder');
    final names = [
      for (final m in RegExp(r"'([^']+)'").allMatches(list!.group(1)!))
        m.group(1)!,
    ];
    expect(names, motifPriority);
  });

  test('every genre has enough puzzles for several sets of 100', () {
    final counts = <String, int>{};
    for (final p in [...pack, ...genres]) {
      for (final t in p.themes) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    // These say who played the game, not what the puzzle trains.
    const notGenres = {'master', 'masterVsMaster', 'superGM'};
    final short = {
      for (final e in counts.entries)
        if (!notGenres.contains(e.key) && e.value < 1000) e.key: e.value,
    };
    expect(short, isEmpty);
  });

  test('every genre can be chosen for a collection', () {
    final offered = offeredThemes([...pack, ...genres]).toSet();
    final all = {
      for (final p in [...pack, ...genres]) ...p.themes,
    }..removeAll({'oneMove', 'short', 'long', 'veryLong'});
    expect(all.difference(offered), isEmpty);
  });
}
