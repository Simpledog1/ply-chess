import 'package:ply/engine/engine_service.dart';
import 'package:ply/engine/uci.dart' show EngineException;

/// An engine service for widget tests that must not run Stockfish. Without
/// it, setting STOCKFISH_PATH makes the app start a real process whose
/// start-up timer is still pending when the test ends.
EngineService noEngine() => EngineService(
  connect: () async => throw EngineException('no engine in this test'),
);
