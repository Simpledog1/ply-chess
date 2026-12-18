// The refutation search against the real Stockfish (skipped without
// STOCKFISH_PATH): a 250 ms search finds the punishment of a blunder.
import 'dart:io';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/engine/uci.dart';
import 'package:ply/training/refutation.dart';

void main() {
  final path = Platform.environment['STOCKFISH_PATH'];
  final skip = path == null ? 'STOCKFISH_PATH not set' : null;
  late UciEngine engine;

  setUpAll(() async {
    if (path == null) return;
    engine = UciEngine(await ProcessTransport.start(path));
    await engine.init(threads: 1, hashMb: 16);
  });
  tearDownAll(() async {
    if (path != null) await engine.dispose();
  });

  test('a back-rank mate is found and shown in one ply', () async {
    final d = await findRefutation(
      before: Chess.fromSetup(
        Setup.parseFen('r5k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1'),
      ),
      played: Move.parse('d1a1')!,
      fetch: engineFetcher(() async => engine),
    );
    expect(d, isNotNull);
    expect(d!.why.text, 'Allows checkmate in 1.');
    expect(d.moves, hasLength(1));
  }, skip: skip);

  test('a hanging queen is punished in one ply', () async {
    final before = Chess.fromSetup(
      Setup.parseFen('6k1/8/8/8/6b1/8/8/3Q3K w - - 0 1'),
    );
    final d = await findRefutation(
      before: before,
      played: Move.parse('h1g1')!,
      fetch: engineFetcher(() async => engine),
    );
    expect(d!.why.text, contains('Queen'));
    expect(d.moves, hasLength(1));
  }, skip: skip);
}
