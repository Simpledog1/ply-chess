// The bundled starter pack: its builder agrees with the app about each
// puzzle's main idea, and the pack holds enough of every theme the lessons
// and Training teach.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ply/training/puzzle.dart';

import 'training_test.dart' show pack;

/// Set to null once `assets/puzzles/lichess_starter.csv` has been rebuilt
/// with `node tool/build_puzzle_pack.js ... --extend` (needs the Lichess
/// export, which is not in the repository).
const _rebuildPending = 'needs the rebuilt starter pack (plan task 7, step 5)';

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

  test('every theme the app teaches has enough puzzles', () {
    final counts = <String, int>{};
    for (final p in pack) {
      for (final t in p.themes) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    const main = [
      'fork',
      'pin',
      'skewer',
      'discoveredAttack',
      'discoveredCheck',
      'doubleCheck',
      'deflection',
      'attraction',
      'clearance',
      'interference',
      'intermezzo',
      'xRayAttack',
      'capturingDefender',
      'trappedPiece',
      'hangingPiece',
      'sacrifice',
      'quietMove',
      'defensiveMove',
      'zugzwang',
      'backRankMate',
      'smotheredMate',
      'anastasiaMate',
      'arabianMate',
      'bodenMate',
      'operaMate',
      'pillsburysMate',
      'morphysMate',
      'equality',
    ];
    const smaller = [
      'promotion',
      'enPassant',
      'castling',
      'advancedPawn',
      'exposedKing',
    ];
    for (final t in main) {
      expect(counts[t] ?? 0, greaterThanOrEqualTo(150), reason: t);
    }
    for (final t in smaller) {
      expect(counts[t] ?? 0, greaterThanOrEqualTo(100), reason: t);
    }
    expect(counts['underPromotion'] ?? 0, greaterThanOrEqualTo(20));
  }, skip: _rebuildPending);
}
