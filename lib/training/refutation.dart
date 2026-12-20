import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../analysis/habits.dart' show HabitId;
import '../audio/sounds.dart';
import '../chess/move_speed.dart';
import '../engine/uci.dart';
import 'move_explainer.dart';

/// A short line to play out on the board: the opponent's punishment of a
/// wrong move ([good] false) or what a good move leads to ([good] true).
class Demo {
  const Demo(this.start, this.moves, this.why, {this.good = false});

  /// The position the first move is played from.
  final Position start;
  final List<Move> moves;
  final Explanation why;
  final bool good;
}

/// The opponent's best line after [fen] as UCI, or null when it cannot be had
/// (engine busy, not started, search too shallow, timed out).
typedef PvFetcher = Future<List<String>?> Function(String fen);

/// A [PvFetcher] over the shared engine: one short search. It never starts
/// while [busy] says another job (a bulk review, an analysis) owns the engine,
/// because a new search stops whatever the engine is running.
PvFetcher engineFetcher(
  Future<UciEngine> Function() engine, {
  bool Function()? busy,
  Duration movetime = const Duration(milliseconds: 250),
  int minDepth = 8,
}) => (fen) async {
  if (busy?.call() ?? false) return null;
  try {
    final e = await engine();
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    final r = await e.search(fen: fen, turn: pos.turn, movetime: movetime);
    final b = r.best;
    // A stopped search still counts when it got deep enough (or found mate).
    if (b == null || b.pv.isEmpty) return null;
    if (b.depth < minDepth && !b.eval.isMate) return null;
    return b.pv;
  } on Object {
    return null;
  }
};

/// How the opponent punishes [played] in [before]: from [knownPv] (a stored
/// line, no search) or else one search through [fetch]. Null when there is no
/// line to show; use [explainWrongMove] with no line for the sentence then.
/// [cancel] stops the search if [timeout] runs out.
Future<Demo?> findRefutation({
  required Position before,
  required Move played,
  List<String> knownPv = const [],
  PvFetcher? fetch,
  HabitId? habit,
  Square? escapeTarget,
  Duration timeout = const Duration(milliseconds: 1500),
  VoidCallback? cancel,
}) async {
  final start = before.play(played);
  if (start.isGameOver) return null;
  var pv = knownPv;
  if (pv.isEmpty && fetch != null) {
    final List<String>? got =
        await Future<List<String>?>.value(fetch(start.fen)).timeout(
          timeout,
          onTimeout: () {
            cancel?.call();
            return null;
          },
        );
    pv = got ?? const [];
  }
  return refutationFrom(
    before,
    played,
    pv,
    habit: habit,
    escapeTarget: escapeTarget,
  );
}

/// The refutation of [played] from a line already in hand (no search).
Demo? refutationFrom(
  Position before,
  Move played,
  List<String> pv, {
  HabitId? habit,
  Square? escapeTarget,
}) {
  final start = before.play(played);
  if (start.isGameOver) return null;
  final line = parseLine(start, pv);
  if (line.isEmpty) return null;
  final why = explainWrongMove(
    before,
    played,
    line,
    habit: habit,
    escapeTarget: escapeTarget,
  );
  return Demo(start, line.take(math.min(why.plies, line.length)).toList(), why);
}

/// The good move [pv] starts with, and a short follow-up, as a green demo.
Demo? bestDemo(Position before, List<String> pv) {
  final line = parseLine(before, pv);
  if (line.isEmpty) return null;
  final why = explainBest(before, line);
  return Demo(
    before,
    line.take(math.min(why.plies, line.length)).toList(),
    why,
    good: true,
  );
}

/// Up to [plies] moves of [pv] from [start] (the position after the player's
/// own move), for a "see follow-up" playback.
Demo? continuation(Position start, List<String> pv, {int plies = 3}) {
  final line = parseLine(start, pv, max: plies);
  if (line.isEmpty) return null;
  return Demo(
    start,
    line,
    const Explanation('A likely continuation.', ExplKind.generic),
    good: true,
  );
}

/// What the board shows at one moment of a [Demo].
class DemoFrame {
  const DemoFrame(
    this.position, {
    this.lastMove,
    this.arrow,
    this.marks = const [],
    this.step = 0,
  });

  final Position position;
  final (Square, Square)? lastMove;

  /// The move about to be played, drawn before it slides.
  final (Square, Square)? arrow;

  /// Squares to highlight once the demo has ended.
  final List<Square> marks;

  /// Moves played so far.
  final int step;
}

/// Plays a [Demo]: an arrow, then the move with its sound, ply after ply
/// (about 540 ms each). [cancel] stops at once from any state. When it ends
/// the last frame stays, with the decisive squares marked, until the owner
/// rewinds the board.
class DemoPlayer extends ChangeNotifier {
  DemoPlayer(
    this.demo, {
    this.sound,
    this.arrowLead = const Duration(milliseconds: 220),
    this.dwell = const Duration(milliseconds: 320),
    this.instant = false,
  }) : _positions = [demo.start] {
    for (final m in demo.moves) {
      _positions.add(_positions.last.play(m));
    }
    _frame = DemoFrame(demo.start);
  }

  final Demo demo;
  final void Function(Sfx)? sound;
  final Duration arrowLead, dwell;

  /// Reduced motion: jump to the final frame.
  final bool instant;

  final List<Position> _positions;
  late DemoFrame _frame;
  Timer? _timer;
  bool _playing = false, _done = false, _cancelled = false, _disposed = false;

  DemoFrame get frame => _frame;
  bool get playing => _playing;

  /// The whole line was played (the board holds the final frame).
  bool get done => _done;
  bool get cancelled => _cancelled;

  (Square, Square)? _squares(Move m) => m is NormalMove ? (m.from, m.to) : null;

  /// Plays from the start (again, if it was played before).
  void play() {
    _timer?.cancel();
    _cancelled = false;
    _done = false;
    if (demo.moves.isEmpty) return _finish(0);
    if (instant) return _finish(demo.moves.length);
    _playing = true;
    _arrow(0);
  }

  void _arrow(int i) {
    _frame = DemoFrame(
      _positions[i],
      lastMove: i == 0 ? null : _squares(demo.moves[i - 1]),
      arrow: _squares(demo.moves[i]),
      step: i,
    );
    _tell();
    _timer = Timer(paced(arrowLead), () => _move(i));
  }

  void _move(int i) {
    sound?.call(moveSound(_positions[i], demo.moves[i]));
    if (i + 1 >= demo.moves.length) return _finish(i + 1);
    _frame = DemoFrame(
      _positions[i + 1],
      lastMove: _squares(demo.moves[i]),
      step: i + 1,
      // A fork is seen the moment it lands; the end shows what it wins.
      marks: i == 0 ? demo.why.involved : const [],
    );
    _tell();
    _timer = Timer(paced(dwell), () => _arrow(i + 1));
  }

  void _finish(int played) {
    _playing = false;
    _done = true;
    _frame = DemoFrame(
      _positions[played],
      lastMove: played == 0 ? null : _squares(demo.moves[played - 1]),
      marks: [?demo.why.decisive],
      step: played,
    );
    _tell();
  }

  /// Stops now, wherever it is. The owner puts the board back.
  void cancel() {
    _timer?.cancel();
    if (!_playing && !_done) return;
    _playing = false;
    _done = false;
    _cancelled = true;
    _tell();
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
