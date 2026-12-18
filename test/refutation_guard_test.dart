// The shared refutation search never fights a review for the engine.
import 'dart:io';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ply/engine/engine_service.dart';
import 'package:ply/storage/game_store.dart';
import 'package:ply/storage/settings.dart';
import 'package:ply/ui/analysis_controller.dart';
import 'package:ply/ui/services.dart';

import 'uci_test.dart' show FakeEngine;

void main() {
  late Directory dir;
  late FakeEngine transport;
  late EngineService engine;
  late AnalysisController analysis;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ply_guard');
    transport = FakeEngine()
      ..searchOutput = ['info depth 12 score cp -300 pv e7e5 g2g4 d8h4'];
    engine = EngineService(connect: () async => transport);
    analysis = AnalysisController(
      engine: engine,
      store: GameStore(dir),
      settings: Settings(dir),
    );
  });
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Cleared later by the OS.
    }
  });

  bool searched() => transport.sent.any((c) => c.startsWith('go'));

  test('it searches when the engine is free', () async {
    final pv = await refutationSearch(engine: engine, analysis: analysis)(
      Chess.initial.fen,
    );
    expect(pv, ['e7e5', 'g2g4', 'd8h4']);
    expect(searched(), isTrue);
  });

  test('it never starts while an analysis review owns the engine', () async {
    analysis.reviewing = true;
    final pv = await refutationSearch(engine: engine, analysis: analysis)(
      Chess.initial.fen,
    );
    expect(pv, isNull);
    expect(searched(), isFalse);
  });
}
