// Checks every endgame drill against a real Stockfish. Skipped unless
// STOCKFISH_PATH is set:
//   STOCKFISH_PATH=Ply/stockfish/stockfish.exe flutter test test/endgame_verify_test.dart
// Win drills must be clearly winning for the side to move (mate or at least
// +2.0); draw drills must be level (within +-0.5), so neither side is
// already lost.
import 'dart:io';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/analysis/eval.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/engine/uci.dart';
import 'package:ply/training/endgame_catalog.dart';
import 'package:ply/training/endgames.dart';

const depth = 18;
const winMinCp = 200;
const drawMaxCp = 50;

/// Centipawns for [side]; a mate counts as a huge score.
int cpFor(Eval e, Side side) {
  final sign = side == Side.white ? 1 : -1;
  if (e.isMate) return (e.whiteMates ? 1 : -1) * sign * 100000;
  return sign * e.cp!;
}

void main() {
  final path = Platform.environment['STOCKFISH_PATH'];
  final skip = path == null ? 'STOCKFISH_PATH not set' : null;

  test(
    'every drill is what it claims to be',
    () async {
      final engine = UciEngine(await ProcessTransport.start(path!));
      await engine.init(threads: 1, hashMb: 64);
      final bad = <String>[];
      try {
        for (final c in endgameCategories) {
          for (final s in c.subcategories) {
            for (final d in s.drills) {
              await engine.newGame();
              final r = await engine.search(
                fen: d.fen,
                turn: d.player,
                depth: depth,
              );
              final e = r.best!.eval;
              final cp = cpFor(e, d.player);
              final ok = d.goal == EndgameGoal.win
                  ? cp >= winMinCp
                  : cp.abs() <= drawMaxCp;
              // ignore: avoid_print
              print(
                '${ok ? 'PASS' : 'FAIL'} ${d.id.padRight(24)} '
                '${d.goal.name.padRight(5)} ${e.label.padLeft(7)} '
                '(${d.player.name} to move, depth ${r.depth})',
              );
              if (!ok) bad.add('${d.id}: ${e.label} for ${d.goal.name}');
            }
          }
        }
      } finally {
        await engine.dispose();
      }
      expect(bad, isEmpty);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
